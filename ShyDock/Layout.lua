-- The Edit Mode layout "Shy": bars, chat, damage meter and the rest of the
-- console, written through C_EditMode.
--
-- Nothing is moved from addon code. The active layout is copied, the console's
-- positions and sizes are written into the copy, and the copy is saved the way
-- Blizzard's "new layout" does it (Blizzard_EditMode/Shared/EditModeManager.lua,
-- MakeNewLayout): C_EditMode.GetLayouts, SaveLayouts, OnLayoutAdded(index, true),
-- or SetActiveLayout(index) for one that exists.
--
-- Then a reload. The game applies a layout by firing EDIT_MODE_LAYOUTS_UPDATED
-- from inside the call; called by an addon, everything Edit Mode's manager
-- writes while applying it is tainted, and Blizzard's bar code can then be
-- blocked in combat. After a reload the game applies the saved layout itself.
--
-- Rules:
--   - only from a player's click or slash command, never in combat
--   - the previous layout stays in Edit Mode's list and is remembered per
--     character for GoBack
--   - the layout is per character: it depends on which bars are on
--   - a second run rewrites the layout in place; it never adds another
--   - every size is one its Edit Mode slider can reach (ranges read from Blizzard)
--
-- Placed always: the three bottom bars, chat and the meter. The systems in
-- PLACES are placed only while they are where Blizzard (or an earlier run)
-- put them; one the player moved is left alone. On this client the XP bar,
-- stance, pet and possess bars are stacked on the main bar, so they have to
-- move with it. The leave-vehicle button (Request Stop on a flight) takes the
-- extra ability's slot over the cockpit.
--
-- The cockpit (L.Cockpit; drawn by Cockpit.lua) seats the personal resource
-- display, the cooldown viewers, the stance bar and the cast bar under the
-- character. T.db.cockpit is its height as a share of the screen's. With no cooldown row and no health and power
-- block (Bare) the plate has nothing at that seat: the stance bar stands on the bars' block, over button 1, and the
-- extra ability's slot comes up over the block's middle.
-- The side bars go in the racks (Rack.lua). The system column at the top right:
-- the minimap, the micro menu and the bag bar as two short rows under it (each
-- at the largest size its slider has that fits the map's width, Console.RowFit),
-- then the objectives tracker. The group column at the top left: the raid
-- frames five to a row, groups stacked, a frame's size by the console's
-- (Console.Raid); Blizzard's party frames take the same corner while
-- ShyFrames' party row isn't the one in use. The bottom corners hold only chat
-- and the meter.
--
-- Per character: the layout (ns.char.style, Console.STYLES), its size
-- (ns.char.size) and whether the bars grow with the character (ns.char.grow,
-- L.STEPS): then setup turns on only the bars the abilities known need, never
-- putting away a bar that holds anything, and Grow.lua offers the next step.
--
-- The cockpit is planned in design units about its top edge's middle and then
-- scaled (T.db.cockpitScale) about that point, so the Edit Mode layout, the
-- signature and the sizes written for the viewers never see the scale. Which
-- pieces are seated (ns.char.loose) shapes the plan: a row taken out reserves
-- nothing. Its size, the tracked bars' side and its look change anchors and
-- art only, so they apply live.

local ADDON, ns = ...
local T = ns.T
local Console = ns.Console
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local L = {}
ns.Layout = L

L.NAME = Shy.Brand.FAMILY   -- our Edit Mode layout's name
L.WAS = Shy.Brand.OLD      -- what it was called before: still ours, renamed as it's written

-- The seven switches of bars 2 to 8 in the game's order, read from whoever has the bars: ours, else the game's as it
-- has them now (not switches still on their way to it).
L.SWITCH_IDS = { "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
function L.Toggles()
	if not Shy.Bars.Provided() then return { GetActionBarToggles() } end
	local out = {}
	for i, id in ipairs(L.SWITCH_IDS) do out[i] = Shy.Bars.On(id) and true or false end
	return out
end

-- The bars are ours (Bars.lua): the console places them on the screen, never in the game's layout.
function L.OurBars()
	return ns.Bars ~= nil and ns.Bars.Ours()
end

local System = Enum.EditModeSystem
local Bar, BarSetting = Enum.EditModeActionBarSystemIndices, Enum.EditModeActionBarSetting
local Chat, Meter = Enum.EditModeChatFrameSetting, Enum.EditModeDamageMeterSetting
local Character = Enum.EditModeLayoutType.Character

L.OVER = 13                 -- minimum rise of what ShyFrames builds onto its plates' top edges (see Now)
local CLEAR = Console.SEAM  -- gap between the housing (or plates) and what sits on them
-- Layout constants folded into one table to stay well under Lua 5.1's 200-local limit.
local K = {
	SWING = 32, SWING_STEP = 20, EXTRA = 28,
	EXTRA_BUTTON = 52, EXTRA_SCALE = 0.85, EXTRA_OVER = 12, EXTRA_GAP = 8, EXTRA_DROP = 30,
	LEAVE = 32,
	BARS_PAD = 0,
	CATEGORIES = { essential = "Essential", utility = "Utility" },
	UNDER_MAP = Console.SEAM,
	MENU_NATURAL = { w = 290, h = 40 },
	BAGS_NATURAL = { w = 315, h = 45 },
	BUFFS_GAP = Console.SEAM,
	BUFFS_TOP = Console.SEAM,
	VIEWER_CVAR = "cooldownViewerEnabled",
	DISPLAY_CVAR = "nameplateShowSelf",
}
-- A slider's stored value: the nearest step, or (`under`) the step at or under the value, a hair under it.
L.STEP = { nearest = 0.5, under = 0.0001 }
L.MAP_UNREAD = 256          -- the minimap's width and height while neither can be read
-- The bag bar: this tall, it stands as a column; its padding round a bag button.
L.BAG_BAR = { column = 80, pad = 8 }
-- A cooldown row: its icons across (the viewer's own limit), its icon size (percent), and what the viewer takes off
-- its padding (GetAdditionalPaddingOffset), added back.
L.VIEWER = { across = 8, size = 100, padOff = 4 }
L.CAST_SIZE = 100           -- the cast bar at the game's own size (percent)
-- The vessel's pixel grid: the display's bars in fifths of `fifth` units, never under `fifthLeast` pixels; the least
-- pitch of a gem, a tile or a buff, and the blades' least height, in pixels; the least a squeezed row's pitch goes to.
L.GRID = { fifth = 5, fifthLeast = 2, pitchLeast = 8, bladesLeast = 4, squeezeLeast = 4 }
-- How far a row may be squeezed to fit (its pitch's share): the tiles, the tracked buffs, the buffs sharing a row, and
-- the gems.
L.SQUEEZE = { tiles = 0.6, buffs = 0.6, share = 0.85, gems = 0.6 }
L.BUFF_PLACES = 3           -- the tracked buffs that are up: their row's places, until it is seen
-- The pings and markers' bay: four pings and eight markers, in up to three rows (the most rows first); by its rows,
-- how many columns the whole takes and how many of them the pings do.
L.STRIP = { pings = 4, markers = 8, rows = { 3, 2 }, columns = { 12, 6, 4 }, pingColumns = { 4, 2, 4 } }
-- Waits, in seconds: before what was stowed at login is told; for the game's bar switches to come back from the
-- server; for a live layout to settle.
L.WAIT = { tell = 4, bars = { 0.3, 1 }, settle = 0.5 }
L.SINCE = { pet = 3, bars = 6 }   -- the L.SHAPE a piece of the layout came in with (`since`)
L.AND_ONLY = 3              -- a list shorter than this is joined with "and" alone
-- The cockpit's box. Gems (essential cooldowns) and combo blades are half out of
-- its top edge; the first row of small tiles (stances, utility cooldowns) is half
-- out of its bottom. A second row of utility cooldowns hangs under that one.
local BOX_W = 300
local BOX_IN = 12                        -- box side to the gems, and to the blades' slot
local GEM, GEM_SIZE = 60, 30             -- essential icon size setting, and the icon it gives
local GEMS = 20                          -- gems per row: the game's most, so they never wrap (one row, L.Lines)
local GEM_GAP = 4
local SLOT_PAD = 4                       -- a slot's padding around its icons
local BLADES_W, BLADES_H = 112, 14       -- must match ShyRogue's docked box (its Combo.lua, DOCK)
local DISPLAY, DISPLAY_W = 140, 280      -- display width setting, and the frame it gives
local HEALTH, POWER = 15, 10             -- bar heights
-- The display adds 4 to its padding setting (PersonalResourceDisplayMixin:GetBarPadding) and Edit Mode
-- clamps the setting to its slider's range as it applies it, so by its settings the bars never stand
-- closer than 4. In the cockpit they stand SEAM apart: Cockpit.lua anchors the power bar (and a druid's
-- mana bar) again after the display anchors them, and sets its height to match, so the display is one
-- block (one frame round every bar, hairlines of its steel between them). The setting is written as 0.
-- The class bar is written as hidden, and Cockpit.lua keeps it hidden while the display is seated.
local SEAM = 1
local BARS_GAP = SEAM
local TILE, TILE_SIZE = 80, 24           -- stance and utility icon size setting, and the icon it gives
-- Tracked buffs: Blizzard's 40 at 60%, or at the 50% minimum when the edge is short of room (FitBuffs).
local BUFF, BUFF_SMALL, BUFF_BASE = 60, 50, 40
local BUFF_GAP = 2
local BAR = 220                          -- a tracked bar's width at 100%
local BAR_TEMPLATE = 30                  -- the game's item: 30 tall, 220 wide
local BAR_H = HEALTH                     -- drawn at the health bar's height, not the tile's
local BAR_GAP = 2
K.BAR_PITCH = BAR_H + BAR_GAP
-- Within the vessel its pieces stand TIGHT apart; the console's seam (CLEAR) is for separate pieces.
local TIGHT = 2
local PAD_IN = 6                         -- the plate's padding round its rows
local RIB = 16                           -- the join between the box and the tracked bars' flap (ShyCore's Rib)
-- The top row rides the plate's top edge and the foot row hangs under its foot (seated, stacked): this much of
-- the row's room stands outside the plate.
local MOUNT = 0.5
-- Offsets down from the box's top edge.
local BAR_FRAME = 2                          -- must match the bar frame in ShySkin's Personal.lua
local SLOT_REACH = GEM_SIZE / 2 + SLOT_PAD
local BARS_TOP = SLOT_REACH + BAR_FRAME + TIGHT
local TILES_TOP = BARS_TOP + HEALTH + BARS_GAP + POWER + BAR_FRAME + TIGHT + SLOT_PAD
local EDGE_H = TILES_TOP + TILE_SIZE / 2     -- box height
-- The hand row: the cast bar while a cast is up, else your swing timer while your weapons swing (Swing.lua).
-- The health bar's height, the spell's (or the weapon's) picture a square of that height at its left end, a
-- seam from the bar. A row of the plate in every layout: under the display's block, a seam apart in the
-- block's one frame, or with no block where the block would be, in a frame of its own. The plate's foot goes
-- down by the row, the foot row riding it still, and comes back when the row closes. (The stance bar and the
-- totem bar are protected: in a fight the game holds them until it ends, and Shy.HUD seats them then.)
-- The cockpit's design units, for the pieces made elsewhere (the swing timer).
L.UNITS = {
	BOX_W = BOX_W, BOX_IN = BOX_IN, GEM_SIZE = GEM_SIZE, GEM_GAP = GEM_GAP, SLOT_PAD = SLOT_PAD, SLOT_REACH = SLOT_REACH,
	DISPLAY_W = DISPLAY_W, HEALTH = HEALTH, POWER = POWER, BARS_GAP = BARS_GAP, BAR_FRAME = BAR_FRAME, TILE_SIZE = TILE_SIZE,
	BUFF_GAP = BUFF_GAP, BAR = BAR, BAR_H = BAR_H, BAR_TEMPLATE = BAR_TEMPLATE,
	CLEAR = CLEAR,
	BLADES_W = BLADES_W, BLADES_H = BLADES_H, TIGHT = TIGHT, RIB = RIB, PAD_IN = PAD_IN,
	MOUNT = MOUNT,
}
-- The cockpit's rows. height: used when nothing of the row shows.
--   set       the setup sets the row's size, so the plan uses `height`, not a measurement
--   items     the frame keeps room for hidden items: measure the shown children instead
--   limit     icons per row
--   leftward  icons grow leftward from the right end
--   fit       icon size is picked for the number of items (tracked buffs)
--   group     what brings its frame up in Edit Mode while play isn't drawing it (Shy.HUD's Show)
local ROWS = {
	{ key = "cast", frame = "PlayerCastingBarFrame", height = 11, group = "cast" },
	{ key = "stances", frame = "StanceBar", stead = "PossessActionBar", height = TILE_SIZE, items = true, set = true, group = "special" },
	{ key = "utility", frame = "UtilityCooldownViewer", height = TILE_SIZE, items = true, viewer = "Utility", limit = 8, size = TILE, set = true,
		group = "screen" },
	{ key = "essential", frame = "EssentialCooldownViewer", height = GEM_SIZE, items = true, viewer = "Essential", limit = GEMS, size = GEM, gap = GEM_GAP, set = true,
		group = "screen" },
	{ key = "display", frame = "PersonalResourceDisplayFrame", height = HEALTH + BARS_GAP + POWER, core = true, set = true, group = "screen" },
	{ key = "buffs", frame = "BuffIconCooldownViewer", height = BUFF_BASE * BUFF / 100, items = true, viewer = "BuffIcon", size = BUFF,
		gap = BUFF_GAP, leftward = true, fit = true, set = true, group = "screen" },
	-- height stays the tile's, and set, so a layout already written still fits. The bar is drawn at BAR_H and seated live.
	{ key = "bars", frame = "BuffBarCooldownViewer", height = TILE_SIZE, items = true, viewer = "BuffBar", bars = true,
		size = BAR_H / BAR_TEMPLATE * 100, gap = BAR_GAP, shownOnly = true, set = true, group = "screen" },
}
L.ROWS = ROWS
-- The rows "cooldowns in combat only" hides out of combat, by their Edit Mode index name.
local HIDES = { essential = "Essential", utility = "Utility" }
-- Every row of the game's cooldown manager, by its Edit Mode index name, and the setting that switches it
-- (T.db: off writes the row hidden into the console's layout, Visibility).
local VIEWERS = { essential = "Essential", utility = "Utility", buffs = "BuffIcon", bars = "BuffBar" }
L.ROW_ON = { essential = "cooldowns", utility = "utility", buffs = "trackedBuffs", bars = "trackedBars" }
function L.RowOn(key) return T.db[L.ROW_ON[key]] ~= false end

-- A look at the screen for the plan now (L.Plan) writes into tables kept from the last one, written afresh: a look
-- that finds nothing changed makes nothing. `spare`: those tables by name; nil for a plan of its own (new tables).
local Into = { children = {}, top = {}, UNITS = { { "player", "PlayerFrame" }, { "target", "TargetFrame" }, { "focus", "FocusFrame" },
	{ "pet", "PetFrame" } } }
function Into.Sub(spare, key)
	if not spare then return {} end
	local t = spare[key]
	if t then wipe(t) else
		t = {}
		spare[key] = t
	end
	return t
end
-- A frame's children into one kept list. -> the list, how many.
function Into.Children(...)
	local list, n = Into.children, select("#", ...)
	for i = 1, n do list[i] = (select(i, ...)) end
	for i = #list, n + 1, -1 do list[i] = nil end
	return list, n
end

-- How many cooldowns of a hidden row the character knows, from the game's list (C_CooldownViewer, never
-- the settings' data, which addon code must not touch): the room a row never seen will take in a fight,
-- and what a drawing of the vessel shows. nil when the game cannot say.
local function Known(key)
	local category = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory[K.CATEGORIES[key]]
	local api = _G.C_CooldownViewer
	if not (category and api and api.GetCooldownViewerCategorySet and api.GetCooldownViewerCooldownInfo) then return nil end
	local ids = api.GetCooldownViewerCategorySet(category, false)
	if type(ids) ~= "table" then return nil end
	local hidden = Enum.CooldownSetSpellFlags and Enum.CooldownSetSpellFlags.HideByDefault
	local count = 0
	for _, id in ipairs(ids) do
		local info = api.GetCooldownViewerCooldownInfo(id)
		local flags = info and info.flags
		local away = hidden and flags and not issecretvalue(flags) and bit.band(flags, hidden) ~= 0
		if info and not away then count = count + 1 end
	end
	return count
end

-- A row's rectangle: the frame's, or for `items` the union of its shown children (and, fifth, how many).
-- nil: nothing shows. false: the rect is secret.
function L.RowRect(def)
	for i = 1, 2 do
		local name = i == 1 and def.frame or def.stead
		local frame = name and _G[name]
		if frame then
			local l, b, r, t = Console.Rect(frame)
			local count
			if l == false then return false end
			if l and def.items then
				l, b, r, t, count = nil, nil, nil, nil, 0
				local children, n = Into.Children(frame:GetChildren())
				for c = 1, n do
					local child = children[c]
					local cl, cb, cr, ct = Console.Rect(child)
					if cl == false then return false end
					-- Edit Mode's outline over the whole row is no item of it.
					if cl and child ~= frame.Selection then
						if def.shownOnly then
							local shown = child:IsShown()
							if issecretvalue(shown) then return false end
							if not shown then cl = nil end
						end
						if cl then
							l, b = min(l or cl, cl), min(b or cb, cb)
							r, t = max(r or cr, cr), max(t or ct, ct)
							count = count + 1
						end
					end
				end
			end
			if l then return l, b, r, t, count end
		end
	end
	return nil
end

-- Where the tracked buffs go and at what size: "top" (right end of the top
-- edge), "foot" (bottom edge, when the blades have the top), or "over" the box
-- when the row is too long for either. Blizzard's row keeps a place for every
-- tracked buff and never wraps (BuffIconCooldownViewerMixin:GetStride), so its
-- width is the tracked count.
local function FitBuffs(now)
	local wide, room = now.wide, nil
	if now.blades then
		local forms = now.forms
		local stances = wide.stances or (forms * TILE_SIZE + max(0, forms - 1) * 2)
		local utility = wide.utility or 0
		local tiles = stances + utility + ((stances > 0 and utility > 0) and CLEAR or 0)
		room = DISPLAY_W - tiles - (tiles > 0 and 2 * SLOT_PAD + CLEAR or 0)
	else
		room = BOX_W - 2 * BOX_IN - (wide.essential or 2 * GEM_SIZE + GEM_GAP) - 2 * SLOT_PAD - CLEAR
	end
	for i = 1, 2 do
		local icon = i == 1 and BUFF or BUFF_SMALL
		local size = BUFF_BASE * icon / 100
		if now.tracked * size + (now.tracked - 1) * BUFF_GAP <= room then return now.blades and "foot" or "top", icon end
	end
	return "over", BUFF
end
L.FitBuffs = FitBuffs
local CORNER = Console.SEAM      -- inset of the columns from the screen's corners

-- Edit Mode settings

local function Slider(system, setting)
	return EditModeSettingDisplayInfoManager:GetSystemSettingDisplayInfoMap(system)[setting]
end

-- How narrow Edit Mode lets the game's experience bar be: its size slider's least, of the width it is made for.
function L.LeastStatusWidth()
	local slider = Slider(Enum.EditModeSystem.StatusTrackingBar, Enum.EditModeStatusTrackingBarSetting.Size)
	return MainStatusTrackingBarContainer:GetExpectedWidth() * slider.minValue / 100
end

-- How dense the theme's ground is, in percent (UI.GroundAlpha): the game's own meter background matches it while our
-- skin is off (on, ours stands in its place).
local function Strength()
	return floor(Shy.UI.GroundAlpha() * 100 + 0.5)
end

local function Range(system, setting, into)
	local slider = Slider(system, setting)
	into = into or {}
	into[1], into[2], into[3] = slider.minValue, slider.maxValue, slider.stepSize or 1
	return into
end

-- The nearest value the slider can reach, in the layout's stored form (the
-- slider's ConvertValue: a step count for percentages, an offset for sizes).
-- under: the step at or under the value, never over it (a size that must stay inside something).
local function Stored(system, setting, value, under)
	local slider = Slider(system, setting)
	local step = slider.stepSize or 1
	value = max(slider.minValue, min(slider.maxValue, value))
	value = slider.minValue + floor((value - slider.minValue) / step + (under and L.STEP.under or L.STEP.nearest)) * step
	if slider.ConvertValue then return slider:ConvertValue(value) end
	return value   -- stored as displayed (the cooldown viewers' icon limit)
end

local function Find(layout, system, index)
	for _, info in ipairs(layout.systems) do
		if info.system == system and info.systemIndex == index then return info end
	end
end

local function Value(info, setting)
	for _, entry in ipairs(info.settings) do
		if entry.setting == setting then return entry.value end
	end
end

local function Set(info, setting, value)
	for _, entry in ipairs(info.settings) do
		if entry.setting == setting then
			entry.value = value
			return
		end
	end
	info.settings[#info.settings + 1] = { setting = setting, value = value }
end

-- Current state

-- `coming` (here and below): what Furnish has just turned on or off, which the
-- game won't report until after the reload. A table { bar2, bar3, right, left,
-- meter }: those as given, the rest as they are. false: everything as it is.
local function Coming(coming, key, now)
	if coming and coming[key] ~= nil then return coming[key] end
	return now
end

local function MeterOn(coming)
	local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_DamageMeter")
	return loaded and Coming(coming, "meter", C_CVar.GetCVarBool("damageMeterEnabled")) and true or false
end

-- The first side bar that is on goes in the right rack (beside the meter), the
-- second in the left. Returns each as its Edit Mode index, or nil.
-- With bars of ours each rack holds its own: bar 4 the right, bar 5 the left.
local SIDE_BARS = { { "bar4", Bar.RightBar1, "right" }, { "bar5", Bar.RightBar2, "left" } }

function L.SideShown(id)
	local bar = Shy.Bars.Get(id)
	return bar ~= nil and bar.frame ~= nil and bar:Shown() == true
end

local function RackBars(coming)
	local first, second
	local fixed = Shy.Bars.Provided() ~= nil
	for i, def in ipairs(SIDE_BARS) do
		if Coming(coming, def[3], L.SideShown(def[1])) then
			if fixed then
				if i == 1 then first = def[2] else second = def[2] end
			elseif first == nil then first = def[2] elseif second == nil then second = def[2] end
		end
	end
	return first, second
end

-- The bar frame for a rack (side 1 right, -1 left), or nil.
function L.RackBar(side)
	local right, left = RackBars()
	local index = side > 0 and right or left
	for _, def in ipairs(SIDE_BARS) do
		if def[2] == index then
			local bar = Shy.Bars.Get(def[1])
			return bar and bar.frame or nil
		end
	end
end

-- Height of ShyFrames' plates on the housing; 0 without ShyFrames or when the
-- player moved both the player and target frames elsewhere.
local PLATES = { "shyframes-player", "shyframes-target" }

function L.Plates()
	local theirs = Shy.addons.Frames
	if not theirs then return 0 end
	for _, id in ipairs(PLATES) do
		local box = Shy.HUD.Find(id)
		if box and box.shownFn() and not ns.Placed(box) then return theirs:PlatesHeight() + Console.SEAM end
	end
	return 0
end

function L.Size()
	local size = ns.char.size
	return Console.SIZES[size] and size or Console.DEFAULT
end

-- The vessel's settings: the scale and the tracked bars' side (its look is the theme's, ShyCore's
-- Theme.Look). A plan's `now.vessel` (a drawing of another choice) overrides the saved ones.
L.SCALE_MIN, L.SCALE_MAX, L.SCALE_STEP = 0.75, 1.5, 0.05

function L.ClampScale(scale)
	scale = tonumber(scale) or 1
	scale = max(L.SCALE_MIN, min(L.SCALE_MAX, scale))
	scale = floor(scale / L.SCALE_STEP + 0.5) * L.SCALE_STEP
	return floor(scale * 100 + 0.5) / 100   -- a clean hundredth, as the steps are
end

function L.Scale(now)
	local over = now and now.vessel and now.vessel.scale
	return L.ClampScale(over or T.db.cockpitScale or 1)
end

function L.BarsSide(now)
	local over = now and now.vessel and now.vessel.side
	local side = over or T.db.barsSide
	return side == "right" and "right" or "left"
end

-- Is a cast up? The cast bar showing with a cast or a channel on it (the game keeps it up a moment
-- after, fading), or Edit Mode showing it; or one just over, the row held open a moment for the next
-- (Cockpit.lua's hold). The plate opens the cast bar's row for it. In layout mode too: the row stands open
-- with the cast bar's handle in it, to be dragged out (or back in). And all through a fight that holds the row
-- open (Swing.lua) with no swing timer to stand in it.
function L.Casting()
	local bar = _G.PlayerCastingBarFrame
	if not bar then return false end
	local box = Shy.HUD.Adopted(bar)
	if box and Shy.HUD.Sampling(box) then return true end
	if ns.Cockpit and ns.Cockpit.CastHeld and ns.Cockpit.CastHeld() then return true end
	if ns.Swing and ns.Swing.HeldEmpty and ns.Swing.HeldEmpty() then return true end
	local shown = bar:IsShown()
	if issecretvalue(shown) or not shown then return false end
	local manager = _G.EditModeManagerFrame
	if manager and manager.IsEditModeActive and manager:IsEditModeActive() then return true end
	for _, key in ipairs({ "casting", "channeling", "reverseChanneling" }) do
		local on = bar[key]
		if not issecretvalue(on) and on then return true end
	end
	return false
end

-- Pieces taken out or moved in Edit Mode; taken apart (Pieces.lua) the vessel keeps its whole shape,
-- every socket waiting for its piece.
local function Loose()
	if ns.Pieces and ns.Pieces.Apart() then return {} end
	return ns.char.loose
end
L.Loose = Loose


-- Two of the game's own settings switch the vessel's pieces, and our settings switch them (L.Switch: "Cooldowns"
-- and "Health and power"). With the cooldown manager off the vessel has none of its icons: your cooldowns, the
-- tracked buffs and bars. With the display off it has no health and power. The cast bar and the swing timer stay
-- whatever these are. (Before the console's first setup a plan is drawn as our settings would switch them.)
-- The game's cooldown manager is wanted while any of its rows is.
local function ViewerWanted()
	for key in pairs(VIEWERS) do
		if L.RowOn(key) then return true end
	end
	return false
end
local function Switched(cvar)
	if not (ns.char and ns.char.furnished) then
		if cvar == K.VIEWER_CVAR then return ViewerWanted() end
		return T.db.display and true or false
	end
	return C_CVar.GetCVarBool(cvar) == true
end

-- Which pieces the vessel holds: seated (not taken out), switched on, and there for this character.
function L.Present(now, into)
	local loose = Loose()
	local icons, display = Switched(K.VIEWER_CVAR), Switched(K.DISPLAY_CVAR)
	local out = into or {}
	out.gems = icons and L.RowOn("essential") and not loose.essential
	out.utility = icons and L.RowOn("utility") and not loose.utility
	out.stances = not loose.stances and (now.forms or 0) > 0
	out.tiles = out.utility or out.stances
	out.display = display and not loose.display
	out.cast = not loose.cast and L.WasSeated("cast")
	out.buffs = icons and L.RowOn("buffs") and not loose.buffs
	out.bars = icons and L.RowOn("bars") and not loose.bars
	out.blades = now.blades and true or false
	out.swing = T.db.swing and not loose.swing and true or false
	return out
end

-- The plate with no cooldown row and no health and power block: nothing for it at its fight seat. Its stance bar
-- then stands on the bars' block (Bare.Lip), and the plate is planned without the tiles and the gems' room.
-- A cooldown row counts once the character has one: seen in a fight, or known from the game's list (Now's wide).
-- The live answer changes out of combat only: in a fight it keeps the last one, and the seats are planned again
-- once the fight ends.
local Bare = {}
function Bare.Want(present, wide)
	wide = wide or {}
	if present.display then return false end
	if present.gems and wide.essential then return false end
	if present.utility and wide.utility then return false end
	return true
end
-- live: the plan now's inputs (L.Plan's own look), whose answer holds through a fight.
function Bare.Held(want, live)
	if not live then return want end
	if Bare.held == nil or not InCombatLockdown() then
		Bare.held = want
	elseif want ~= Bare.held then
		Bare.After()
	end
	return Bare.held
end
function Bare.After()
	local f = Bare.frame
	if not f then
		f = CreateFrame("Frame")
		f:SetScript("OnEvent", function(self)
			self:UnregisterEvent("PLAYER_REGEN_ENABLED")
			if ns.Move and ns.Move.Touch then ns.Move.Touch() end
		end)
		Bare.frame = f
	end
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
end
-- For a plan's inputs: the answer held for them, or their own where they differ from what it was held for (a
-- drawing given sample cooldowns).
function Bare.Of(now, present)
	local want = Bare.Want(present, now.wide)
	if now.bare ~= nil and now.bareWant == want then return now.bare end
	return want
end
-- What the plate holds while bare: none of the rows it waits for, and no stance bar.
function Bare.Present(present)
	local out = {}
	for key, value in pairs(present) do out[key] = value end
	out.gems, out.utility, out.stances, out.tiles = false, false, false, false
	return out
end
L.Bare = Bare

function L.Style()
	local style = ns.char.style
	-- (One that needs a wider screen than this one stands down for the console.)
	if not Console.STYLES[style] then return Console.STYLE end
	if not Console.Needs(style) then return style end
	return Console.Fits(style, UIParent:GetWidth(), UIParent:GetHeight()) and style or Console.STYLE
end

-- The design of each layout this character is on (Console.DESIGNS): ns.char.designs, by layout (a way keeps its
-- layout's). A layout it has worn keeps its design through every login, whatever is redesigned since. One it never
-- wore starts on the newest, kept as it is first set up. A save from before designs were kept: every layout it has
-- worn is on the first. Only a pick that asks for a design changes one (L.SetUp's opts.design).
local Designs = {}
L.Designs = Designs
-- A design this layout has, or nil.
function Designs.Valid(base, rev)
	return type(rev) == "number" and rev >= 1 and rev <= Console.Latest(base) and rev or nil
end
-- The layouts a record says this character has worn: the one set up (the console where none is named), the one
-- last written, and each it left places in (L.KeepPlaces).
function Designs.Used(char)
	local used = {}
	local function Add(style)
		style = type(style) == "string" and Console.Known(style) or nil
		if Console.STYLES[style] then used[Console.Base(style)] = true end
	end
	local away = type(char.away) == "table" and char.away or {}
	local set = char.built ~= nil or next(char.placed or {}) ~= nil or away.built ~= nil or next(away.placed or {}) ~= nil
	Add(char.style or (set and Console.STYLE))
	Add(char.styled)
	for key in pairs(type(char.kept) == "table" and char.kept or {}) do
		Add(type(key) == "string" and key:match("^console:(.+)$"))
	end
	return used
end
-- The design this character is on for a layout: the newest for one new to it.
function Designs.Of(style)
	local base = Console.Base(style)
	local kept = ns.char and type(ns.char.designs) == "table" and ns.char.designs[base]
	return Designs.Valid(base, kept) or Console.Latest(base)
end
-- Whether this character has worn the layout, in any design.
function Designs.Worn(style)
	local kept = ns.char and type(ns.char.designs) == "table" and ns.char.designs[Console.Base(style)]
	return kept ~= nil
end
-- Wears every layout's design as this character has it.
function Designs.Wear()
	for base in pairs(Console.DESIGNS) do Console.Wear(base, Designs.Of(base)) end
end
-- As the character's record is read: an old save sorted, then its designs worn.
function Designs.Load()
	local char = ns.char
	if type(char.designs) ~= "table" then char.designs = {} end
	for base in pairs(Designs.Used(char)) do
		if char.designs[base] == nil then char.designs[base] = 1 end
	end
	Designs.Wear()
end
-- The layout being set up takes a design and wears it. rev: nil for the one this character is on.
function Designs.Take(style, rev)
	local base = Console.Base(style)
	if type(ns.char.designs) ~= "table" then ns.char.designs = {} end
	rev = Designs.Valid(base, rev) or Designs.Of(base)
	local had = ns.char.designs[base]
	ns.char.designs[base] = rev
	-- (Places kept in another design of it were that design's: this one starts from its own.)
	if had ~= nil and had ~= rev and type(ns.char.kept) == "table" then
		for key in pairs(ns.char.kept) do
			local style = type(key) == "string" and key:match("^console:(.+)$")
			if style and Console.Base(style) == base then ns.char.kept[key] = nil end
		end
	end
	return Console.Wear(base, rev)
end

-- The plan's inputs: which bars are on, what is under the console, each wing's
-- art overhang, and measurements of what is on screen.
-- The top of the game's bottom bars as they stand (the main bar and the two over it), in screen units: what our
-- cooldown manager alone stands on. 0 with none of them showing; a rect kept secret is left out.
-- The game's own layout under our plate alone (Now's now.alone): its bars' top, and what stands round the plate,
-- each { l, b, r, t } from the screen's middle: your frames and the small ones (ShyFrames' where they stand in, and
-- the game's), your party, chat and the side bars. Where each stands, shown or not: a target's frame comes in a fight.
local Game = {
	BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight" },
	FRAMES = { "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "PartyFrame", "ChatFrame1", "MultiBarLeft",
		"MultiBarRight" },
	OURS = { "player", "target", "targettarget", "focus", "pet", "party" },
}
-- A game bar by name, or ours where it stands in for it: a game bar ShyBars put away shows nowhere, and ours stands
-- where it was (Shy.Bars.StandIn).
function Game.Bar(name)
	local frame = _G[name]
	local bars = Shy.Bars
	if not (frame and bars and bars.StandIn) then return frame end
	for _, game in ipairs(bars.Game()) do
		if game.frame == frame then return game:Visible() == false and bars.StandIn(game.id) or frame end
	end
	return frame
end
-- (Ours changed: the plate alone stands on them, so it is planned again.)
Shy:On("SHY_BARS", function()
	if ns.char and ns.char.plate and ns.Move and ns.Move.Touch and not L.IsActive() then ns.Move.Touch() end
end)
function Game.BarsTop()
	local top = 0
	for _, name in ipairs(Game.BARS) do
		local frame = Game.Bar(name)
		local t = frame and select(4, Console.Rect(frame))
		if t then top = max(top, t) end
	end
	-- (In gamepad mode the gamepad's bars too.)
	local pad = Game.PadBlock()
	if pad then top = max(top, pad[4]) end
	return top
end
Game.DEPTH = 3   -- depth searched for child frames overhanging the gamepad bars
Game.reach = { {}, {}, {} }
function Game.PadBlock(spare)
	local pad = L.Pad() and _G.GamepadMainActionBarFrame
	if not pad then return nil end
	local l, _, r, t = Shy.UI.ScreenRect(pad, true)
	if not l then return nil end
	l, r, t = Game.Reach(pad, Game.DEPTH, l, r, t)
	local half = UIParent:GetWidth() / 2
	local out = spare and Into.Sub(spare, "gamePad") or {}
	out[1], out[2], out[3], out[4] = l - half, 0, r - half, t
	return out
end
-- How far under the gamepad bars' frame its hanging parts reach: the class buttons under its lower bar and their
-- shoulder prompts. Read shown or not, so what hangs under the bars stands the same for every class. 0 while unread.
Game.PAD_HANGS = { "LeftClassAction", "RightClassAction", "LeftInputPrompt", "RightInputPrompt" }
function Game.PadFoot()
	local pad = _G.GamepadMainActionBarFrame
	local unit = pad and pad.PageUnit
	if not unit then return 0 end
	local _, foot = Shy.UI.ScreenRect(pad, true)
	if not foot then return 0 end
	local deep = 0
	for _, key in ipairs(Game.PAD_HANGS) do
		local part = unit[key]
		local _, bottom = nil, nil
		if part then _, bottom = Shy.UI.ScreenRect(part, true) end
		if bottom then deep = max(deep, foot - bottom) end
	end
	return deep
end
-- Expand l, r, t to include visible child frames up to `depth` levels down.
function Game.ReachInto(list, ...)
	local n = select("#", ...)
	for i = 1, n do list[i] = (select(i, ...)) end
	for i = #list, n + 1, -1 do list[i] = nil end
	return n
end
function Game.Reach(frame, depth, l, r, t)
	local fl, _, fr, ft = Console.Rect(frame)
	if fl then l, r, t = min(l, fl), max(r, fr), max(t, ft) end
	if depth > 0 then
		local list = Game.reach[depth]
		if not list then
			list = {}
			Game.reach[depth] = list
		end
		local n = Game.ReachInto(list, frame:GetChildren())
		for i = 1, n do l, r, t = Game.Reach(list[i], depth - 1, l, r, t) end
	end
	return l, r, t
end
function Game.Placed(frame, into)
	if not frame then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not l or r <= l or t <= b then return nil end
	local half = UIParent:GetWidth() / 2
	if into then
		into[1], into[2], into[3], into[4] = l - half, b, r - half, t
		return into
	end
	return { l - half, b, r - half, t }
end
-- Whether a frame is put away, so it takes no room: the game's, stood down by its rolesets for ours (the engine shows
-- neither it nor anything in it), or one the gamepad's screen puts away.
function Game.PutAway(frame)
	if Shy.PadScreen and Shy.PadScreen.Gone(frame) then return true end
	local up = frame
	while up and up ~= UIParent do
		if type(up.IsRolesetFiltered) == "function" and up:IsRolesetFiltered() == true then return true end
		up = type(up.GetParent) == "function" and up:GetParent() or nil
	end
	return false
end
function Game.AddRect(out, pool, n, frame)
	if not frame or Game.PutAway(frame) then return n end
	local slot
	if pool then
		slot = pool[n + 1]
		if not slot then
			slot = {}
			pool[n + 1] = slot
		end
	end
	local r = Game.Placed(frame, slot)
	if r then
		n = n + 1
		out[n] = r
	end
	return n
end
function Game.Frames(spare)
	local out = spare and Into.Sub(spare, "gameFrames") or {}
	local pool = spare and (spare.gameFrameRects or {}) or nil
	if spare then spare.gameFrameRects = pool end
	local n = 0
	local pad = L.Pad()
	for _, name in ipairs(Game.FRAMES) do
		if not (pad and name:find("^MultiBar")) then n = Game.AddRect(out, pool, n, Game.Bar(name)) end
	end
	n = Game.AddRect(out, pool, n, TargetFrame and TargetFrame.totFrame)
	n = Game.AddRect(out, pool, n, FocusFrame and FocusFrame.totFrame)
	local meter = rawget(_G, "DamageMeter")
	if meter and Console.Rect(meter) and not Game.PutAway(meter) then
		local box = Shy.HUD.Adopted(meter)
		n = Game.AddRect(out, pool, n, box and Shy.HUD.Face(box) or meter)
	end
	if Shy.addons.Frames then
		for _, kind in ipairs(Game.OURS) do
			local box = Shy.HUD.Find("shyframes-" .. kind)
			if box and (not box.switch or box.switch.get() == true) then n = Game.AddRect(out, pool, n, box) end
		end
	end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end
function Game.Player(spare)
	local into = spare and Into.Sub(spare, "gamePlayer") or nil
	local box = Shy.addons.Frames and Shy.HUD.Find("shyframes-player")
	if box and (not box.switch or box.switch.get() == true) then return Game.Placed(box, into) end
	return Game.Placed(_G.PlayerFrame, into)
end
-- The game's main bar's ends from the screen's middle, into `into` ({ left, right }): the block the stance bar stands
-- on while the plate is bare (Bare.Lip). nil while it can't be read.
function Game.Span(into)
	local bar = Game.Bar("MainActionBar")
	local l, _, r = nil, nil, nil
	if bar then l, _, r = Console.Rect(bar) end
	if not (l and r) or r <= l then return nil end
	local half = UIParent:GetWidth() / 2
	into[1], into[2] = l - half, r - half
	return into
end

-- The map by the layout planned (now.style). With the map low (Console.ROLE's map) the map as measured is now.low,
-- the bottom right corner's, and what the column hangs under at the top right, its head, stands in for it as now.map:
-- the column's width, as tall as what leads it (nothing, or your target's frames: Parts.lua's HeadTall). Any other
-- layout has the map as measured. Asked again whenever the layout planned changes (L.Plan).
local function Mapped(now, spare)
	local real = now.low or now.map
	local board = Console.ROLE[now.style]
	if board and board.map then
		now.low = real
		local head = Into.Sub(spare, "head")
		head.width, head.height, head.pastRight, head.pastTop = Console.DECK, 0, 0, 0
		now.map = head
	else
		now.low, now.map = nil, real
	end
end

-- A frame's rect on the screen in UIParent units: left, bottom, right, top; nil while it can't be read.
function Into.Rect(frame)
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not l then return nil end
	return l, b, r, t
end
-- A row under the minimap at 100% ({ w, h }, into `into`), or `fallback` while it can't be measured. The bag bar
-- standing as a column is as tall as its bags together, and no measure of a row: a bag button's height and the bar's
-- padding round it is.
function Into.Natural(frame, fallback, into)
	local w, h = frame and frame:GetWidth(), frame and frame:GetHeight()
	if w == nil or h == nil or issecretvalue(w) or issecretvalue(h) or w <= 0 or h <= 0 then return fallback end
	if frame == BagsBar and h >= L.BAG_BAR.column then
		local bag
		for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
			bag = button:GetHeight()
			break
		end
		h = (bag == nil or issecretvalue(bag)) and fallback.h or bag + L.BAG_BAR.pad
		w = max(w, h)
	end
	into = into or {}
	into.w, into.h = w, h
	return into
end

-- What the plan reads, measured now. spare: Into's tables to write into (the plan now's), else all new.
local function Now(coming, spare)
	local now = Into.Sub(spare, "now")
	-- (Switched on: bars of ours by their own switch, the game's by its settings.)
	now.ours = L.OurBars()
	local on2, on3 = MultiBar1_IsVisible(), MultiBar2_IsVisible()   -- MultiBarBottomLeft, MultiBarBottomRight
	if now.ours then on2, on3 = Shy.Bars.On("bar2"), Shy.Bars.On("bar3") end
	now.bar2 = Coming(coming, "bar2", on2) and true or false
	now.bar3 = Coming(coming, "bar3", on3) and true or false
	now.chat = Shy.wings.chat
	now.meter = MeterOn(coming) and (Shy.wings.meter or Into.Sub(spare, "reach")) or false
	now.screen = UIParent:GetWidth()
	now.size = L.Size()
	now.style = L.Style()
	now.design = Console.Rev(now.style)   -- (read by nothing: a plan kept for another design isn't this one's)
	now.under, now.second = 0, 0
	now.plates = L.Plates()
	now.gryphons = ns.Gryphons()   -- (room kept beside the bars for them: Console.GRYPHON)
	now.pad = Console.Refit()   -- (the housing's reach round the bars: the look's border and a seam)
	-- How wide ShyFrames' small frames beside the plates are: the corner layouts' wings keep clear of them.
	now.beside = Into.Sub(spare, "beside")
	now.beside.left, now.beside.right = 0, 0
	local frames = Shy.addons.Frames
	if now.plates > 0 and frames and frames.Beside then now.beside.left, now.beside.right = frames:Beside() end
	-- How far ShyFrames' risers (buff check, combo points) reach above the plates.
	local over = 0
	if now.plates > 0 then over = max(L.OVER, frames and frames.Overhang and frames:Overhang() or 0) end
	now.rise = now.plates + over + CLEAR
	now.class = UnitClassBase("player")
	now.totems = now.class == "SHAMAN"
	-- Arrange.lua docks ShyRogue's combo box in the cockpit's top edge (unless it was taken out).
	now.blades = now.class == "ROGUE" and T.db.arrange and T.db.blades and not Loose().blades
		and Shy.HUD.Find("shyrogue-combo") ~= nil
	-- The vessel's scale: everything measured is kept in design units (divided by it).
	now.scale = L.Scale()
	-- A druid's mana in a form: the display's third bar, which the vessel makes room for.
	now.altH = 0
	local display = _G.PersonalResourceDisplayFrame
	if display and display.AlternatePowerBar then
		local shown = display.AlternatePowerBar:IsShown()
		if not issecretvalue(shown) and shown then now.altH = BARS_GAP + POWER end
	end
	-- ShyXP's bars under the action bars keep the room they ask for, one height whatever they show. Else the game's
	-- XP bar and, when a reputation is watched too, a second bar.
	-- ShyPanel's two bars, under chat and the meter: the room they take under each.
	local panel = Shy.addons.Panel
	-- (roofFacts: the room under the meter alone, for a meter on another window's roof.)
	now.facts, now.roofFacts = nil, nil
	if panel and panel.Room then now.facts, now.roofFacts = panel:Room() end
	-- Bars stacked on the screen's bottom and top edges: the console stands on the one and hangs under the other.
	local hud = Shy.HUD
	now.footStack = floor(hud.Stacked(hud.ScreenEdge("foot"), "TOP") + 0.5)
	now.topStack = floor(hud.Stacked(hud.ScreenEdge("top"), "BOTTOM") + 0.5)
	-- The map in the top left: what is docked to its foot, which your group hangs under too.
	local board = Console.ROLE[now.style]
	now.mapStack = board and board.map == "west" and MinimapCluster
		and floor(hud.Stacked(hud.Adopted(MinimapCluster), "BOTTOM") + 0.5) or 0
	local first, second = MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer
	local xp = Shy.addons.XP
	local room = xp and xp.UnderRoom and xp:UnderRoom()
	if room then
		now.under = room
	elseif first:IsShown() then
		now.under = first:GetHeight()
		now.second = now.under - 1   -- Blizzard stacks them sharing an edge
		if second:IsShown() then now.under = now.second + second:GetHeight() end
	end
	-- The minimap panel's size, and how far MinimapCluster's top right corner
	-- extends past the panel's (the cluster is what the layout places).
	local cl, cb, cr, ct = Into.Rect(MinimapCluster)
	local skin = Shy.addons.Skin
	local left, bottom, right, top, turned = nil, nil, nil, nil, nil
	if skin and skin.MinimapPanel then left, bottom, right, top, turned = skin:MinimapPanel() end
	if not left then left, bottom, right, top = cl, cb, cr, ct end
	local map = Into.Sub(spare, "map")
	map.width, map.height = left and right - left or L.MAP_UNREAD, top and top - bottom or L.MAP_UNREAD
	map.pastRight, map.pastTop = (cr and right) and cr - right or 0, (ct and top) and ct - top or 0
	now.map = map
	-- (Stood over its header, low, the panel's top is a map's height over the cluster's: how far the cluster reaches
	-- past it at the top is as it last hung under its header. Never seen hanging: none. Its size is read as it is.)
	if turned then
		now.map.pastTop = L.mapPastTop or 0
	elseif left then
		L.mapPastTop = now.map.pastTop
	end
	Mapped(now, spare)
	if Shy.wings.tracker then
		now.tracker = Shy.wings.tracker
	else
		local none = Into.Sub(spare, "tracker")
		none[1], none[2], none[3], none[4] = 0, 0, 0, 0
		now.tracker = none
	end
	-- The rows under the minimap: the micro menu and, unless ShyBags keeps the bags in its window and
	-- stands the default bar down, the bag bar; each at the largest size its slider has that fits the
	-- map's width less the pad either side of them in their tray. A frame's own width and height are in its units, whatever its scale: the row at 100%.
	now.bagsGone = Shy.addons.Bags ~= nil and Shy.addons.Bags.owns.bagbar == true
	-- The bags' row as it would stand, gone or not (L.WithBags).
	local room = now.map.width - 2 * Console.PAD
	now.bagsRow = Console.RowFit(Into.Natural(BagsBar, K.BAGS_NATURAL, Into.Sub(spare, "bagsNatural")), room,
		Range(System.Bags, Enum.EditModeBagsSetting.Size, Into.Sub(spare, "bagsRange")), Into.Sub(spare, "bagsRow"))
	now.column = Into.Sub(spare, "column")
	now.column.menu = Console.RowFit(Into.Natural(_G.MicroMenu, K.MENU_NATURAL, Into.Sub(spare, "menuNatural")), room,
		Range(System.MicroMenu, Enum.EditModeMicroMenuSetting.Size, Into.Sub(spare, "menuRange")), Into.Sub(spare, "menuRow"))
	now.column.bags = not now.bagsGone and now.bagsRow or nil
	-- As they stand: the size the layout in use keeps each row at. A setup writes it for the map as it was then,
	-- and Arrange.lua lays the rows by it (Console.Column's `fit`), whatever would be written for the map now.
	now.column.menu.stands = L.Held(System.MicroMenu, Enum.EditModeMicroMenuSetting.Size)
	now.bagsRow.stands = L.Held(System.Bags, Enum.EditModeBagsSetting.Size)
	-- The menu's drawer (Drawers.lua): with it on, a pull stands over the rows and, tucked, the column keeps
	-- only the pull's room (the rows slide down out of it over what hangs below); pinned out they take
	-- their room. The layout has pull and rows under the map and is written for the drawer tucked (a setup
	-- tucks it); while the deck stands in the column Arrange.lua hangs them under the guide instead, and
	-- what hangs under them follows the pin, live.
	now.drawer = T.db.menuDrawer and T.db.arrange and true or false
	local drawer = now.drawer and Shy.Drawer and Shy.Drawer.Find("menu")
	now.tucked = now.drawer and not (drawer and drawer:IsOpen())
	-- The group column: a raid frame's size for this console size, and whether Blizzard's party frames are
	-- the ones in use (ShyFrames' party row switched off, or no ShyFrames).
	now.raid = Console.Raid(now.size, Into.Sub(spare, "raid"))
	local frames = Shy.addons.Frames
	now.partyOurs = not (frames and frames.db and frames.db.units and frames.db.units.party)
	-- In a raid (or a party on the game's own frames) the group's frames hang from the top left corner, and the
	-- deck under them (Arrange.lua, Parts.lua).
	now.raiding = IsInRaid() or (IsInGroup() and not now.partyOurs)
	now.grouped = IsInGroup() and true or false   -- (the raid manager's tab shows: a map in the top left makes room)
	-- Your frames' sizes, for the layouts by role (Parts.lua, P.Role): ShyFrames' own while it draws them, else
	-- the game's frames' as they stand (a size the game won't tell is left to Parts' stand-ins).
	if frames and frames.Sizes then
		now.units = frames:Sizes()
	else
		local units = Into.Sub(spare, "units")
		now.units = units
		local tot = _G.TargetFrame and _G.TargetFrame.totFrame
		for i = 1, #Into.UNITS + 1 do
			local each = Into.UNITS[i]
			local key, frame = each and each[1] or "targettarget", each and _G[each[2]] or tot
			local w, h
			if frame then w, h = frame:GetSize() end
			if w and h and not issecretvalue(w) and not issecretvalue(h) and w > 0 and h > 0 then
				local size = Into.Sub(spare, key)
				size[1], size[2] = w, h
				units[key] = size
			end
		end
	end
	Mapped(now, spare)   -- (again: a head of your target's frames is as tall as they were just measured)
	-- The cockpit's rows: measured heights, or the defaults (see ROWS). Widths
	-- are kept for drawing only; they aren't part of the signature.
	now.height = UIParent:GetHeight()
	-- The screen's pixels to a unit: the vessel is planned on them (the pixel grid, below).
	local _, physical = GetPhysicalScreenSize()
	now.ppu = (physical and physical > 0 and now.height > 0) and physical / now.height or 1
	now.forms = GetNumShapeshiftForms()
	now.stances = now.forms > 0
	-- Our cooldown manager alone on a layout that isn't the console's: no housing under it, the game's bars as they
	-- stand. (A plan of another layout or size, L.Plan's, is the console's.)
	if ns.char.plate and not coming then
		now.alone, now.gameBars, now.gameFrames = true, Game.BarsTop(), Game.Frames(spare)
		now.gamePlayer, now.gamePad = Game.Player(spare), Game.PadBlock(spare)
		now.gameSpan = Game.Span(Into.Sub(spare, "gameSpan"))
	end
	now.viewer, now.wide, now.tall = Into.Sub(spare, "viewer"), Into.Sub(spare, "wide"), Into.Sub(spare, "tall")
	now.shown, now.count = Into.Sub(spare, "shown"), Into.Sub(spare, "count")
	local seen, k = ns.char.seen, now.scale
	for _, def in ipairs(ROWS) do
		local height = def.height
		local l, b, r, t, count = L.RowRect(def)
		-- A row with something showing in it (or secret: as it was) takes its room.
		now.shown[def.key] = l ~= nil
		if l then
			now.wide[def.key], now.tall[def.key], now.count[def.key] = (r - l) / k, (t - b) / k, count
			if not def.set then height = (t - b) / k end
			if HIDES[def.key] then
				seen[def.key] = seen[def.key] or {}
				seen[def.key][1], seen[def.key][2], seen[def.key][3] = (r - l) / k, (t - b) / k, count
			end
		elseif l == nil and HIDES[def.key] and seen[def.key] then
			-- A row shown only in combat keeps the room it had when last seen.
			now.wide[def.key], now.tall[def.key], now.count[def.key] = seen[def.key][1], seen[def.key][2], seen[def.key][3]
		elseif l == nil and HIDES[def.key] then
			-- Never seen: the room the cooldowns the character knows will take, as the viewer lays them out.
			local n = Known(def.key)
			if n and n > 0 then
				local size, gap, limit = def.height, def.gap or 2, def.limit or L.VIEWER.across
				local across, down = min(n, limit), math.ceil(n / limit)
				now.wide[def.key], now.tall[def.key], now.count[def.key] = across * (size + gap) - gap, down * (size + gap) - gap, n
			end
		end
		if def.key == "stances" and not now.stances then height = 0 end
		now.viewer[def.key] = height
	end
	-- The viewer has an active item for every tracked buff, shown or not.
	local tracked = _G.BuffIconCooldownViewer
	now.tracked = tracked and tracked.itemFramePool:GetNumActive() or 0
	-- And for every tracked bar: the room their home keeps (L.Flap), the same whether one is up or all of them
	-- (layout mode shows them all; a fight a few).
	local bars = _G.BuffBarCooldownViewer
	local pool = bars and bars.itemFramePool
	now.barsTracked = pool and pool.GetNumActive and pool:GetNumActive() or 0
	now.buffsIn, now.buffIcon = FitBuffs(now)
	now.viewer.buffs = BUFF_BASE * now.buffIcon / 100
	now.casting = L.Casting()
	-- Your weapons swinging (Swing.lua): the hand row opens for them, one bar or one per hand. The hands are
	-- planned before the row opens (it is one height either way), so the first blows find both bars there.
	local swing = ns.Swing
	now.swinging = swing ~= nil and swing.Wanted ~= nil and swing.Wanted() or false
	now.hands = swing ~= nil and swing.Hands ~= nil and swing.Hands() or 1
	now.present = L.Present(now, Into.Sub(spare, "present"))
	now.bareWant = Bare.Want(now.present, now.wide)
	now.bare = Bare.Held(now.bareWant, spare ~= nil)
	now.rackRight, now.rackLeft = RackBars(coming)
	local limits = Into.Sub(spare, "limits")
	limits.chatWidth = Range(System.ChatFrame, Enum.EditModeChatFrameDisplayOnlySetting.Width, Into.Sub(spare, "chatWidth"))
	limits.chatHeight = Range(System.ChatFrame, Enum.EditModeChatFrameDisplayOnlySetting.Height, Into.Sub(spare, "chatHeight"))
	limits.meterWidth = Range(System.DamageMeter, Meter.FrameWidth, Into.Sub(spare, "meterWidth"))
	limits.meterHeight = Range(System.DamageMeter, Meter.FrameHeight, Into.Sub(spare, "meterHeight"))
	limits.iconSize = Range(System.ActionBar, BarSetting.IconSize, Into.Sub(spare, "iconSize"))
	now.limits = limits
	return now
end

-- The inputs as one string. When it differs from the one saved at setup, the
-- console is stale (L.IsStale).
local function Signature(now)
	-- The first word is the layout's shape version: change it when the plan
	-- changes shape, so layouts written by older versions read as stale.
	-- The cockpit's position isn't included: it follows live (Move.lua).
	local parts = { "rows", Strength(), now.size, math.floor(now.height), now.forms,
		math.floor(now.viewer.stances), math.floor(now.viewer.utility), math.floor(now.viewer.essential), math.floor(now.viewer.display),
		math.floor(now.viewer.bars), math.floor(now.viewer.buffs), math.floor(now.screen), now.bar2 and 1 or 0, now.bar3 and 1 or 0, now.under, now.meter and 1 or 0, now.plates, now.rise,
		math.floor(now.map.width), math.floor(now.map.height), math.floor(now.map.pastRight), math.floor(now.map.pastTop),
		now.rackLeft or -1, now.rackRight or -1, math.floor(now.column.menu.h + 0.01), math.floor((now.column.bags and now.column.bags.h or 0) + 0.01),
		now.partyOurs and 1 or 0, now.drawer and 1 or 0 }
	for _, wing in ipairs({ now.chat or {}, now.meter or {} }) do
		for i = 1, Console.SIDES do parts[#parts + 1] = wing[i] or 0 end
	end
	if now.style ~= Console.STYLE then parts[#parts + 1] = now.style end
	if now.ours then parts[#parts + 1] = "ours" end   -- (the bars ours: Console.Build's want.ours)
	if now.facts then parts[#parts + 1] = "facts" .. now.facts end
	-- (Only where the meter stands on a window of its own layout: elsewhere it changes nothing.)
	local roofed = Console.ROLE[now.style] and Console.ROLE[now.style].meter
	if now.roofFacts and (roofed == "second" or roofed == "chat") then parts[#parts + 1] = "roof" .. now.roofFacts end
	if (now.footStack or 0) > 0 then parts[#parts + 1] = "foot" .. now.footStack end
	if (now.topStack or 0) > 0 then parts[#parts + 1] = "top" .. now.topStack end
	if (now.mapStack or 0) > 0 then parts[#parts + 1] = "map" .. now.mapStack end
	-- (One layout's plan that changed shape says so here, as the first word does for all. The map in the middle: its
	-- two side bars stand in one block.)
	local board = Console.ROLE[now.style]
	if board and (board.map == "mid" or board.middle) and now.rackLeft and now.rackRight then parts[#parts + 1] = "block" end
	-- (The low map by its width alone: its height turns with it, over its header or under.)
	-- (To the nearest whole: measured, it wavers in its last bits.)
	if now.low then parts[#parts + 1] = math.floor(now.low.width + 0.5) end
	return table.concat(parts, " ")
end

L.Signature = Signature

-- Placements

local function BarSettings(size, spacing, more)
	local out = more or {}
	out[BarSetting.Orientation] = Enum.ActionBarOrientation.Horizontal
	out[BarSetting.NumRows] = 1
	out[BarSetting.IconSize] = Stored(System.ActionBar, BarSetting.IconSize, size)
	out[BarSetting.IconPadding] = Stored(System.ActionBar, BarSetting.IconPadding, spacing)
	return out
end

local function Twelve()
	return { [BarSetting.NumIcons] = Stored(System.ActionBar, BarSetting.NumIcons, Console.BUTTONS) }
end

-- A bottom bar in the housing. `fades`: a bar whose showing the layout writes (now.barsShow): always, the minimal
-- layout's too (Drawers.lua fades its bars in while you point at them).
-- Each bar is docked on the bar in the row under it (by its frame's name), its foot that many rows' pitch over that
-- bar's foot; the lowest stands on the screen. Edit Mode keeps a bar anchored to another as snapped to it: dragged,
-- the lowest bar carries the bars docked on it, and one dragged off them comes away with what is docked on it in turn.
-- (By their feet, as everything here: this client's Edit Mode misplaces a frame anchored by its top.)
local Row
do
	local ROW_FRAMES = { main = "MainActionBar", bar2 = "MultiBarBottomLeft", bar3 = "MultiBarBottomRight" }
	local function RowUnder(g, row)
		local below
		for _, key in ipairs(g.order or g.stacked or {}) do
			if key == row then return below end
			if ROW_FRAMES[key] then below = key end
		end
		return nil
	end

	function Row(index, row, more, fades)
		return {
			system = System.ActionBar, index = index, ours = true, gameBar = true,
			place = function(g)
				local below = RowUnder(g, row)
				if below then return "BOTTOM", "BOTTOM", 0, g.rows[row] - g.rows[below], ROW_FRAMES[below], g.rows[row] end
				return "BOTTOM", "BOTTOM", g.x or 0, g.rows[row]
			end,
			settings = function(_, now)
				local out = BarSettings(Console.ICON, Console.SPACING, Twelve())
				for setting, value in pairs(more or {}) do out[setting] = value end
				if fades and now.barsShow ~= nil then out[BarSetting.VisibleSetting] = now.barsShow end
				return out
			end,
		}
	end
end

-- The pet bar, in its deck (Console.Build's g.pet, Console.PET.row): the bars' own button and gap, under the main
-- housing, in its middle, for every class.
-- The console's own in every layout (`since`: from that L.SHAPE on, so an update takes it in where it stands).
local function End(index, side)
	local pet = Console.PET
	return {
		system = System.ActionBar, index = index, ours = true, since = L.SINCE.pet,
		place = function(g) return "BOTTOM", "BOTTOM", 0, g.petRow end,
		settings = function() return BarSettings(pet.row.icon, pet.row.spacing) end,
	}
end

-- The cockpit's plan: x from the screen's centre, y from its bottom. Every
-- piece is placed by its bottom edge: this client's Edit Mode misplaces a frame
-- anchored by its top.
--   top, foot              the box
--   gems, gemsLeft         essential cooldowns: bottom and left
--   blades                 right end of the blades' slot
--   bars                   bottom of the display
--   row, utilityLeft       bottom of the small tiles; left of the utility cooldowns
--   cast, castLeft, castWidth, castHeight, castSide, castGap   the hand row and the cast bar's icon in it (a square
--                          of the row's height at its left end, castGap from the bar); castIn: "block" (joined to
--                          the display's block, a seam under its last bar) or "own" (in a frame of its own)
--   casting, swinging      the row is open, for the cast bar or the swing timer: the plate's foot (foot) is castFoot,
--                          else restFoot; low is the lower (with no block, what hangs under it too: the vessel's
--                          lowest point)
--   hangs                  the foot of what hangs under the plate's foot (the foot row's lower half, a second
--                          utility row, the buffs' places there); nil: nothing does
--   hand                   the swing timer in the row: icons, bars and the seams between ({ left, bottom, right, top }
--                          lists; a weapon in each hand mirrors the main hand's at the right end); rects.swing its box
--   buffsIn, buffsRight, buffs   tracked buffs: "top" | "foot" (sharing a row) | "row" | "head" (their own),
--                          right end, bottom
--   buffsSpan              width of the tracked buffs' row with every place filled
--   over, above            bottom of what goes above the box
--   barsLeft, barsFoot     the tracked bars' seat, in their flap (nil when they are out)
--   present                what the vessel holds (L.Present)
--   scale, barsSide        the vessel's settings this plan was made with
--   m, px, scales, ppu     the grid's measures in units and in pixels, each piece's scale by seat key, and
--                          the screen's pixels a unit
--   strip                  the Shift strip's bay (L.Bay)
--   rects                  { left, bottom, right, top } per piece, for the art; barsWing is the bars' flap
-- L.Seated plans in whole pixels about (x, top);
-- L.Cockpit then adds the bars' flap and the strip's bay and turns the plan into the screen's units.
local TILE_GAP = 2   -- the small tiles' gap: the stance bar's icon padding (the game's least) and the utility cooldowns'

-- The pixel grid
--
-- The vessel is planned in whole screen pixels and only then turned into the screen's units, so every
-- padding, seam and edge lands on a pixel at any size and UI scale. A design unit is `s` pixels (the size
-- times the screen's pixels a unit); each measure is rounded once, here, and used everywhere:
--   pad, tight, clear, slot, frame, seam, rib   the plate's padding (the same on every side), the gap between
--                         its rows, between two groups of a row (and two pieces), a slot's reach, the block's
--                         frame and seams, the rib
--   gem, tile, buff       an icon; with its gap (gemGap ...) a whole number of pixels (gemPitch ...), so every
--                         icon of a row is drawn alike and a row grows by exactly that with each one learned
--   displayW, health, power   the display: whole fifths of a pixel a unit, which keep its 15 and 10 whole
--   bladesW, bladesH, barW, barH, cell   the blades, a tracked bar, a button of the Shift strip
-- The game sizes a frame's contents together, so each piece gets the scale that gives its measures
-- (scales, by seat key). The icons' differ from the size by a hundredth or so; the display's goes in steps
-- of a fifth of a pixel a unit, so two sizes close together can share its step while the icons differ.
-- A button of the Shift strip; the smallest it is drawn in three rows, and in two.
local STRIP_CELL, STRIP_GOOD, STRIP_LEAST = 24, 20, 16

local function Round(v) return floor(v + 0.5) end
local function Half(v) return floor(v / 2) end

-- An icon and its gap for a whole pitch.
local function Pitch(size, gap, pitch)
	local icon = Round(size * pitch / (size + gap))
	return icon, pitch - icon, pitch
end

function L.Grid(now, k)
	k = k or L.Scale(now)
	local ppu = now.ppu or 1
	local s = k * ppu
	local function Px(units) return max(1, Round(units * s)) end
	local m = { ppu = ppu, k = k, s = s }
	m.pad, m.tight, m.clear, m.slot, m.frame, m.rib = Px(PAD_IN), Px(TIGHT), Px(CLEAR), Px(SLOT_PAD), Px(BAR_FRAME), Px(RIB)
	local G = L.GRID
	local fifth = max(G.fifthLeast, Round(G.fifth * s))
	m.displayW, m.health, m.power = DISPLAY_W * fifth / G.fifth, HEALTH * fifth / G.fifth, POWER * fifth / G.fifth
	m.seam = max(1, Round(BARS_GAP * fifth / G.fifth))
	m.gem, m.gemGap, m.gemPitch = Pitch(GEM_SIZE, GEM_GAP, max(G.pitchLeast, Round((GEM_SIZE + GEM_GAP) * s)))
	m.tile, m.tileGap, m.tilePitch = Pitch(TILE_SIZE, TILE_GAP, max(G.pitchLeast, Round((TILE_SIZE + TILE_GAP) * s)))
	m.buffBase = now.viewer and now.viewer.buffs or BUFF_BASE * BUFF / 100
	m.buff, m.buffGap, m.buffPitch = Pitch(m.buffBase, BUFF_GAP, max(G.pitchLeast, Round((m.buffBase + BUFF_GAP) * s)))
	m.bladesH = max(G.bladesLeast, Round(BLADES_H * s))
	m.bladesW = m.bladesH * BLADES_W / BLADES_H
	-- A tracked bar is the health bar's height, on the same fifth-pixel grid. The 30 template is drawn at
	-- BAR_H / 30 and the seat's scale puts that, and the 220, on these pixels (see scales.bars).
	m.barH = BAR_H * fifth / G.fifth
	m.barGap = max(1, Round(BAR_GAP * fifth / G.fifth))
	m.barPitch = m.barH + m.barGap
	m.barW = Round(BAR * m.barH / BAR_H)
	m.cell, m.cellGood, m.cellLeast = Px(STRIP_CELL), Px(STRIP_GOOD), Px(STRIP_LEAST)
	-- The cast bar's row: the health bar's height, so the spell's picture is as tall as a bar with its frame.
	m.castH = m.health
	local tiles = m.tilePitch / (TILE_SIZE + TILE_GAP) / ppu
	m.scales = {
		display = fifth / G.fifth / ppu, swing = fifth / G.fifth / ppu, essential = m.gemPitch / (GEM_SIZE + GEM_GAP) / ppu,
		utility = tiles, stances = tiles, totems = tiles, buffs = m.buffPitch / (m.buffBase + BUFF_GAP) / ppu,
		bars = m.barH / (BAR_H * ppu), blades = m.bladesH / BLADES_H / ppu, cast = k,
	}
	return m
end

-- Sets a row's icon ("gem", "tile", "buff") to `want` pixels: the whole pitch that gives it. A layout asks so
-- that what stands on one line is as tall, or at least centred on a whole pixel with it.
local function Sized(m, key)
	if key == "gem" then return GEM_SIZE, GEM_GAP, { "essential" } end
	if key == "buff" then return m.buffBase, BUFF_GAP, { "buffs" } end
	return TILE_SIZE, TILE_GAP, { "utility", "stances", "totems" }
end

local function SetPitch(m, key, pitch)
	local size, gap, seats = Sized(m, key)
	m[key], m[key .. "Gap"], m[key .. "Pitch"] = Pitch(size, gap, pitch)
	for _, seat in ipairs(seats) do m.scales[seat] = pitch / (size + gap) / m.ppu end
end

function L.Tune(m, key, want)
	local size, gap = Sized(m, key)
	local pitch = Round(want * (size + gap) / size)
	for _, try in ipairs({ pitch, pitch + 1, pitch - 1 }) do
		if Round(size * try / (size + gap)) == want then
			pitch = try
			break
		end
	end
	SetPitch(m, key, pitch)
end

-- The same icon a pixel taller or shorter, whichever is nearer its drawn size, when it and `beside` differ
-- in evenness: two things centred on one line then share its pixel.
function L.Even(m, key, beside)
	if (m[key] - beside) % 2 == 0 then return end
	local size = Sized(m, key)
	L.Tune(m, key, size * m.s < m[key] and m[key] - 1 or m[key] + 1)
end

-- A row of `count` icons made to fit `room` pixels: the biggest whole pitch that does, never under `least`
-- of its own (then nothing changes and it answers false). With `beside`, a pitch whose icon is centred on a
-- whole pixel with something that tall is taken first.
function L.Squeeze(m, key, count, room, least, beside)
	local size, gap = Sized(m, key)
	local pitch = m[key .. "Pitch"]
	local fits, match
	for try = pitch, max(L.GRID.squeezeLeast, math.ceil(pitch * least)), -1 do
		local icon = Round(size * try / (size + gap))
		if count * try - (try - icon) <= room then
			fits = fits or try
			if not beside or (icon - beside) % 2 == 0 then
				match = try
				break
			end
		end
	end
	if not fits then return false end
	if (match or fits) ~= pitch then SetPitch(m, key, match or fits) end
	return true
end

-- A plan begun: its grid, its top edge's middle on a pixel, and what the vessel holds. In pixels (x from the
-- screen's middle, y from its foot) until L.Cockpit turns it into units.
function L.Begin(now, top)
	local m = L.Grid(now)
	local c = { m = m }
	c.x = Round((T.db.cockpitX or 0) * m.ppu)
	c.top = Round((top or floor(now.height * T.db.cockpit / 100 + 0.5)) * m.ppu)
	c.present = now.present or L.Present(now)
	-- (Bare: the plate holds none of the rows it waits for, and the stance bar stands on the bars' block.)
	c.bare = Bare.Of(now, c.present) or nil
	if c.bare then c.present = Bare.Present(c.present) end
	-- (A layout whose party stands in a row on the plate, your frames out by your character: the extra ability comes
	-- up beside the plate, L.Over. With your frames on the bars' shoulders that place is theirs.)
	local role = not now.alone and Console.ROLE[now.style]
	c.partyRow = role and role.group.low == true and role.frames == nil or nil
	-- (With your frames there, it comes up over the party's row instead: c.partyRise, the row's height.)
	c.partyRise = role and role.group.low == true and role.frames ~= nil and not now.raiding and not now.partyOurs
		and ns.Parts.RowTall(now) or nil
	return c, m
end

-- The rows every layout is made of, in pixels: what each holds, how wide and tall it is, and the room it
-- keeps. A row is counted, not measured: so many icons at the grid's pitch, whatever the frames say to a
-- fraction. No sockets: the rows stand in the plate, `tight` apart, and the plate hugs them.
-- `fit`: the width a row may take ({ tiles =, buffs = }); one that is longer is drawn smaller until it fits
-- (L.Squeeze), so the plate keeps its width however much is learned.
function L.Lines(c, now, fit)
	local m, present = c.m, c.present
	local wide, tall, shown = now.wide or {}, now.tall or {}, now.shown or {}
	-- A row's icons across and down, and how many in all. Counted from the icons that show (Now's count)
	-- and the row's shape, which say the same at whatever scale the row stands; from its width where there
	-- is no count. nil for a row never seen.
	local function Count(key, size, gap)
		local w, h, n = wide[key], tall[key] or size, (now.count or {})[key]
		if not w then return nil end
		local pitch = size + gap
		if not n or n < 1 or h <= 0 then
			local across, down = max(1, Round((w + gap) / pitch)), max(1, Round((h + gap) / pitch))
			return across, down, across * down
		end
		local best, miss
		for across = 1, n do
			local shape = (across * pitch - gap) / (math.ceil(n / across) * pitch - gap)
			local off = abs(shape * h / w - 1)
			if not miss or off < miss then best, miss = across, off end
		end
		return best, math.ceil(n / best), n
	end
	local r = {}
	-- The utility cooldowns as they were last seen; never seen, there are none to keep room for.
	local utilityAcross, utilityDown = Count("utility", TILE_SIZE, TILE_GAP)
	utilityAcross, utilityDown = utilityAcross or 0, utilityDown or 1
	if fit then
		local stances = (present.stances and (now.forms or 0) > 0) and now.forms or 0
		local utility = present.utility and utilityAcross or 0
		if fit.tiles and stances + utility > 0 then
			L.Squeeze(m, "tile", stances + utility, fit.tiles - ((stances > 0 and utility > 0) and (m.clear - m.tileGap) or 0), L.SQUEEZE.tiles)
		end
		if fit.buffs and present.buffs and (now.tracked or 0) > 0 then L.Squeeze(m, "buff", now.tracked, fit.buffs, L.SQUEEZE.buffs) end
	end
	-- The gems: one row, however many (the viewer never wraps: GEMS). Longer than the plate, they're drawn smaller
	-- until they fit. Unseen, the room of two.
	local _, _, gems = Count("essential", GEM_SIZE, GEM_GAP)
	gems = gems or 2
	if fit and fit.gems and present.gems then L.Squeeze(m, "gem", gems, fit.gems, L.SQUEEZE.gems) end
	local across, down = gems, 1
	r.gemsWide, r.gemsTall = across * m.gemPitch - m.gemGap, down * m.gemPitch - m.gemGap
	-- How many there are, across and in all, for a drawing of them (the last row may not be full).
	c.gemsAcross, c.gemsCount = across, gems
	-- They take room only while they show (out of a fight they may not): the plate hugs what shows.
	r.gems = present.gems and shown.essential ~= false
	-- The small tiles: the stances, then the utility cooldowns, `clear` between. The utility cooldowns that
	-- show nothing are 0 wide; tilesRoom is the row with them. Seats go by the room, so nothing is seated
	-- anew when they come with a fight; only the plate's edge goes by what shows.
	local forms = now.forms or 0
	-- Forms alone do not grow the plate: a warrior always has stances, and the foot stays hugged until
	-- those icons (or the utility cooldowns) actually show. `shown.stances ~= false` keeps a plan that
	-- has not measured the row yet (drawings, the pixel grid) as it was.
	c.stanceWidth = (present.stances and forms > 0 and now.shown.stances ~= false) and (forms * m.tilePitch - m.tileGap) or 0
	local room = (present.utility and utilityAcross > 0) and (utilityAcross * m.tilePitch - m.tileGap) or 0
	r.utility = shown.utility ~= false and room or 0
	r.tilesTall = (room > 0 and utilityDown or 1) * m.tilePitch - m.tileGap
	local function Both(utility) return c.stanceWidth + utility + ((c.stanceWidth > 0 and utility > 0) and m.clear or 0) end
	r.tilesW, r.tilesRoom = Both(r.utility), Both(room)
	-- The tracked buffs: a place for every one tracked, up or not.
	r.count = now.tracked or 0
	c.buffsSpan = r.count > 0 and (r.count * m.buffPitch - m.buffGap) or 0
	-- The buffs that are up, from the first to the last of them: the row's shape gives how many places that is.
	local places = L.BUFF_PLACES
	if wide.buffs and (tall.buffs or 0) > 0 then
		places = max(1, Round((wide.buffs / tall.buffs * m.buffBase + BUFF_GAP) / (m.buffBase + BUFF_GAP)))
	end
	r.buffsWide = places * m.buffPitch - m.buffGap
	r.buffH = m.buff
	r.buffsUp = present.buffs and r.count > 0
	-- A rogue's blades in their slot.
	r.blades = now.blades and true or false
	r.bladesW, r.bladesH = m.bladesW + 2 * m.slot, m.bladesH + 2 * m.slot
	-- The display's bars a seam apart (a druid's mana the third).
	r.displayH = m.health + m.seam + m.power + ((now.altH or 0) > 0 and (m.seam + m.power) or 0)
	r.span = m.displayW + 2 * m.frame   -- the block's width: what seated and stacked set every row on
	-- The hand row is open while a cast is up or your weapons swing: it joins the block, and the plate's foot
	-- goes down with it, the foot row riding the foot still. A cast takes the row from the swing. (The stance
	-- bar and the totem bar are protected: in a fight the game holds them where they are until it ends, and
	-- Shy.HUD seats them then; Swing.lua opens the row as such a fight begins, and holds it open until it ends.)
	r.cast = present.cast and now.casting == true
	r.swing = present.swing and now.swinging == true and not r.cast
	r.open = r.cast or r.swing
	r.hands = now.hands == 2 and 2 or 1
	return r
end

-- How far a second row of utility cooldowns hangs under the first. The first row is the one on the
-- border; one row hangs nothing.
function L.Hang(m, tall)
	return max(0, (tall or 0) - m.tile)
end

-- The display's block with its top at `y`, or its seat waiting: returns its foot.
function L.Stand(c, r, y)
	local m, present = c.m, c.present
	c.displayLeft = c.x - m.displayW / 2
	if present.display then
		c.bars = y - m.frame - r.displayH
		return c.bars - m.frame
	end
	c.bars = y - r.displayH
	return y
end

-- A plan's rects, and the hand row: the block's width, the spell's picture a square of the row's height, then
-- a seam, then the bar. It is a row of the plate in every layout: it joins the block (a seam under its last bar,
-- in the block's frame) while the vessel holds the display (`c.castJoin`), else it stands where the block would
-- (`c.blockTop`) in a frame of its own. The plate's foot is lower by the row while it is open (a cast, your
-- weapons swinging) and the foot row, if any, rides it down (the builder has moved it, `c.grown`).
-- c.restFoot keeps the plate's foot at rest, c.castFoot the vessel's foot with the row open, c.low the lower.
function L.Finish(c, r, box, blades)
	local m, present = c.m, c.present
	local s = m.slot
	local tilesRight = c.utilityLeft + r.utility
	local ub = c.utilityRow or c.row
	local tilesBottom = min(c.row, ub)
	-- The foot row from the first utility cooldown to the last stance, or round whichever of them there is.
	local stances = c.stanceWidth > 0 and { c.stancesLeft, c.row, c.stancesLeft + c.stanceWidth, c.row + m.tile } or nil
	local tl = (stances and r.utility == 0) and stances[1] or c.utilityLeft
	local tr = stances and stances[3] or tilesRight
	c.rects = {
		box = box,
		gems = { c.gemsLeft - s, c.gems - s, c.gemsLeft + r.gemsWide + s, c.gems + r.gemsTall + s },
		blades = blades,
		display = { c.displayLeft, c.bars, c.displayLeft + m.displayW, c.bars + r.displayH },
		stances = stances,
		utility = { c.utilityLeft, ub, tilesRight, ub + max(r.tilesTall, m.tile) },
		tiles = { tl - s, tilesBottom - s, tr + s, c.row + m.tile + s },
		buffs = { c.buffsRight - r.buffsWide, c.buffs, c.buffsRight, c.buffs + r.buffH },
	}
	local F, H = m.frame, m.castH
	local bl = c.displayLeft - F
	local br = bl + m.displayW + 2 * F
	local joined = c.castJoin and present.display
	-- The row's top, and how much lower the plate's foot is with it open: a seam and the row in the block; the
	-- row in its frame, and the gap under it, with no block.
	local top = joined and (c.bars - m.seam) or (c.blockTop - F)
	local grow = joined and (m.seam + H) or (H + 2 * F + m.tight)
	c.castIn = joined and "block" or "own"
	c.cast = top - H
	c.castLeft = bl + F + H + m.seam
	c.castWidth = br - F - c.castLeft
	c.castHeight, c.castSide, c.castGap = H, H, m.seam
	-- The row's rect: with its frame, or up to the seam that joins it to the block.
	c.rects.cast = { bl, c.cast - F, br, joined and top or (top + F) }
	-- The swing in the same row: the row inside its frame is the swing's box (rects.swing). Its weapon's
	-- picture where the spell's is, a seam, the bar; with a weapon in each hand the off hand's mirrors it at
	-- the right end, the two bars a seam apart.
	if present.swing then
		local il, ir, y0, y1, seam = bl + F, br - F, c.cast, c.cast + H, m.seam
		local hand = { icons = { { il, y0, il + H, y1 } }, bars = {}, seams = { { il + H, y0, c.castLeft, y1 } } }
		if r.hands == 2 then
			-- The bars alike: an odd unit left over widens the seam between them.
			local inner = ir - H - seam - c.castLeft
			local left = Half(inner - seam)
			local gap = inner - 2 * left
			local mid = c.castLeft + left
			hand.bars[1] = { c.castLeft, y0, mid, y1 }
			hand.bars[2] = { mid + gap, y0, ir - H - seam, y1 }
			hand.seams[2] = { mid, y0, mid + gap, y1 }
			hand.seams[3] = { ir - H - seam, y0, ir - H, y1 }
			hand.icons[2] = { ir - H, y0, ir, y1 }
		else
			hand.bars[1] = { c.castLeft, y0, ir, y1 }
		end
		c.hand = hand
		c.rects.swing = { il, y0, ir, y1 }
	end
	c.casting, c.swinging = r.cast, r.swing
	if r.open and not c.grown then box[2] = box[2] - grow end
	c.restFoot = r.open and (box[2] + grow) or box[2]
	c.castFoot = c.restFoot - grow
	c.low = min(c.restFoot, c.castFoot)
	-- With no block (a layout by role) the vessel stands on its lowest point, so that is what hangs under the
	-- plate's foot too, the row open: it never reaches into what stands under the vessel (the bars).
	if not joined and c.hangs then c.low = min(c.low, r.open and c.hangs or (c.hangs - grow)) end
	c.foot = box[2]
	return c
end

-- The cooldown manager's one layout: three rows in one plate set on the display's span, which the plate always
-- is: its width never changes as cooldowns are learned, and the bars stand `pad` in from it on every side. It
-- is a mirror: what you press stands at the left, what is happening to you at the right. The top row: the
-- gems at the left, growing rightward (a second row of them stands over the first); a rogue's blades, else
-- the tracked buffs, at the right. The display's block. The foot row: the utility cooldowns at the left, the
-- stances (a shaman's totems) at the right end, a rogue's tracked buffs left of the stances. Tracked buffs too many to stand beside what they share a row
-- with are drawn a little smaller, and past that stand in a row of their own over the vessel. A row that
-- holds nothing takes no room, except the gems', which keeps the room it had while they wait for a fight, so
-- nothing moves when one starts. The gems (and the blades) ride the plate's top edge and the first row of
-- tiles rides its foot, half of each outside it, so the plate is a band round the display with the rows
-- mounted on it. A second row of utility cooldowns hangs under that first row. With nothing to ride an
-- edge, the edge is `pad` from the bars, like the sides, and the tracked buffs
-- stand at its right end where they would ride: the plate is never shaped by a buff, which comes and goes
-- all through a fight. The cast bar in its piece under it all.
function L.Seated(now, top)
	local c, m = L.Begin(now, top)
	local present = c.present
	local P, G, CL = m.pad, m.tight, m.clear
	local W = m.displayW + 2 * m.frame
	local cl = c.x - W / 2
	local cr = cl + W
	-- What shares a row is centred on one line with it.
	local beside = now.blades and "tile" or "gem"
	-- (A rogue's gems leave the blades their slot at the row's right end.)
	local fit = { tiles = W, buffs = W, gems = W - (now.blades and (m.bladesW + 2 * m.slot + CL) or 0) }
	local r = L.Lines(c, now, fit)
	L.Even(m, "buff", m[beside])
	r = L.Lines(c, now, fit)
	-- Where the tracked buffs go: beside the gems; a rogue's beside the tiles; else a row of their own.
	local taken = r.blades and r.tilesRoom or (present.gems and r.gemsWide or 0)
	local room = W - taken - (taken > 0 and CL or 0)
	local share = r.buffsUp and (c.buffsSpan <= room or L.Squeeze(m, "buff", r.count, room, L.SQUEEZE.share, m[beside]))
	if share then r = L.Lines(c, now, fit) end
	local topShare, footShare = share and not r.blades, share and r.blades
	local own = r.buffsUp and not share
	local left, right = cl - P, cr + P
	-- The row that rides the top edge: the gems' first row (their room kept while they are the vessel's, shown
	-- or not), the blades, the buffs that share it.
	-- The plate's edge rides it only for the gems and the blades: tracked buffs come and go all through a
	-- fight (the game keeps a place for each, up or not), so the plate is never shaped by them, in no layout.
	local band = max(present.gems and m.gem or 0, topShare and r.buffH or 0, r.blades and r.bladesH or 0)
	local shows = max(r.gems and m.gem or 0, r.blades and r.bladesH or 0)
	local y, edge, blades = c.top, nil, nil
	c.gemsLeft, c.gems = cl, y - m.gem
	c.buffsIn, c.buffsRight, c.buffs = "top", cr, c.top
	if band > 0 then
		local foot = y - band
		if shows > 0 then edge = y - Half(band) end
		c.gems = foot + Half(band - m.gem)
		if r.blades then
			c.blades = cr - m.slot
			local by = foot + Half(band - m.bladesH)
			blades = { c.blades - m.bladesW, by, c.blades, by + m.bladesH }
		end
		if topShare then c.buffs = foot + Half(band - r.buffH) end
		y = foot - G
	end
	if band == 0 then y = y - P end
	-- Nothing rides the top edge: the plate hugs what it holds.
	edge = edge or (y + P)
	-- Tracked buffs with no row to share stand over the vessel at its right end: over the gems while those
	-- show, else over the plate. They come and go all through a fight, so they are given no room in the plate
	-- that would stand empty without them. A group apart, `clear` over what they stand on: the game's alert
	-- round a cooldown (a flash, marching ants) reaches past the icon, and must not reach into them.
	local stand = r.gems and (c.gems + r.gemsTall) or (shows > 0 and c.top or edge)
	if own then c.buffsIn, c.buffs = "above", stand + CL end
	local blockTop = y
	y = L.Stand(c, r, y)
	c.blockTop = blockTop
	-- The hand row while it is open (a cast, your weapons swinging) is a row of the plate in every layout: it joins
	-- the block, a seam under its last bar, or with no block it stands where the block would, in a frame of its
	-- own. What is under it goes down with the plate's foot: the foot row rides it still.
	c.castJoin = present.display
	if r.open then
		y = y - (c.castJoin and (m.seam + m.castH) or (m.castH + 2 * m.frame))
		c.grown = true
	end
	if y ~= blockTop then y = y - G end
	-- The foot row: the first row of tiles rides the plate's foot, half above it and half below. A second
	-- row of utility cooldowns hangs under that and does not move it. The utility cooldowns' room is kept
	-- while they wait for a fight, so the seats stay put when one starts; only the plate's edge goes by
	-- what shows.
	local first = m.tile
	local hang = (present.tiles and r.tilesRoom > 0) and L.Hang(m, r.tilesTall) or 0
	local ride = (present.tiles and r.tilesRoom > 0) and first or 0
	local footH = max(ride, footShare and r.buffH or 0)
	local footShows = (present.tiles and r.tilesW > 0) and first or 0
	local hug = (y ~= blockTop and y + G or y) - P   -- the foot with nothing hanging from it
	-- The utility cooldowns from the left end, under the gems; the stances at the right end, under what is on you.
	-- The stance bar's seat goes by the forms the character has, shown or not, so it stands at the right end
	-- the moment it shows.
	local forms = now.forms or 0
	c.utilityLeft = cl
	c.stancesLeft = cr - max(c.stanceWidth, forms > 0 and (forms * m.tilePitch - m.tileGap) or 0)
	c.totemsRight = cr
	if footH > 0 then
		c.row = y - footH + Half(footH - first)
		if footShare then
			c.buffsIn = "foot"
			c.buffsRight = c.stancesLeft - (c.stanceWidth > 0 and CL or 0)
			c.buffs = y - footH + Half(footH - r.buffH)
		end
		-- The foot runs through the first row while it shows; what hangs under it (the rest of that row, a second
		-- utility row, the buffs' places there) reaches down to `hangs`.
		c.foot = footShows > 0 and (y - Half(footH)) or hug
		c.hangs = (footShows > 0 or footShare or hang > 0) and (y - footH - hang) or nil
	else
		c.row = y - m.tile
		c.foot = hug
	end
	c.utilityRow = c.row - hang
	-- What goes above the vessel stands over the topmost thing there, the buffs' places with a buff up or not.
	c.over = max(stand, (own or topShare) and (c.buffs + r.buffH) or stand) + CL
	c.above = c.over
	c.shows = { gems = r.gems, utility = r.utility > 0, buffs = r.buffsUp }
	return L.Finish(c, r, { left, c.foot, right, edge }, blades)
end

-- The tracked bars' flap: a plate of the vessel's make beside it (c.barsSide), joined by a rib where the two
-- overlap. The first bar's foot is the health bar's; more bars grow upward. The wing hugs the bars with the
-- plate's padding (Console.BarsPad). Nothing when the bars are out.
function L.Flap(c, now)
	local present, m = c.present, c.m
	if not present.bars then
		c.barsLeft, c.barsFoot, c.rects.bars, c.rects.barsWing, c.rects.rib, c.barsUp = nil, nil, nil, nil, nil, nil
		return
	end
	local box, wide = c.rects.box, now.wide or {}
	local up = wide.bars and ((now.count or {}).bars or max(1, Round((now.viewer.bars + BAR_GAP) / K.BAR_PITCH))) or 2
	-- A home of their own keeps room for every bar tracked, not only those up now.
	c.barsUp = (now.barsTracked or 0) > 0 and now.barsTracked or up
	local barsH = up * m.barPitch - m.barGap
	local pad = Console.BarsPad(c, m.ppu, true)
	local w, h = m.barW + 2 * pad, barsH + 2 * pad
	local display = present.display and c.rects.display
	local foot = display and (display[4] - m.barH) or (box[2] + m.pad)
	local bottom = foot - pad
	local function Band()
		local y0, y1 = max(bottom, box[2]), min(bottom + h, box[4])
		if y1 < y0 then y0, y1 = box[2], box[2] end
		return y0, y1
	end
	local left
	if c.barsSide == "right" then
		left = box[3] + m.rib
		local y0, y1 = Band()
		c.rects.rib = { box[3], y0, left, y1 }
	else
		left = box[1] - m.rib - w
		local y0, y1 = Band()
		c.rects.rib = { left + w, y0, box[1], y1 }
	end
	c.rects.barsWing = { left, bottom, left + w, bottom + h }
	c.barsLeft, c.barsFoot = left + pad, foot
	c.rects.bars = { c.barsLeft, c.barsFoot, c.barsLeft + m.barW, c.barsFoot + barsH }
end

-- The tracked bars' home in a classic layout, or over the game's own one: clear of everything round it, a bar wide
-- and as tall as every bar tracked (c.barsUp), growing up (Parts.lua's ClassicBars, AloneBars).
function L.Beside(c, now)
	if now and now.alone then return ns.Parts.AloneBars(now, c) end
	return ns.Parts.ClassicBars(Console.Build(now), now, c)
end

-- The tracked bars' home `r` where the player dragged it in layout mode (ns.char.barsAt: its left edge from the
-- screen's middle, its top edge and its foot), its size kept and inside the screen's corners; as planned
-- otherwise. Bars that grow up (`grow`) keep the foot they were dropped on, bars that hang down their top.
function L.Moved(r, now, grow)
	local at = ns.char.barsAt
	if not at then return r end
	local w, h = r[3] - r[1], r[4] - r[2]
	local edge = now.screen / 2 - CORNER
	local l = max(-edge, min(edge - w, at[1]))
	local top = grow == "up" and at[3] and at[3] + h or at[2]
	top = max(CORNER + h, min(now.height - CORNER, top))
	return { l, top - h, l + w, top }
end

-- The tracked bars moved to a home of their own (c.barsApart; a layout by role: Parts.lua's P.BarsHome), in
-- screen units: `r` its housing, the bars inside it by the plate's padding (Console.BarsPad), as wide as it. `grow`
-- is the edge it keeps: "down" hangs the bars from its top edge, "up" stands them on its foot; the bars that show
-- are seated against that edge (Seat) and the housing hugs them from it (Cockpit.lua's Flap).
function L.Home(c, r, grow)
	-- (Its edges on whole screen pixels, as the flap's are, so its line and the bars' icons fall on them.)
	local ppu = c.ppu or 1
	r = { Round(r[1] * ppu) / ppu, Round(r[2] * ppu) / ppu, Round(r[3] * ppu) / ppu, Round(r[4] * ppu) / ppu }
	local pad = Console.BarsPad(c, ppu)
	c.rects.barsWing, c.rects.rib, c.barsApart, c.barsGrow = r, nil, true, grow == "up" and "up" or "down"
	c.barsLeft, c.barsFoot, c.barsTop = r[1] + pad, r[2] + pad, r[4] - pad
	c.barsWidth = r[3] - r[1] - 2 * pad
	c.rects.bars = { c.barsLeft, c.barsFoot, r[3] - pad, c.barsTop }
end

-- The Shift strip's bay (ShyTip's pings and markers): the plate grown at one end, as tall as the plate, with
-- the plate's own padding round a grid of buttons. Its end is the one the tracked bars' flap is not at. The
-- grid goes by the plate's height: three rows of four (the pings over the markers), two rows of six (the
-- pings two by two, then the markers) or one row of twelve, whichever gives the biggest button, and the
-- buttons with their gaps fill the height to the pixel, or stand centred in it.
--   side, left, bottom, width, height   the bay
--   cell, gap, rows, columns            the grid
--   at[1..12]                           a button's top left corner from the bay's: the four pings, then the markers
function L.Bay(c)
	local m, box = c.m, c.rects.box
	local P = m.pad
	-- The plate at rest: a cast opening its row under it changes nothing of the bay.
	local foot = c.restFoot or box[2]
	-- A plate lower than a button (the display taken out): the bay is as tall as one, from the plate's foot.
	local tall = max(box[4] - foot, m.cellLeast + 2 * P)
	local inner = tall - 2 * P
	-- The most rows whose buttons are still a good size: the bay stays narrow.
	local rows, cell = 1, min(m.cell, inner)
	local S = L.STRIP
	local most = S.rows[1]
	for _, count in ipairs(S.rows) do
		local fit = min(m.cell, floor((inner - (count - 1) * m.tight) / count))
		if fit >= (count == most and m.cellGood or m.cellLeast) then
			rows, cell = count, fit
			break
		end
	end
	local gap = m.tight
	local spare = inner - rows * cell - (rows - 1) * gap
	if rows == 1 then
		if spare % 2 == 1 then cell, spare = cell - 1, spare + 1 end
	elseif spare % (rows - 1) ~= 0 then
		cell, spare = cell - 1, spare + rows
	end
	-- A pixel or two over goes into the gaps, so the grid fills the height; more than that and it is centred.
	local down = 0
	if rows > 1 and spare / (rows - 1) <= m.tight then
		gap = gap + spare / (rows - 1)
	else
		down = Half(spare)
	end
	local columns = S.columns[rows]
	local pings = S.pingColumns[rows]                         -- columns the pings take
	local apart = rows == most and 0 or max(0, P - gap)       -- between the pings and the markers
	-- (Markers to a row: the whole width under the pings' row in the most rows; beside the pings in two.)
	local across = rows == most and columns or columns - pings
	local width = 2 * P + columns * cell + (columns - 1) * gap + apart
	local at = {}
	local function Put(index, column, row)
		at[index] = { P + (column - 1) * (cell + gap) + (column > pings and apart or 0), P + down + (row - 1) * (cell + gap) }
	end
	for i = 1, S.pings do
		if rows == 2 then Put(i, (i - 1) % pings + 1, floor((i - 1) / pings) + 1) else Put(i, i, 1) end
	end
	for i = 1, S.markers do
		if rows == most then
			Put(S.pings + i, (i - 1) % across + 1, 2 + floor((i - 1) / across))
		elseif rows == 2 then
			Put(S.pings + i, pings + (i - 1) % across + 1, floor((i - 1) / across) + 1)
		else
			Put(S.pings + i, S.pings + i, 1)
		end
	end
	local side = (c.present.bars and c.barsSide == "right") and "left" or "right"
	c.strip = { side = side, left = side == "left" and box[1] - width or box[3], bottom = foot, width = width,
		height = tall, cell = cell, gap = gap, rows = rows, columns = columns, at = at }
end

-- A plan from pixels into the screen's units: every place and size divided by the pixels a unit. The grid's
-- measures go with it (c.m in units, c.px as planned), and each piece's scale (c.scales).
local PLACED = { "x", "top", "gemsLeft", "blades", "utilityLeft", "stancesLeft", "totemsRight", "castLeft", "buffsRight",
	"displayLeft", "barsLeft", "gems", "bars", "row", "utilityRow", "cast", "castFoot", "restFoot", "low", "hangs", "over", "above",
	"buffs", "foot", "barsFoot", "barsPad", "castWidth", "castHeight", "castSide", "castGap", "buffsSpan", "stanceWidth" }
local MEASURES = { "pad", "tight", "clear", "slot", "frame", "rib", "seam", "displayW", "health", "power", "gem", "gemGap",
	"tile", "tileGap", "buff", "buffGap", "bladesW", "bladesH", "barW", "barH", "barGap", "cell", "castH" }
function L.Units(c)
	local px = c.m
	local ppu = px.ppu
	for _, key in ipairs(PLACED) do
		if c[key] then c[key] = c[key] / ppu end
	end
	local done = {}
	for _, r in pairs(c.rects) do
		if not done[r] then
			done[r] = true
			for i = 1, Console.SIDES do r[i] = r[i] / ppu end
		end
	end
	if c.hand then
		for _, list in pairs(c.hand) do
			for _, r in ipairs(list) do
				for i = 1, Console.SIDES do r[i] = r[i] / ppu end
			end
		end
	end
	local strip = c.strip
	if strip then
		for _, key in ipairs({ "left", "bottom", "width", "height", "cell", "gap" }) do strip[key] = strip[key] / ppu end
		for _, at in ipairs(strip.at) do at[1], at[2] = at[1] / ppu, at[2] / ppu end
	end
	local m = {}
	for _, key in ipairs(MEASURES) do m[key] = px[key] / ppu end
	c.px, c.m, c.scales, c.scale, c.ppu = px, m, px.scales, px.k, ppu
	return c
end

local Vessel = { same = 1e-6, stood = {}, memo = {}, MOST = 12, gen = 0, at = 0 }

function Vessel.Make(now, at)
	local c = L.Seated(now, at)
	c.barsSide = L.BarsSide(now)
	L.Flap(c, now)
	L.Bay(c)
	return L.Units(c)
end

-- A kept vessel to hand out (Vessel.Made): a view of it with its own rects, the rects themselves shared. Bare.Lip
-- and L.Home write only into the view and its rects, and a rect is never changed once made, so the vessel kept stays
-- as it was made. `meta` is the kept one's { __index = c }.
function Vessel.Copy(c, meta)
	local rects = {}
	for k, r in pairs(c.rects) do rects[k] = r end
	return setmetatable({ rects = rects }, meta)
end

function Vessel.Forget()
	wipe(Vessel.memo)
	Vessel.at = 0
end

-- The vessel with its lowest edge on `base`: seated at its own height, then again as much higher or lower as it
-- stood off. The top that last stood it there is tried first (at rest, and as a fight shows it): where nothing
-- changed the vessel is seated once. A seat moves everything by as much, so either way gives the same plan.
function Vessel.Stood(now, base)
	local Made, stood = Vessel.Made, Vessel.stood
	local key = rawget(now, "fight") and "fight" or "rest"
	local guess = stood[key]
	if not guess then
		local c = Made(now)
		if abs(c.low - base) <= Console.HAIR then return c end
		stood[key] = c.top + base - c.low
		return Made(now, stood[key])
	end
	local c = Made(now, guess)
	local drop = c.top - c.low
	-- (Within a hair of the base at its own height, it stays there.)
	local own = Round(floor(now.height * T.db.cockpit / 100 + 0.5) * c.ppu) / c.ppu
	if abs(own - drop - base) <= Console.HAIR then return Made(now) end
	local want = base + drop
	if abs(want - guess) < Vessel.same then return c end
	stood[key] = want
	return Made(now, want)
end

-- A bare plan's seats on the bars' block, in screen units on whole pixels: the stance bar a seam over the block's top
-- lip at its left end, over button 1, where the game keeps it; a shaman's totems at its right end. With ShyFrames'
-- plates on the housing the lip is over them and what rises over them. Alone on the game's layout, the game's own
-- bars are the block. c.above is the lip: the extra ability's slot comes up a seam over it, centred (L.Over).
-- The plate's own plan (c.rects.box) stays where a fight would draw it: the hand row and the tracked buffs still
-- stand there, and what is planned round the plate keeps clear of it.
function Bare.Lip(c, now)
	local left, right, lip
	if now.alone then
		local span = now.gameSpan
		if span then
			left, right = span[1], span[2]
		else
			local half = Console.Build(now).width / 2
			left, right = -half, half
		end
		lip = now.gameBars or 0
	else
		local g = Console.Build(now)
		left, right = -g.width / 2 + (g.x or 0), g.width / 2 + (g.x or 0)
		lip = g.housing.top
		if not g.role and (now.plates or 0) > 0 then lip = lip + now.rise - CLEAR end
	end
	local ppu = c.ppu or 1
	local function Snap(v) return Round(v * ppu) / ppu end
	local m, forms = c.m, now.forms or 0
	local row = Snap(lip + Console.SEAM)
	c.lip, c.lipX, c.above = lip, Snap((left + right) / 2), lip
	c.stancesLeft, c.stancesRow, c.totemsRight = Snap(left), row, Snap(right)
	c.rects.stances = forms > 0 and { c.stancesLeft, row, c.stancesLeft + forms * (m.tile + m.tileGap) - m.tileGap, row + m.tile }
		or nil
end

-- The plan now, kept (L.Plan, L.Cockpit, L.Fighting): asked for again with nothing it reads changed, the same plan
-- comes back, its cockpit and its fight's with it, and nothing is planned twice. What the plan reads is measured
-- each time (Now) and held against a copy of what the kept one was made from. The cockpit's plans read a few
-- things more (Kept.Outside), looked at each time one is asked for: a cockpit dragged changes your settings, not
-- the screen.
local Kept = { out = {}, look = {}, n = 0, held = {}, DEEP = 6, spare = {}, top = {}, NONE = {} }
-- Kept.Outside's places a vessel itself reads (Vessel.Made): the healing grid (the party row's height), the pieces
-- taken apart and the look's border (the tracked bars' padding).
Kept.VESSEL = { 7, 8, 14, 15, 16, 17, 18 }

-- Whether a vessel made from these inputs is kept: the plan kept's, or its fight's view (KeptFight).
function Vessel.Keeps(now)
	return now ~= nil and (now == Kept.now or (now == Kept.shown and Kept.shownOf == Kept.now))
end

-- Whether a kept vessel's entry was made from inputs that hold the same as `now` in every field the making read.
function Vessel.Same(e, now)
	if e.now == now then return true end
	local was, Alike = e.now, Kept.Alike
	for k in pairs(e.reads) do
		if not Alike(now[k], was[k], 1) then return false end
	end
	return true
end

-- Vessels made from the plan kept are kept with the fields of its inputs the making read, the height asked for and
-- Vessel.gen (moved on by Kept.Current when your settings or anything else a vessel reads changes). A new plan
-- that holds the same in those (the map moved, a group joined, another zone) makes no vessel again.
function Vessel.Made(now, at)
	if not Vessel.Keeps(now) then return Vessel.Make(now, at) end
	local memo, gen = Vessel.memo, Vessel.gen
	for i = 1, #memo do
		local e = memo[i]
		if e.at == at and e.gen == gen and Vessel.Same(e, now) then return Vessel.Copy(e.c, e.meta) end
	end
	-- (Made through a view that notes each field read; a vessel keeps none of it.)
	local reads = {}
	local c = Vessel.Make(setmetatable({}, { __index = function(_, k)
		reads[k] = true
		return now[k]
	end }), at)
	Vessel.at = Vessel.at % Vessel.MOST + 1
	local e = memo[Vessel.at] or {}
	memo[Vessel.at] = e
	e.now, e.at, e.gen, e.c, e.reads, e.meta = now, at, gen, c, reads, { __index = c }
	return Vessel.Copy(c, e.meta)
end

-- Whether two values hold the same: plain tables by what they hold, anything else (a frame) by itself.
function Kept.Alike(a, b, depth)
	if issecretvalue(a) or issecretvalue(b) then return false end
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" or depth > Kept.DEEP or getmetatable(a) or getmetatable(b) then return false end
	for k, v in pairs(a) do
		if not Kept.Alike(v, rawget(b, k), depth + 1) then return false end
	end
	for k in pairs(b) do
		if rawget(a, k) == nil then return false end
	end
	return true
end

-- The first of the plan's readings that differs from the last, for the arranges' log. ("first": none before it.)
function Kept.Differs(look, seen)
	if not seen then return "first" end
	for k, v in pairs(look) do
		if not Kept.Alike(v, rawget(seen, k), 2) then return tostring(k) end
	end
	for k in pairs(seen) do
		if rawget(look, k) == nil then return tostring(k) end
	end
	return "kept plan changed"
end
function L.Why() return Kept.why end

function Kept.Copy(a, depth)
	if type(a) ~= "table" or getmetatable(a) or depth > Kept.DEEP then return a end
	local out = {}
	for k, v in pairs(a) do out[k] = Kept.Copy(v, depth + 1) end
	return out
end

-- Kept.Copy into `into`, a copy made before: its own tables are written again, and only what it lacks is made.
function Kept.Into(into, a, depth)
	if type(a) ~= "table" or getmetatable(a) or depth > Kept.DEEP then return a end
	if type(into) ~= "table" or getmetatable(into) or into == a then into = {} end
	for k, v in pairs(a) do into[k] = Kept.Into(rawget(into, k), v, depth + 1) end
	for k in pairs(into) do
		if rawget(a, k) == nil then into[k] = nil end
	end
	return into
end

-- What the cockpit's plans read besides the plan's inputs, as plain values into `into`: the threat meter's piece,
-- the healing grid, the pings and the armor stand's sizes, the column at the top's middle, the game's swing timers,
-- the plate's border and whether the cockpit is taken apart. -> how many.
function Kept.Outside(into)
	local P, n = ns.Parts, 0
	local piece = P.ThreatPiece()
	into[1], into[2], into[3] = piece and piece.width or false, piece and piece.height or false, piece and piece.scale or false
	into[4], into[5], into[6] = piece and piece.head or false, piece and piece.row or false, piece and piece.rows or false
	local frames = Shy.addons.Frames
	local grid = frames and frames.GridIn
	into[7], into[8] = grid and frames:GridIn("healer") and true or false, grid and frames:GridIn(nil) and true or false
	local strip, stand = P.StripSize(), P.StandSize()
	into[9], into[10] = strip and strip[1] or false, strip and strip[2] or false
	into[11], into[12] = stand and stand[1] or false, stand and stand[2] or false
	into[13] = C_CVar.GetCVarBool("showSwingTimer") and true or false
	into[14] = ns.Pieces ~= nil and ns.Pieces.Apart() and true or false
	local flap = ns.Cockpit and ns.Cockpit.flap
	into[15], into[16], into[17], into[18] = Shy.UI.LookBorder(flap and flap.shyLook)
	n = 18
	-- (A list of ours to plan into, where Shy.Top takes one.)
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, Kept.top)
	for _, each in ipairs(top or Kept.NONE) do
		into[n + 1], into[n + 2], into[n + 3] = each.y, each.width, each.height
		n = n + 3
	end
	return n
end

-- The cockpit's plans kept are let go of once anything more they read has changed: your settings, where you put the
-- tracked bars, the pieces taken out, or Outside's.
function Kept.Current()
	local look, held = Kept.look, Kept.held
	local n = Kept.Outside(look)
	held.db, held.barsAt, held.loose = T.db, ns.char.barsAt, ns.char.loose
	local heldSame = Kept.Alike(held, Kept.was, 1)
	local same = heldSame and n == Kept.n
	for i = 1, same and n or 0 do
		if look[i] ~= Kept.out[i] then
			same = false
			break
		end
	end
	if not same then Kept.was = Kept.Into(Kept.was, held, 1) end
	held.db, held.barsAt, held.loose = nil, nil, nil
	if same then return end
	-- (The vessels kept are made again only for what a vessel reads: your settings, the healing grid, the pieces
	-- taken apart, the look's border.)
	local moved = not heldSame
	for _, i in ipairs(Kept.VESSEL) do
		if look[i] ~= Kept.out[i] then moved = true end
	end
	if moved then Vessel.gen = Vessel.gen + 1 end
	Kept.look, Kept.out, Kept.n = Kept.out, look, n
	Kept.c, Kept.fight = nil, nil
	Kept.gen = (Kept.gen or 0) + 1
end

-- For what keeps answers of its own made from a plan (Parts.lua's plans by role): a number that moves on whenever
-- the plan kept, or anything more it reads, changes. nil for a plan not kept (made for a drawing, or by hand).
function L.KeptAt(now)
	if now == nil or now ~= Kept.now then return nil end
	Kept.Check(now)
	return Kept.gen
end

-- Kept.Current, once for a pass (Console.Pass), or for one ask of the plan in a frame (L.Plan counts them): what one
-- question asks of the plans kept (ShyFrames' party room: the plan, its fight, by role) is looked over once.
function Kept.Check(now)
	local pass = Console.pass
	if pass.now ~= nil and pass.now == now and pass.checked then return end
	local at = GetTime()
	if Kept.checked == Kept.asked and Kept.checkedAt == at then return end
	Kept.Current()
	Kept.checked, Kept.checkedAt = Kept.asked, at
	if pass.now ~= nil and pass.now == now then pass.checked = true end
end

-- The last few plans before the one in use, kept with what they were made from and their cockpits: readings that
-- come back (a cast up and over, Edit Mode open and shut, a look worn again) find their plan as it was, and nothing
-- is planned again. Its cockpits come back with it while nothing more they read has changed (Kept.gen).
Kept.shelf = { MOST = 3 }

-- The plan in use goes on the shelf, the oldest there off it. -> the oldest's readings, to be written over.
function Kept.Shelve()
	local shelf = Kept.shelf
	if not Kept.now then return nil end
	local e = shelf[shelf.MOST]
	local spare = e and e.seen
	for i = shelf.MOST, 2, -1 do shelf[i] = shelf[i - 1] end
	e = e or {}
	e.seen, e.now, e.g, e.c, e.fight, e.gen = Kept.seen, Kept.now, Kept.g, Kept.c, Kept.fight, Kept.gen
	shelf[1] = e
	return spare
end

-- A plan on the shelf made from these readings, as it was made: it is the plan in use again, and the one that was
-- takes its place on the shelf. -> whether one was.
function Kept.Back(look)
	local shelf, Alike = Kept.shelf, Kept.Alike
	for i = 1, shelf.MOST do
		local e = shelf[i]
		if not e then return false end
		if Alike(look, e.seen, 1) and Alike(e.now, e.seen, 1) then
			local seen, now, g, c, fight, gen = e.seen, e.now, e.g, e.c, e.fight, e.gen
			e.seen, e.now, e.g, e.c, e.fight, e.gen = Kept.seen, Kept.now, Kept.g, Kept.c, Kept.fight, Kept.gen
			Kept.seen, Kept.now, Kept.g = seen, now, g
			if gen == Kept.gen then Kept.c, Kept.fight = c, fight else Kept.c, Kept.fight = nil, nil end
			Console.kept.now, Console.kept.g = now, g
			return true
		end
	end
	return false
end

-- Read-only cache of the preset Edit Mode layouts (never mutated).
-- GetCopyOfPresetLayouts deep-copies every preset (~77 KB per call), while presets stay static after load.
Kept.presets = {}
function Kept.ShippedPresets()
	local mgr = EditModePresetLayoutManager
	local fn = mgr and mgr.GetCopyOfPresetLayouts
	if not fn then return nil end
	local cache = Kept.presets
	if cache.mgr ~= mgr or cache.fn ~= fn or not cache.list then
		cache.list = fn(mgr)
		cache.mgr, cache.fn = mgr, fn
	end
	return cache.list
end

function Kept.Forget()
	Kept.now, Kept.seen, Kept.g, Kept.c, Kept.fight, Kept.was, Kept.n = nil, nil, nil, nil, nil, nil, 0
	Kept.shown, Kept.shownOf = nil, nil
	Kept.presets.list = nil
	Vessel.Forget()
	Console.kept.now, Console.kept.g = nil, nil
	for i = 1, Kept.shelf.MOST do Kept.shelf[i] = nil end
end
if Shy.Memory then
	Shy.Memory.Cache("ShyDock: the plan kept", Kept.Forget, function() return (Kept.now and 1 or 0) + #Kept.shelf + #Vessel.memo end)
end

local function Cockpit(now, top)
	now.present = now.present or L.Present(now)
	-- In a layout by role the vessel stands just over the bars under your character's feet: its foot (with the
	-- cast bar's row open) a gap over the housing and its racks, whatever its height setting; a place the
	-- player dragged it to is Move.lua's.
	local role = not now.alone and Console.ROLES[now.style]
	if role then
		local g = Console.Build(now)
		local c
		if top then
			c = Vessel.Made(now, top)
		else
			local foot = max(g.housing.top, g.rack and g.rack.top or 0) + CLEAR
			-- (A layout that lifts it off the bars, to your character's feet: role.cockpit, as the board has it.)
			if g.role and g.role.cockpit then foot = max(foot, now.height / 2 + g.role.cockpit * g.k) end
			-- (The map in the middle of the floor: it stands on the map's roof.)
			if g.x and g.low then foot = max(foot, g.low[4] + CLEAR) end
			-- (Your cooldowns between the two decks, role.middle: on the floor in the gap, where the plate fits it; a
			-- plate wider than the gap stands over the decks.)
			if g.role and g.role.middle and g.x then
				c = Vessel.Stood(now, g.housing.bottom + CLEAR)
				local box = c.rects.box
				if max(abs(box[1]), abs(box[3])) > -g.housing.right - CLEAR then c = Vessel.Stood(now, foot) end
			else
				c = Vessel.Stood(now, foot)
			end
		end
		if c.bare then Bare.Lip(c, now) end
		-- The tracked bars have a home of their own on your side (Parts.lua, P.BarsHome), no rib joining it to the
		-- plate, wherever the plate is dragged: planned against the frames as a fight shows them (the healer's group
		-- over the plate at its own height), as the frames themselves are (Arrange.lua), so the two always agree.
		if c.rects.barsWing then
			local fight = (rawget(now, "fight") and not top) and c or L.Fighting(now)
			local plan = ns.Parts.Role(g, now, fight, ns.Parts.ThreatPiece())
			if plan and plan.bars then L.Home(c, L.Moved(plan.bars, now, plan.barsGrow), plan.barsGrow) end
		end
		return c
	end
	-- At its default height the vessel perches a seam over what rises over the plates, lifted or lowered to it,
	-- however tall the housing under it, with room for the cast bar's row under it; a height the player chose is
	-- kept. Alone (no console under it), a seam over the game's own bars. (Your party stands elsewhere, or on it:
	-- Parts.lua's ClassicParty.)
	local base
	if not top and T.db.cockpit == T.defaults.cockpit then
		if now.alone then
			base = now.gameBars + CLEAR
		elseif (now.plates or 0) > 0 then
			base = Console.Build(now).housing.top + now.rise + CLEAR
		end
	end
	local c = base and Vessel.Stood(now, base) or Vessel.Made(now, top)
	-- (At its own height with no plates under it, never down in the bars: a tall stack on a short screen lifts it a
	-- gap over the housing.)
	if not base and not top and not now.alone and T.db.cockpit == T.defaults.cockpit then
		local roof = Console.Build(now).housing.top
		if c.low < roof - Console.HAIR then c = Vessel.Stood(now, roof + CLEAR) end
	end
	if c.bare then Bare.Lip(c, now) end
	-- The tracked bars have a home of their own here too, over the small frames on their side (L.Beside); joined (a
	-- setting), its flap.
	-- (Planned against the plate as a fight shows it: the plate growing in a fight moves nothing.)
	if c.rects.barsWing and not T.db.joined then
		local fight = (rawget(now, "fight") and not top) and c or L.Fighting(now)
		L.Home(c, L.Moved(L.Beside(fight, now), now, "up"), "up")
	end
	return c
end

-- The plan as a fight shows it: the rows that wait for one (and were seen in one) showing. The Shift strip is
-- stood for both beforehand, since a fight can start while it is up.
local function KeptFight(now)
	if now ~= Kept.now then return Cockpit(L.Shown(now)) end
	Kept.Check(now)
	if not Kept.fight then
		-- (One view a plan kept: the vessels made from it are kept by it, Vessel.Keeps.)
		if Kept.shownOf ~= now then Kept.shown, Kept.shownOf = L.Shown(now), now end
		Kept.fight = Cockpit(Kept.shown)
	end
	return Kept.fight
end
function L.Fighting(now)
	local pass = Console.pass
	if pass.now == nil or now ~= pass.now then return KeptFight(now) end
	if not pass.fight then pass.fight = KeptFight(now) end
	return pass.fight
end

-- The plan's inputs with the rows that wait for a fight showing (those ever seen): a fight, or with `all`
-- a drawing of the vessel with everything it has, a cast up too.
function L.Shown(now, all)
	local shown = {}
	for key, value in pairs(now.shown or {}) do shown[key] = value end
	for key in pairs(HIDES) do
		if (now.wide or {})[key] then shown[key] = true end
	end
	-- fight: a plan made from these is the one a layout by role homes the tracked bars by (Cockpit).
	local view = setmetatable({ shown = shown, casting = all and true or nil, fight = true }, { __index = now })
	Kept.views[view] = now
	return view
end
-- The inputs a view of L.Shown's was made over; nil for any other. The console reads none of what a view changes
-- (Console.Build), so a view's console is its inputs'.
Kept.views = setmetatable({}, { __mode = "k" })
function L.ShownOf(view) return Kept.views[view] end

-- A piece's seat: anchor point, x, y. Both the layout (PLACES) and live moves
-- (Move.lua) use these, so they agree. nil for a piece the plan has no seat for.
local function Seat(key, c)
	if key == "display" then return "BOTTOMLEFT", c.displayLeft, c.bars end
	if key == "essential" then return "BOTTOMLEFT", c.gemsLeft, c.gems end
	-- (Bare: on the bars' block, Bare.Lip's row.)
	if key == "stances" then return "BOTTOMLEFT", c.stancesLeft or c.displayLeft, c.stancesRow or c.row end
	if key == "utility" then return "BOTTOMLEFT", c.utilityLeft, c.utilityRow or c.row end
	if key == "totems" then return "BOTTOMRIGHT", c.totemsRight or (c.displayLeft + DISPLAY_W), c.stancesRow or c.row end
	if key == "cast" then return "BOTTOMLEFT", c.castLeft, c.cast end
	if key == "buffs" then
		if c.buffsIn == "over" or c.buffsIn == "middle" then return "BOTTOM", c.x, c.buffs end
		return "BOTTOMRIGHT", c.buffsRight, c.buffs   -- they grow leftward
	end
	if key == "bars" then
		if not c.barsLeft then return nil end
		-- The viewer keeps a place for every tracked bar (hidden ones still sit in the layout). Seat the
		-- frame so the bars that show stand at the health bar's foot, not the empty slot under them.
		-- In a home of their own that hangs them from its top edge (L.Home, "down") the topmost bar that shows is put
		-- under that edge, still by the frame's bottom corner (nothing of the cockpit is anchored by its top); one that
		-- stands them on its foot ("up") is seated as beside the plate, by the lowest bar that shows.
		local down = c.barsApart and c.barsGrow == "down"
		local x, y = c.barsLeft, down and (c.barsTop - c.m.barH) or c.barsFoot
		local sl, sb, st, vl, vb
		for _, def in ipairs(ROWS) do
			if def.key == "bars" then
				local _
				sl, sb, _, st = L.RowRect(def)
				break
			end
		end
		local viewer = _G.BuffBarCooldownViewer
		if viewer then vl, vb = Console.Rect(viewer) end
		if sl and vl then
			x = x - (sl - vl)
			y = down and (c.barsTop - (st - vb)) or (y - (sb - vb))
		end
		return "BOTTOMLEFT", x, y
	end
	local r = c.rects[key]   -- swing, blades
	if r then return "BOTTOMLEFT", r[1], r[2] end
	return nil
end
local function SeatAt(key, now)
	local point, x, y = Seat(key, Cockpit(now))
	if not point then return nil end
	return point, "BOTTOM", x, y
end
function L.Seat(key, c) return Seat(key, c) end

-- (Asked for the pass's own inputs, the pass's one plan: Console.Pass.)
-- (And for the plan kept, its cockpit kept: Kept.)
local function KeptCockpit(now)
	if now ~= Kept.now then return Cockpit(now) end
	Kept.Check(now)
	if not Kept.c then Kept.c = Cockpit(now) end
	return Kept.c
end
function L.Cockpit(now)
	local pass = Console.pass
	if pass.now == nil or now ~= pass.now then return KeptCockpit(now) end
	if not pass.c then pass.c = KeptCockpit(now) end
	return pass.c
end
L.CORNER = CORNER
L.BOX = { w = BOX_W, h = EDGE_H }
L.GEM = { size = GEM_SIZE, gap = GEM_GAP }
L.TILE = { size = TILE_SIZE, gap = TILE_GAP }
L.BUFF = { gap = BUFF_GAP, pad = SLOT_PAD }
L.BARS = { health = HEALTH, power = POWER, gap = BARS_GAP }
-- Tracked-bar size as Edit Mode writes it (never assigned onto BuffBarCooldownViewer: that taints
-- the viewer's aura map). Icon size shortens the 30 template to the health bar; width scale puts the 220 back;
-- padding is what the viewer takes 4 off of so the bars stand BAR_GAP apart.
L.TRACKED = { icon = BAR_H / BAR_TEMPLATE, width = BAR_TEMPLATE / BAR_H, pad = BAR_GAP + 4 }

-- Where an extra ability comes up, and an encounter's bar: over the cockpit, centred on it, each in a
-- place of its own. The slot's foot is a little over what the cockpit mounts on its top line, or over the
-- game's three swing timers while those show (the swing row isn't ours). c: the cockpit's plan. written:
-- at the game's own size, as the Edit Mode layout has it; else at the slot's size, as it is seated in play.
-- ceiling: how low the column down from the top's middle can reach (L.TopFloor), or nil. Seated in play, the slot that
-- would reach into it stands beside the cockpit's plate instead, a gap off its end on its foot, on the tracked bars'
-- side (the pings and markers take the other: Arrange.lua's StripAt). So does it where the layout stands your party in
-- a row on the plate (c.partyRow, the healer's): it never comes up on the five you heal.
--   -> { x, scale (the game's frame's), foot, button = { l, b, r, t }, extra (the game's frame's foot),
--        encounter (the bar's foot) }, in screen units; written over `into` where one is given (the caller's, kept)
function L.Over(c, written, ceiling, into)
	local k = written and 1 or K.EXTRA_SCALE * (c.scale or 1)
	-- Close over the cockpit's top line, unless the game's own swing timers stand there (the cockpit's
	-- swing row off and the game keeping time): then over them. Edit Mode's layout keeps room for them.
	local theirs = not T.db.swing and C_CVar.GetCVarBool("showSwingTimer")
	-- (A bare plan has no plate there: the slot comes up a seam over the bars' block, centred on it. Bare.Lip.)
	local over = c.bare and Console.SEAM or K.EXTRA_OVER
	local foot = c.above + ((written or theirs) and (K.SWING + 2 * K.SWING_STEP + K.EXTRA) or over)
	if written and T.db.swing then foot = c.above + over end
	local half = K.EXTRA_BUTTON * k / 2
	local x = c.lipX or c.x
	local box = not c.bare and c.rects and c.rects.box or nil
	-- (Your party's row on the plate with your frames beside the bars: over the row, a unit gap over the plate.)
	if not written and c.partyRise and not c.bare then
		foot = max(foot, max(c.above, box and box[4] or c.above) + ns.Parts.UNIT_GAP + c.partyRise + K.EXTRA_GAP)
	end
	if not written and box and (c.partyRow or ceiling and foot + 2 * half + Console.SEAM > ceiling) then
		local left = c.barsSide ~= "right"
		x = left and box[1] - K.EXTRA_GAP - half or box[3] + K.EXTRA_GAP + half
		foot = ns.Parts.PlateFoot(c)
	end
	local out = into or {}
	local button = out.button or {}
	button[1], button[2], button[3], button[4] = x - half, foot, x + half, foot + 2 * half
	out.x, out.scale, out.foot, out.button = x, k, foot, button
	out.extra, out.encounter = foot - K.EXTRA_DROP * k, foot + 2 * half + K.EXTRA_GAP
	return out
end

-- How low the column down from the top's middle can reach, every piece of it in its place (Shy.Top's plan as drawn),
-- from the screen's foot: what stands under it keeps clear of that. nil without the column.
function L.TopFloor(now)
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, Into.top)
	if not top or #top == 0 then return nil end
	local reach = 0
	for _, piece in ipairs(top) do reach = max(reach, piece.y + piece.height) end
	return now.height - reach
end

-- A system centred above the cockpit, `more` above c.above.
local function Above(system, index, more)
	return {
		system = system, index = index,
		place = function(_, now)
			local c = Cockpit(now)
			return "BOTTOM", "BOTTOM", c.lipX or c.x, c.above + more
		end,
	}
end

local Viewer = Enum.EditModeCooldownViewerSetting
local Display = Enum.EditModePersonalResourceDisplaySetting

-- A cockpit row at its seat with its settings: the display, a cooldown viewer,
-- or (with `bar`) the stance or possess bar.
local function Seated(key, bar)
	local def
	for _, row in ipairs(ROWS) do
		if row.key == key then def = row end
	end
	local entry = { ours = true, plate = true, place = function(_, now) return SeatAt(key, now) end }
	if bar then
		entry.system, entry.index = System.ActionBar, bar
		entry.settings = function() return BarSettings(TILE, TILE_GAP) end
	elseif def.core then
		entry.system = System.PersonalResourceDisplay or -1
		entry.settings = function()
			if not Display then return {} end
			return {
				[Display.BarWidth] = Stored(entry.system, Display.BarWidth, DISPLAY),
				[Display.HealthBarHeight] = Stored(entry.system, Display.HealthBarHeight, HEALTH),
				[Display.PowerBarHeight] = Stored(entry.system, Display.PowerBarHeight, POWER),
				[Display.Padding] = Stored(entry.system, Display.Padding, K.BARS_PAD),
				[Display.ShowBarText] = 1,
				-- The box has room for a druid's mana in a form, not for the class bar (see EXTRAS in Cockpit.lua).
				[Display.HideClassInfo] = 1,
				[Display.HideAltPower] = 0,
			}
		end
	else
		entry.system = System.CooldownViewer or -1
		entry.index = Enum.EditModeCooldownViewerSystemIndices and Enum.EditModeCooldownViewerSystemIndices[def.viewer]
		entry.settings = function(_, now)
			if not Viewer then return {} end
			local out = {
				[Viewer.Orientation] = def.bars and Enum.CooldownViewerOrientation.Vertical or Enum.CooldownViewerOrientation.Horizontal,
				[Viewer.IconSize] = Stored(entry.system, Viewer.IconSize, def.fit and now.buffIcon or def.size or L.VIEWER.size),
				-- A viewer subtracts 4 from its padding (GetAdditionalPaddingOffset), so add it back.
				[Viewer.IconPadding] = Stored(entry.system, Viewer.IconPadding, (def.gap or 2) + L.VIEWER.padOff),
			}
			if Viewer.IconDirection and Enum.CooldownViewerIconDirection and Enum.CooldownViewerIconDirection.Right then
				-- A column of bars stacks up with Right and down with Left (CooldownViewerMixin:RefreshLayout): away from
				-- the edge their home keeps in a layout by role (L.Home), up from the health bar's foot beside the plate.
				local home = def.bars and now and not now.alone and Console.ROLES[now.style] and Cockpit(now)
				local left = def.leftward or (home and home.barsApart and home.barsGrow == "down")
				out[Viewer.IconDirection] = left and Enum.CooldownViewerIconDirection.Left or Enum.CooldownViewerIconDirection.Right
			end
			if def.limit then out[Viewer.IconLimit] = Stored(entry.system, Viewer.IconLimit, def.limit) end
			if def.bars then
				-- Icon size shortens the 30 template to the health bar. The width scale puts the 220 back.
				out[Viewer.BarWidthScale] = Stored(entry.system, Viewer.BarWidthScale, BAR_TEMPLATE / BAR_H * 100)
				out[Viewer.BarContent] = Enum.CooldownViewerBarContent.IconAndName
			end
			return out
		end
	end
	return entry
end

-- The XP bar and the second status bar: under the floor, a seam short of each
-- end of the console (as close as the size slider's steps allow).
local TRIM = 2 * Console.SEAM

local function Under(index, height)
	return {
		system = System.StatusTrackingBar, index = index, ours = true,
		-- (By role, under the bars and the pet bar: g.xp.)
		place = function(g, now) return "BOTTOM", "BOTTOM", (g.span.left + g.span.right) / 2, (g.xp or 0) + height(now) end,
		settings = function(g)
			local percent = (g.span.right - g.span.left - TRIM) / MainStatusTrackingBarContainer:GetExpectedWidth() * 100
			return { [Enum.EditModeStatusTrackingBarSetting.Size] =
				Stored(System.StatusTrackingBar, Enum.EditModeStatusTrackingBarSetting.Size, percent, true) }   -- (never wider than the bars)
		end,
	}
end

-- In gamepad mode the game's action bars are away, and the gamepad's bars always show: the XP bar and the second
-- status bar hang a seam under them and the class buttons hanging from them (Game.PadFoot), centred, no wider than
-- the bars' frame (`below`: how far under the first the bar stands).
-- The cast bar is the plate's, in its seat over the gamepad's bars (Game.BarsTop).
L.PAD_BARS = "GamepadMainActionBarFrame"
local function PadUnder(index, below)
	return {
		system = System.StatusTrackingBar, index = index, ours = true, plate = true, pad = true,
		place = function(_, now) return "TOP", "BOTTOM", 0, -Game.PadFoot() - Console.SEAM - below(now), L.PAD_BARS end,
		settings = function()
			local bars = _G[L.PAD_BARS]
			local l, _, r = Console.Rect(bars)
			local wide = (l and r) and (r - l) or bars:GetWidth()
			local percent = (wide - TRIM) / MainStatusTrackingBarContainer:GetExpectedWidth() * 100
			return { [Enum.EditModeStatusTrackingBarSetting.Size] =
				Stored(System.StatusTrackingBar, Enum.EditModeStatusTrackingBarSetting.Size, percent, true) }
		end,
	}
end

-- Inset of the minimap column from the screen's right edge.
local function ColumnEdge()
	return CORNER
end

-- A side bar in its rack (side -1 left, 1 right). Which bar depends on which
-- are on (RackBars), so `index` is a function. Upright at a wing's outer end
-- in the console; beside the housing in its other ways.
local function Rack(side)
	return {
		system = System.ActionBar, ours = true, gameBar = true,
		index = function(now) return side > 0 and now.rackRight or now.rackLeft end,
		when = function(_, g) return side > 0 and g.rack.right or g.rack.left end,
		place = function(g)
			local slot = g.rack.slots[side]
			return side > 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", "BOTTOM", slot[1], slot[2]
		end,
		settings = function(g)
			return {
				[BarSetting.Orientation] = g.rack.flat and Enum.ActionBarOrientation.Horizontal or Enum.ActionBarOrientation.Vertical,
				[BarSetting.NumRows] = g.rack.lines,   -- on a vertical bar, "rows" are columns
				[BarSetting.NumIcons] = Stored(System.ActionBar, BarSetting.NumIcons, g.rack.icons),
				[BarSetting.IconSize] = Stored(System.ActionBar, BarSetting.IconSize, g.rack.percent),
				[BarSetting.IconPadding] = Stored(System.ActionBar, BarSetting.IconPadding, Console.SPACING),
			}
		end,
	}
end
local function NotLocked(info) return Value(info, Enum.EditModeCastBarSetting.LockToPlayerFrame) ~= 1 end

-- A layout by role's plan of your frames, the group and the threat meter (Parts.lua, P.Role), with the vessel
-- as a fight has it (the healer's group stands over it); nil in a classic layout.
local function RolePlan(g, now)
	if not g.role then return nil end
	return ns.Parts.Role(g, now, L.Fighting(now))
end

-- Where the raid frames (and the game's party frames) hang from: the group column's top left corner, or by role
-- the role's group's top left corner.
local function GroupAt(g, now)
	local plan = RolePlan(g, now)
	if plan then return "TOPLEFT", "TOPLEFT", plan.group[1] + now.screen / 2, plan.group[4] - now.height end
	return "TOPLEFT", "TOPLEFT", CORNER + Console.RAID_TAB + Console.SEAM, -CORNER - (now.topStack or 0)
end

-- Default anchor for a system in the first shipped preset layout (read-only).
local function Preset(system, index)
	local presets = Kept.ShippedPresets()
	local info = presets and presets[1] and Find(presets[1], system, index)
	return info and info.anchorInfo
end
L.ShippedAnchor = Preset

-- One of the game's unit frames: by role at its place in the plan, by its foot's middle (a frame placed by its
-- top is misplaced on this client); in a classic layout given back the game's own place, once, after a layout by
-- role had it (ns.char.roleFrames).
local function GameFrame(index, key)
	return {
		system = System.UnitFrame, index = index, ours = true,
		when = function(_, g) return g.role ~= nil or ns.char.roleFrames == true end,
		place = function(g, now)
			local plan = RolePlan(g, now)
			if plan then
				local r = plan[key]
				return "BOTTOM", "BOTTOM", (r[1] + r[3]) / 2, r[2]
			end
			local a = Preset(System.UnitFrame, index)
			if a then return a.point, a.relativePoint, a.offsetX, a.offsetY, a.relativeTo end
		end,
	}
end

local PLACES = {
	-- `ours`: always placed. The main bar's art and page arrows would poke out of the housing.
	Row(Bar.MainBar, "main", { [BarSetting.HideBarArt] = 1, [BarSetting.HideBarScrolling] = 1 }),
	Row(Bar.Bar2, "bar2", nil, true),
	Row(Bar.Bar3, "bar3", nil, true),
	{
		system = System.ChatFrame, ours = true,
		place = function(g) return "BOTTOMRIGHT", "BOTTOM", g.chat.right, g.chat.bottom end,
		settings = function(g)
			return {
				[Chat.WidthHundreds] = floor(g.chat.width / 100), [Chat.WidthTensAndOnes] = g.chat.width % 100,
				[Chat.HeightHundreds] = floor(g.chat.height / 100), [Chat.HeightTensAndOnes] = g.chat.height % 100,
			}
		end,
	},
	{
		system = System.DamageMeter, ours = true,
		when = function(_, g) return g.meter ~= nil end,
		place = function(g) return "BOTTOMLEFT", "BOTTOM", g.meter.left, g.meter.bottom end,
		-- Background as dense as the theme's ground so the wing matches the housing; bars solid, no row padding.
		settings = function(g, now)
			local out = {
				[Meter.FrameWidth] = Stored(System.DamageMeter, Meter.FrameWidth, g.meter.width),
				[Meter.FrameHeight] = Stored(System.DamageMeter, Meter.FrameHeight, g.meter.height),
				[Meter.Padding] = Stored(System.DamageMeter, Meter.Padding, 0),
				[Meter.Transparency] = Stored(System.DamageMeter, Meter.Transparency, 100),
				[Meter.BackgroundTransparency] = Stored(System.DamageMeter, Meter.BackgroundTransparency, Strength()),
			}
			if now.wear then out[Meter.TextSize] = Stored(System.DamageMeter, Meter.TextSize, now.wear.meter) end
			if now.shows then out[Meter.Visibility] = now.shows end
			return out
		end,
	},
	-- The gryphons, hidden through their own Edit Mode setting (the game's main bar's: with bars of ours it is put away).
	{ system = System.MainActionBarEndCap, index = Enum.EditModeMainActionBarEndCapSystemIndices.EndCapLeft, ours = true,
		gameBar = true, settings = function() return { [Enum.EditModeMainActionBarEndCapSetting.Hidden] = 1 } end },
	{ system = System.MainActionBarEndCap, index = Enum.EditModeMainActionBarEndCapSystemIndices.EndCapRight, ours = true,
		gameBar = true, settings = function() return { [Enum.EditModeMainActionBarEndCapSetting.Hidden] = 1 } end },

	-- Systems Blizzard anchors to the main bar, placed only while still in their default position.
	Under(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar1, function() return 0 end),
	Under(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar2, function(now) return now.second end),
	PadUnder(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar1, function() return 0 end),
	PadUnder(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar2, function(now) return now.second or 0 end),
	End(Bar.PetActionBar, 1),
	-- Request Stop on a flight, Leave Vehicle in one: the extra ability's slot over the cockpit (L.Over),
	-- centred in it. Over your character in every layout. The two never show together.
	{
		system = System.VehicleLeaveButton,
		place = function(_, now)
			local over = L.Over(Cockpit(now), true)
			return "BOTTOM", "BOTTOM", over.x, over.foot + (over.button[4] - over.button[2] - K.LEAVE) / 2
		end,
	},
	Rack(1),
	Rack(-1),
	-- Minimap column
	{
		system = System.Minimap, ours = true,
		place = function(g, now)
			-- Where the layout has it (Console.Build's g.low). Low, its header at its foot, where the map turns to stand
			-- over it (ShySkin); up high it hangs under its header. Arrange.lua sets it to the pixel once it stands (LowMap).
			local low, at = now.low, g.low
			if low and at then
				local top = at[2] > now.height / 2 and at[4] or at[2] + Console.PULL
				return "TOPRIGHT", "BOTTOMRIGHT", at[3] - now.screen / 2 + low.pastRight, top + low.pastTop
			end
			local map = now.map
			return "TOPRIGHT", "TOPRIGHT", -ColumnEdge(now) + map.pastRight, -CORNER - (now.topStack or 0) + map.pastTop
		end,
	},
	{
		system = System.ObjectiveTracker, ours = true,
		place = function(_, now)
			-- Written for the drawer tucked: under its pull.
			local column = Console.Column({ screen = now.screen, height = now.height, map = now.map, column = now.column,
				drawer = now.drawer, tucked = now.drawer, topStack = now.topStack })
			return "TOPRIGHT", "TOPRIGHT", -ColumnEdge(now) - now.tracker[3], column.foot - now.height - K.UNDER_MAP + now.tracker[2]
		end,
	},
	{
		-- System -1 matches nothing in a layout, so the entry is inert where the enum is missing.
		system = System.AuraFrame or -1, index = Enum.EditModeAuraFrameSystemIndices and Enum.EditModeAuraFrameSystemIndices.BuffFrame,
		place = function(_, now) return "TOPRIGHT", "TOPRIGHT", -ColumnEdge(now) - now.map.width - K.BUFFS_GAP, -K.BUFFS_TOP - (now.topStack or 0) end,
	},
	-- The rows under the minimap, in their tray: a pad in from its right edge, which is the map's
	-- (Console.Column). The micro menu's size scales its buttons
	-- inside the frame the layout places, so its offsets are in screen units; the bag bar's size scales
	-- the bar itself, and a layout's offsets are in the frame's own scale, so its are divided by it.
	{
		system = System.MicroMenu, ours = true,
		place = function(_, now)
			local column = Console.Column(now)
			return "TOPRIGHT", "TOPRIGHT", column.menu[3] - now.screen / 2, column.menu[4] - now.height
		end,
		settings = function(_, now)
			local out = { [Enum.EditModeMicroMenuSetting.Orientation] = Enum.MicroMenuOrientation.Horizontal }
			if Enum.EditModeMicroMenuSetting.Size then
				out[Enum.EditModeMicroMenuSetting.Size] = Stored(System.MicroMenu, Enum.EditModeMicroMenuSetting.Size, now.column.menu.percent)
			end
			return out
		end,
	},
	{
		system = System.Bags, ours = true,
		when = function(_, _, now) return now.column.bags ~= nil end,
		place = function(_, now)
			local column, s = Console.Column(now), now.column.bags.percent / 100
			return "TOPRIGHT", "TOPRIGHT", (column.bags[3] - now.screen / 2) / s, (column.bags[4] - now.height) / s
		end,
		settings = function(_, now)
			return {
				[Enum.EditModeBagsSetting.Orientation] = Enum.BagsOrientation.Horizontal,
				[Enum.EditModeBagsSetting.Direction] = Enum.BagsDirection.Left,
				[Enum.EditModeBagsSetting.Size] = Stored(System.Bags, Enum.EditModeBagsSetting.Size, now.column.bags.percent),
			}
		end,
	},
	-- The group column: the raid frames from the top left corner, past the raid manager's folded tab, five
	-- to a row with the groups stacked, a frame's size by the console's. Blizzard's party frames stand in
	-- the same corner while they are the party frames in use; their own settings are left alone. In a layout
	-- by role both stand where the role has the group (GroupAt), grouped as it says.
	{
		system = System.UnitFrame, index = Enum.EditModeUnitFrameSystemIndices.Raid, ours = true,
		place = function(g, now) return GroupAt(g, now) end,
		settings = function(g, now)
			local U = Enum.EditModeUnitFrameSetting
			local plan = RolePlan(g, now)
			return {
				[U.RaidGroupDisplayType] = Enum.RaidGroupDisplayType[plan and plan.raid or "SeparateGroupsHorizontal"],
				[U.FrameWidth] = Stored(System.UnitFrame, U.FrameWidth, now.raid.w),
				[U.FrameHeight] = Stored(System.UnitFrame, U.FrameHeight, now.raid.h),
				[U.DisplayBorder] = 0,
			}
		end,
	},
	{
		system = System.UnitFrame, index = Enum.EditModeUnitFrameSystemIndices.Party, ours = true,
		when = function(_, _, now) return now.partyOurs end,
		place = function(g, now) return GroupAt(g, now) end,
	},
	-- Your frame, your target's and your focus as the game draws them (while ShyFrames doesn't draw its own): by
	-- role where the role has them; in a classic layout back where the game's own layout has them.
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Player, "player"),
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Target, "target"),
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Focus, "focus"),
	-- Cockpit
	Seated("display"),
	Seated("essential"),
	Seated("stances", Bar.StanceBar),
	Seated("stances", Bar.PossessActionBar),   -- shown in place of the stance bar
	{ system = System.TotemActionBar, plate = true, place = function(_, now) return SeatAt("totems", now) end },
	Seated("utility"),
	-- Always placed unless locked to the player frame (see WasSeated).
	{ system = System.CastBar, ours = true, plate = true, when = NotLocked,
		place = function(_, now) return SeatAt("cast", now) end,
		-- Scale 100% so the offsets are in screen units; Cockpit.lua sets the bar's size.
		settings = function()
			local S = Enum.EditModeCastBarSetting
			if not (S and S.BarSize and Slider(System.CastBar, S.BarSize)) then return {} end
			return { [S.BarSize] = Stored(System.CastBar, S.BarSize, L.CAST_SIZE) }
		end },
	Seated("buffs"),
	Seated("bars"),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.MainHand, K.SWING),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.OffHand, K.SWING + K.SWING_STEP),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.Ranged, K.SWING + 2 * K.SWING_STEP),
	-- The extra ability's slot and an encounter's bar over it (L.Over), at the game's own size: in play the
	-- slot is seated a little smaller, live (Extras.lua).
	{ system = System.ExtraAbilities, plate = true, place = function(_, now)
		local over = L.Over(Cockpit(now), true)
		return "BOTTOM", "BOTTOM", over.x, over.extra
	end },
	{ system = System.EncounterBar, plate = true, place = function(_, now)
		local over = L.Over(Cockpit(now), true)
		return "BOTTOM", "BOTTOM", over.x, over.encounter
	end },
}

local function Key(system, index)
	return system .. ":" .. (index or 0)
end

-- Is this cockpit piece seated? Always, except the cast bar while Edit Mode has
-- it locked to the player frame. (A cast bar left where the player had moved it
-- tends to overlap the cockpit, so it is seated even when not in its default position.)
function L.WasSeated(key)
	if key ~= "cast" then return true end
	local bar = PlayerCastingBarFrame
	return not (bar and bar:IsAttachedToPlayerFrame())
end

-- Is this still where an earlier setup put it?
-- (A record from before bars were docked on each other has no frame of its own: the screen's.)
local function StillOurs(info, was)
	local anchor = info.anchorInfo
	return was and anchor and anchor.point == was[1] and (anchor.relativeTo or "UIParent") == (was[4] or "UIParent")
		and abs(anchor.offsetX - was[2]) < Console.HAIR and abs(anchor.offsetY - was[3]) < Console.HAIR
end

-- Is this system as the last setup left it: where it put it (or at the game's default, when it put it nowhere),
-- and every setting it wrote still the value it wrote? A system the player moved or changed in Edit Mode isn't.
local function Untouched(info, key)
	local at = ns.char.placed and ns.char.placed[key]
	if at then
		if not StillOurs(info, at) then return false end
	elseif not info.isInDefaultPosition then
		return false
	end
	for setting, value in pairs(ns.char.written and ns.char.written[key] or {}) do
		local now = Value(info, setting)
		if type(now) == "number" and type(value) == "number" and abs(now - value) > Console.HAIR then return false end
	end
	return true
end

-- Write the console into a layout. again: the layout is ours from an earlier
-- run, so what that run placed may be placed again. keep: only what is untouched
-- since that run is written (a layout update: L.Update). plate: only the plate's own
-- pieces (L.PlateUp). Returns where each system was placed and the settings written
-- for it, by Key (L.Custom reads both).
local function Write(layout, g, now, again, keep, plate)
	local was = again and ns.char.placed or {}
	local placed, written, taken = {}, {}, {}
	local pad = L.Pad() and _G[L.PAD_BARS] ~= nil
	for _, def in ipairs(PLACES) do
		-- (A gamepad entry only in the gamepad's layout; the keys' own Under entries are no plate's.)
		if not (plate and not def.plate) and not (def.pad and not pad) then
			local index = def.index
			if type(index) == "function" then
				index = index(now)
				if index == nil then index = false end   -- a rack with no bar
			end
			local info = index ~= false and Find(layout, def.system, index) or nil
			local key = Key(def.system, index)
			local mine = info and (def.ours or info.isInDefaultPosition or StillOurs(info, was[key]))
			-- (A piece that became the console's own since this layout was written has no record to be untouched
			-- by: the update takes it in where it stands, once.)
			if keep then mine = info and (Untouched(info, key) or (def.since ~= nil and (ns.char.shape or 0) < def.since)) end
			if mine and def.when and not def.when(info, g, now) then mine = false end
			-- (Bars of ours stand in the game's: the console places them on the screen, never in the game's layout.)
			if mine and def.gameBar and L.OurBars() then mine = false end
			if mine and def.with and not taken[def.with] then mine = false end
			if mine then
				taken[def.system] = true
				local point, relativePoint, x, y, relativeTo, foot
				if def.place then point, relativePoint, x, y, relativeTo, foot = def.place(g, now, taken) end
				if point then
					info.anchorInfo = { point = point, relativeTo = relativeTo or "UIParent", relativePoint = relativePoint, offsetX = x, offsetY = y }
					info.anchorInfo2 = nil
					info.isInDefaultPosition = false
					-- (foot: where one docked on another stands on the screen, for what compares rows: L.IsStale)
					placed[key] = { point, x, y, relativeTo, foot = relativeTo and foot or nil }
				end
				if def.settings then
					local set = {}
					for setting, value in pairs(def.settings(g, now)) do
						Set(info, setting, value)
						set[setting] = value
					end
					written[key] = next(set) and set or nil
				end
			end
		end
	end
	return placed, written
end

-- Layouts

local function Presets() return Enum.EditModePresetLayoutsMeta.NumValues end

-- The game's gamepad mode is a screen of its own: the game puts a gamepad layout on as it turns on (and its Modern one
-- as it turns off). Ours there is a layout of its own, L.PAD_NAME, with our cooldown manager over the gamepad's
-- layout (the plate alone: L.PlateUp), and a record of its own: what the character's record says of a layout
-- (L.SIDED) is kept for each mode and swapped as the mode changes (L.Side), so the console with keys and mouse and
-- the plate on the gamepad never write over each other. `elsewhere` is kept the same way: you picked another layout
-- than ours in that mode yourself (Pad.lua), so ours isn't put back on there until you pick it again.
L.PAD_NAME = L.NAME .. " Gamepad"
L.SIDED = { "plate", "placed", "written", "starter", "previous", "preset", "built", "loose", "barsAt", "drop", "settle",
	"shape", "skipped", "undo", "updated", "roleFrames", "elsewhere" }
function L.Pad()
	local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
	return style ~= nil and style() == Enum.InputDeviceInterfaceType.Gamepad
end
local function SideNow() return L.Pad() and "pad" or "keys" end
-- The record of the mode in use, the other's put aside (ns.char.away).
function L.Side()
	local char = ns.char
	local want = SideNow()
	if not char or (char.side or "keys") == want then return end
	local away, back = {}, type(char.away) == "table" and char.away or {}
	for _, key in ipairs(L.SIDED) do
		away[key] = char[key]
		char[key] = back[key]
	end
	char.placed, char.loose = char.placed or {}, char.loose or {}
	char.away, char.side = away, want
end
-- The record of the mode not in use: what our cooldown manager was there.
function L.Away() return ns.char and type(ns.char.away) == "table" and ns.char.away or {} end

local function IsMine(layout)
	if not (layout and layout.layoutType == Character) then return false end
	if L.Pad() then return layout.layoutName == L.PAD_NAME end
	return layout.layoutName == L.NAME or layout.layoutName == L.WAS
end

-- Index of our layout in the saved list, or nil.
local function Mine(saved)
	for i, layout in ipairs(saved) do
		if IsMine(layout) then return i end
	end
end

-- Index for a new character layout: after the character's last, else after the
-- account's (as MakeNewLayout does). nil when the character is at the limit.
local function NewIndex(saved)
	local count, lastOfAccount, lastOfCharacter = 0, nil, nil
	for i, layout in ipairs(saved) do
		if layout.layoutType == Character then
			count, lastOfCharacter = count + 1, i
		else
			lastOfAccount = i
		end
	end
	if count >= Constants.EditModeConsts.EditModeMaxLayoutsPerType then return nil end
	return Presets() + (lastOfCharacter or lastOfAccount or 0) + 1
end

-- C_EditMode.GetLayouts hands over every layout whole, new each time (hundreds of KB), and "is it in use" is
-- asked from some thirty places, in bursts. What is only read is read from the family's one copy (Shy.Layouts'
-- store), kept until the game says its layouts changed or one is written. Never by the clock: a copy dropped after
-- a while was handed over anew by the next arrange, however rare. (Whatever writes asks the game itself, and drops
-- this. Before the game has its layouts in, a copy of our own is kept the same way.)
local Held = {}
local function Layouts()
	-- (Whatever reads a layout reads it with the record of the mode in use.)
	local char = ns.char
	if char and (char.side or "keys") ~= SideNow() then L.Side() end
	local shared = Shy.Layouts and Shy.Layouts.Store
	local info = shared and shared()
	if info then return info end
	if not Held.info then Held.info = C_EditMode.GetLayouts() end
	return Held.info
end
local function Forget()
	Held.info = nil
	Kept.presets.list = nil
	local stale = Shy.Layouts and Shy.Layouts.Stale
	if stale then stale() end
	if Shy.HubBriefStale then Shy.HubBriefStale("screen") end
end
L.Forget = Forget

-- Your pieces' places in each layout you have left, so coming back to one finds them where you had them. Kept in
-- ns.char.kept by the layout's key (L.Key), as HUD.Places gives them. Only while the console arranges the screen
-- (T.db.arrange): without it, a layout never moves your pieces.
-- The key of an Edit Mode layout by its index: "game:<index>" for the game's own, "own:<name>/<type>" for one of yours.
-- nil for ours, which the console's style names instead.
function L.KeyAt(index)
	if type(index) ~= "number" then return nil end
	if index <= Presets() then return "game:" .. index end
	local layout = Layouts().layouts[index - Presets()]
	if not layout or IsMine(layout) then return nil end
	return "own:" .. tostring(layout.layoutName) .. "/" .. tostring(layout.layoutType)
end
-- The key of the layout in use: the console's style, or the game layout under the plate alone, or the one in use.
-- (The plate's record counts only while its layout is in use: you may have deleted it or picked another.)
function L.Key()
	if L.IsActive() then return "console:" .. L.Style() end
	local char = ns.char
	if L.Plated() then
		if char.preset then return "game:" .. (char.preset + 1) end
		local was = char.previous
		if was and was.preset then return "game:" .. was.preset end
		if was then return "own:" .. tostring(was.name) .. "/" .. tostring(was.type) end
		return nil
	end
	local info = Layouts()
	return L.KeyAt(info and info.activeLayout)
end
-- Whether the layout in use is one of the game's (Modern, Classic), with the plate alone over it or not.
function L.OnGame()
	local key = L.Key()
	return key ~= nil and key:find("^game:") ~= nil
end
-- Screen metadata beyond HUD places: ShyPanel's placement setting and folded panel states. Kept per layout in
-- ns.char.kept[key].meta and held in `before.meta` while a layout is previewed, so switching to a new layout starts
-- clean with that layout's defaults and going back restores the previous screen whole.
-- Each is read and set through its own addon: ShyPanel's setting row, ShySkin's map fold.
L.Meta = {}
function L.Meta.Fold()
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.MapShut ~= nil and skin.ShutMap ~= nil and skin or nil
end
function L.Meta.Capture()
	local quests = Shy.HUD.Find("shyquest")
	local questsOpen
	if quests and quests.toggle and quests.toggle.get then questsOpen = quests.toggle.get() == true end
	local fold, mapShut = L.Meta.Fold(), nil
	if fold then mapShut = fold:MapShut() end
	return {
		panelPlace = Shy.addons.Panel and Shy.Settings.Value("Panel", "place") or nil,
		questsOpen = questsOpen,
		mapShut = mapShut,
	}
end
function L.Meta.Reset()
	if Shy.addons.Panel then Shy.Settings.Change("Panel", "place", "auto") end
end
function L.Meta.Unfold()
	local quests = Shy.HUD.Find("shyquest")
	if quests and quests.toggle and quests.toggle.get and quests.toggle.set and quests.toggle.get() == false then
		quests.toggle.set(true)
	end
	local fold = L.Meta.Fold()
	if fold then fold:ShutMap(false) end
end
function L.Meta.Restore(meta, opts)
	if type(meta) ~= "table" then return end
	if meta.panelPlace ~= nil and Shy.addons.Panel then Shy.Settings.Change("Panel", "place", meta.panelPlace) end
	if opts and opts.fold then
		local quests = Shy.HUD.Find("shyquest")
		if meta.questsOpen ~= nil and quests and quests.toggle and quests.toggle.get and quests.toggle.set
			and (quests.toggle.get() == true) ~= meta.questsOpen then
			quests.toggle.set(meta.questsOpen)
		end
		local fold = L.Meta.Fold()
		if meta.mapShut ~= nil and fold then fold:ShutMap(meta.mapShut) end
	end
end

-- Remembers where your pieces stand and this screen's metadata in the layout `key`, as you leave it.
function L.KeepPlaces(key)
	if not (key and T.db.arrange) then return end
	if type(ns.char.kept) ~= "table" then ns.char.kept = {} end
	-- (Every piece there is now has an entry, an empty one at its home: Recall tells those from pieces made later.)
	local places = Shy.HUD.Places()
	Shy.HUD.Each(function(box)
		if box.id and not box.window and places[box.id] == nil then places[box.id] = {} end
	end)
	ns.char.kept[key] = { places = places, meta = L.Meta.Capture() }
end
-- Puts your pieces and screen metadata back where you had them in the layout `key`, if you have been there. A piece
-- made since you left it (a bar of yours made in another layout) stays where it stands now: the layout never knew it.
-- Returns whether it did.
function L.Recall(key)
	local entry = key and T.db.arrange and type(ns.char.kept) == "table" and ns.char.kept[key]
	if type(entry) ~= "table" then return false end
	-- Legacy kept entries (saved before screen metadata existed) may hold stale/misplaced preview state:
	-- drop them so the layout starts clean instead of showing a false Custom state.
	if type(entry.meta) ~= "table" then
		ns.char.kept[key] = nil
		return false
	end
	local kept = Shy.CopyTable(entry.places)
	local places = Shy.HUD.Places()
	for id, saved in pairs(places) do
		if kept[id] == nil then kept[id] = saved end
	end
	L.Meta.Restore(entry.meta)
	Shy.HUD.PutPlaces(kept)
	return true
end
-- Moving from the layout `leaving` to `coming` (keys, L.Key): your places in the one left are kept, and the one come
-- to finds yours again. take: the layout takes the pieces in first (a console's setup, Arrange.TakeIn). The same
-- layout set up again takes them in and forgets what was kept there: that is its Reset.
function L.Move(leaving, coming, take)
	if leaving and leaving == coming then
		if take then ns.Arrange.TakeIn() end
		if type(ns.char.kept) == "table" then ns.char.kept[coming] = nil end
		return
	end
	L.KeepPlaces(leaving)
	if take then ns.Arrange.TakeIn() end
	if not L.Recall(coming) and take then Shy:Fire("SHY_HUD_PLACES") end
end

-- A size slider's value as the console's layout keeps it while it is the one in use, in percent (Stored's way
-- back: steps counted up from the slider's least); nil while another layout is in use, or one without it.
function L.Held(system, setting)
	if setting == nil then return nil end
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	local entry = IsMine(layout) and Find(layout, system) or nil
	local value = entry and Value(entry, setting)
	if type(value) ~= "number" then return nil end
	local slider = Slider(system, setting)
	if not slider.ConvertValue then return value end
	return slider.minValue + value * (slider.stepSize or 1)
end

-- ShyCore's Shy.Role: the tank and healer layouts say whose screen this is while one is in use, so threat reads
-- as theirs with no group role given. Told a frame later: the game may be applying a layout from inside a call.
local function TellRole()
	if not ns.char then return end
	local style = L.IsActive() and L.Style() or nil
	Shy.SetLayoutRole(Console.Plays(style))
end

-- A layout put on (or back) in this call, after Edit Mode laid the game's frames: everything of ours laid in the same
-- frame, so the screen is drawn once. The role, the arrange, then the news again for what places itself by the
-- arranged screen (the XP bar's width and home, the drawers), and what they changed arranged round. Then what follows
-- the bars (Shy.HUD.Settled).
function L.LayNow(why)
	TellRole()
	Shy:Fire("SHY_CONSOLE")
	ns.Arrange.Apply(why)
	if ns.Cockpit and ns.Cockpit.Measure then ns.Cockpit.Measure() end
	Shy:Fire("SHY_CONSOLE")
	ns.Arrange.Apply(why .. ", told")
	if Shy.HUD.Follow then Shy.HUD.Follow() end
	Shy.HUD.Settled()
end
local layoutNews = CreateFrame("Frame")
layoutNews:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
layoutNews:SetScript("OnEvent", function()
	Forget()
	C_Timer.After(0, TellRole)
	Shy.Settings.Refresh()   -- the console came into use or went out of it: the settings that need it read again
end)
-- (Saved from the game's own Edit Mode: what it keeps changed, with no word of the layouts.)
EventRegistry:RegisterCallback("EditMode.SavedLayouts", Forget, Held)
Shy:On("SHY_LOGIN", TellRole)

function L.Exists()
	return Mine(Layouts().layouts) ~= nil
end

-- Our layout in use as the starter (`ns.char.starter`): the game's arrangement with only its side bars laid
-- beside the bottom bars. The console is not in use then, and every piece stands as it does before a setup; a
-- setup writes the console over it in place, and "back" returns to what stood before it.
function L.Started()
	if not (ns.char and ns.char.starter) then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true
end

-- The console in use: our layout is the one in use, and this character's saved record says the console laid it out.
-- (The game keeps Edit Mode layouts itself, apart from our saved settings: a layout of ours left from settings since
-- put aside is the game's arrangement as it stands, not a console, and every piece keeps to it.)
function L.IsActive()
	local info = Layouts()
	local char = ns.char
	if not char or char.starter or char.plate then return false end
	if not IsMine(info.layouts[info.activeLayout - Presets()]) then return false end
	return char.built ~= nil or next(char.placed or {}) ~= nil
end

-- The cooldown manager as ours, under your character: the console's plate, or the plate alone (L.PlateUp: your own
-- layout with only the plate's pieces written, ns.char.plate). Whatever is the plate's own asks this, not IsActive.
function L.Plated()
	if L.IsActive() then return true end
	local char = ns.char
	if not (char and char.plate) then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true
end

-- Our layout in use with no record of it for this character (its settings set aside since, or lost): what stands in it
-- is an old console's, not yours. Not the starter, nor the plate alone, whose records say what they are.
function L.Leftover()
	local char = ns.char
	if not char or char.starter or char.plate then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true and not L.IsActive()
end

-- Is this system still where the console's setup put it, in the layout in use? (A piece the player moved
-- in Edit Mode since isn't; nor is anything while another layout is in use.)
function L.InPlace(system, index)
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if not IsMine(layout) then return false end
	local entry = Find(layout, system, index)
	return entry ~= nil and StillOurs(entry, ns.char.placed[Key(system, index)]) == true
end

-- Where the setup put a system that is still there: its point and offsets, as written. nil when it isn't.
function L.PlacedAt(system, index)
	if not L.InPlace(system, index) then return nil end
	local at = ns.char.placed[Key(system, index)]
	return at[1], at[2], at[3]
end

-- From the housing's foot down to the top of the room kept under it (the experience bar's), as the layout in
-- use was written: the same whatever stands in that room now. (One written before the pet deck kept a slim row
-- for the pet bar between the two, by role.)
function L.Drop(g)
	if ns.char.drop then return ns.char.drop end
	return g.role and 2 * Console.SEAM + Console.PET.was or Console.SHELF
end

-- Was the console set up for different inputs than now, or with the old bar
-- order (the main bar below another that is on: see Console.ORDER)?
-- Two signatures read the same when every number in them does to a tenth. Some inputs are measured, not set
-- (the XP bars' room is rows times the screen's pixel, 26.500000502914 on one load and a hair under on the next),
-- and that much is no change to the screen. (Signatures saved before are read the same way: nothing goes stale
-- for this alone.) The wings' art round chat and the meter (Signature's words after its first 28) is no change either:
-- what is docked to them follows them through the dock, so nothing needs setting up again.
local WINGS = { from = 29, count = 2 * Console.SIDES }
local function Same(a, b)
	if a == b then return true end
	if a == nil or b == nil then return false end
	local function Tenths(text)
		local words, n = {}, 0
		for word in text:gmatch("%S+") do
			n = n + 1
			if n < WINGS.from or n >= WINGS.from + WINGS.count then words[#words + 1] = word end
		end
		-- (every number, whole ones too: 26 on one load can be 26.0000001 on the next)
		return (table.concat(words, " "):gsub("%-?%d+%.?%d*", function(number) return ("%.1f"):format(tonumber(number)) end))
	end
	return Tenths(a) == Tenths(b)
end

function L.IsStale()
	if ns.char.built == nil then return false end
	local now = Now()
	local placed = ns.char.placed
	local main = placed[Key(System.ActionBar, Bar.MainBar)]
	-- (Only where the layout keeps the main bar on top: one whose own order lays it lowest, the minimal one, is so
	-- by design, and would be laid out again forever.)
	local role = Console.ROLE[now.style]
	local lowest = role and role.order and role.order[1] == "main"
	for row, index in pairs(lowest and {} or { bar2 = Bar.Bar2, bar3 = Bar.Bar3 }) do
		local other = placed[Key(System.ActionBar, index)]
		if now[row] and main and other and (main.foot or main[3]) < (other.foot or other[3]) - 1 then return true end
	end
	local signed = Signature(now)
	if Same(ns.char.built, signed) then
		ns.char.staleAs = nil
		return false
	end
	-- (what it was judged on, kept with the one it was laid out on: which input moved, where it can be read)
	ns.char.staleAs = signed
	return true
end

-- Has the player made the screen their own, so a setup would undo it? "own": another Edit Mode layout of
-- theirs is in use (not one of the game's), its name second. "changed": the console's layout is, and since
-- the setup a piece it placed was moved or resized in Edit Mode, a piece of ours moved or sized in layout
-- mode (a setup takes them all in, Arrange.TakeIn), or a piece taken out of the cockpit. Else false.
function L.Custom()
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if not layout then return false end
	if not IsMine(layout) then return "own", layout.layoutName end
	-- (Ours, but no console in it: the starter, the plate alone, one left from before. The game's arrangement, which
	-- you never laid out as a layout of your own.)
	if not L.IsActive() then return false end
	if next(ns.char.loose) or ns.char.barsAt then return "changed" end
	local placed, written = ns.char.placed or {}, ns.char.written or {}
	for _, entry in ipairs(layout.systems) do
		local key = Key(entry.system, entry.systemIndex)
		if placed[key] and not StillOurs(entry, placed[key]) then return "changed" end
		for setting, value in pairs(written[key] or {}) do
			local now = Value(entry, setting)
			if type(now) == "number" and type(value) == "number" and abs(now - value) > Console.HAIR then return "changed" end
		end
	end
	if T.db.arrange then
		local moved = false
		-- (The map's size is yours through any setup, Arrange.TakeIn: only a place of its own counts.)
		local map = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
		Shy.HUD.Each(function(box)
			if moved or box.window then return end
			if box == map then moved = ns.Placed(box) else
				-- (A dock the console wrote itself, as the layout lays its bars, is not a move of yours: Docks.Planned.)
				local saved = Shy.HUD.Entry(box)
				local plain = saved and saved.planned == true and saved.dockTo ~= nil and not saved.x and not saved.w
				moved = not plain and Shy.HUD.IsChanged(box)
			end
		end)
		if moved then return "changed" end
	end
	return false
end

-- A setup measures the screen before its reload, and the reload moves what it measures (the pieces only
-- stand where it wrote them now): the first login after a setup takes the inputs as they stand, and the
-- settings it wrote as the game keeps them (L.Custom compares with these). live: setup's picks went on as you
-- made them, and this takes them as they stand now; the setup window is still open and Finish reloads, so the
-- first login after it takes them again, as the screen stands without setup over it.
function L.Settle(live)
	if not ns.char.settle then return end
	if not live then ns.char.settle = nil end
	if not L.IsActive() then return end
	ns.char.built = Signature(Now())
	Shy.HUD.EdgeLaid(L.Laid)
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	for _, entry in ipairs(layout.systems) do
		for setting in pairs(ns.char.written and ns.char.written[Key(entry.system, entry.systemIndex)] or {}) do
			local now = Value(entry, setting)
			if now ~= nil then ns.char.written[Key(entry.system, entry.systemIndex)][setting] = now end
		end
	end
	if live then
		Shy:Fire("SHY_CONSOLE")
		if ns.Arrange then ns.Arrange.Apply("layout settled") end
		if Shy.HUD and Shy.HUD.Follow then Shy.HUD.Follow() end
	end
end

-- The inputs saved at setup and today's, for the position report.
function L.Signatures()
	return ns.char.built or "-", Signature(Now())
end

-- Bars that grow with the character

-- Each step: which of bars 2 to 5 are on. Rows fill the housing from the floor
-- up; bar 4, the first side bar, is there from the start for food, potions and
-- the like. A step holds its rows' buttons less SPARE for what isn't an ability.
L.STEPS = {
	{ bar2 = false, bar3 = false, right = true, left = false, rows = 1, sides = 1 },
	{ bar2 = true, bar3 = false, right = true, left = false, rows = 2, sides = 1 },
	{ bar2 = true, bar3 = true, right = true, left = false, rows = 3, sides = 1 },
	{ bar2 = true, bar3 = true, right = true, left = true, rows = 3, sides = 2 },
}
L.SPARE = 2
L.LOGIN_LOOK = 2   -- seconds after entering the world before the bars are checked against the layout
-- A step as given: one of L.STEPS by its number, or the bars themselves ({ bar2, bar3, right, left }: the layout page's
-- rows and side bars picked apart). nil for neither.
function L.StepOf(step)
	if type(step) == "table" then return step end
	return L.STEPS[step]
end
L.KEYED = 4   -- the step a layout of keys needs: three rows, and both side bars (the flyouts) for the number row
-- The game's switches (GetActionBarToggles) and action pages (MultiActionBars.lua) of bars 2 to 5.
local TOGGLED = {
	{ key = "bar2", toggle = 1, bar = 2, page = "BOTTOMLEFT_ACTIONBAR_PAGE" },
	{ key = "bar3", toggle = 2, bar = 3, page = "BOTTOMRIGHT_ACTIONBAR_PAGE" },
	{ key = "right", toggle = 3, bar = 4, page = "RIGHT_ACTIONBAR_PAGE" },
	{ key = "left", toggle = 4, bar = 5, page = "LEFT_ACTIONBAR_PAGE" },
}

-- Abilities that go on a bar: active spells and flyouts in the spellbook, each
-- name once (ranks share it). Guild perks, hidden lines and other specs' don't count.
function L.Abilities()
	local seen, count = {}, 0
	local bank = Enum.SpellBookSpellBank.Player
	local spell, flyout = Enum.SpellBookItemType.Spell, Enum.SpellBookItemType.Flyout
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and not info.isGuild and not info.shouldHide and not info.offSpecID then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				if item and (item.itemType == spell or item.itemType == flyout) and not item.isPassive and not item.isOffSpec then
					local name = item.name
					if name ~= nil and not issecretvalue(name) and not seen[name] then
						seen[name] = true
						count = count + 1
					end
				end
			end
		end
	end
	return count
end

-- Buttons a step has room for: its rows, and a second side bar.
function L.Room(i)
	local step = L.STEPS[i]
	return (step.rows + step.sides - 1) * Console.BUTTONS - L.SPARE
end

-- The smallest step with room for this many abilities.
function L.StepFor(abilities)
	for i = 1, #L.STEPS do
		if abilities <= L.Room(i) then return i end
	end
	return #L.STEPS
end

-- The smallest step that has every bar in `on` ({ bar2, bar3, right, left }).
local function Holds(on)
	for i, step in ipairs(L.STEPS) do
		local all = true
		for _, def in ipairs(TOGGLED) do
			if on[def.key] and not step[def.key] then all = false end
		end
		if all then return i end
	end
	return #L.STEPS
end

-- Does this bar hold anything? Its buttons keep their actions while it's off.
local function Holding(def)
	local first = (_G[def.page] - 1) * Console.BUTTONS
	for slot = first + 1, first + Console.BUTTONS do
		local has = HasAction(slot)
		if not issecretvalue(has) and has then return true end
	end
	return false
end

-- The step the bars are at now (the game's switches).
function L.StepNow()
	local toggles, on = L.Toggles(), {}
	for _, def in ipairs(TOGGLED) do on[def.key] = toggles[def.toggle] and true or false end
	return Holds(on)
end

-- The step a grown setup gives: what the abilities need, and never fewer bars than hold something.
function L.GrowStep()
	local on = {}
	for _, def in ipairs(TOGGLED) do on[def.key] = Holding(def) end
	return max(L.StepFor(L.Abilities()), Holds(on))
end

function L.Grows()
	return ns.char.grow and true or false
end

-- Will a setup now switch the damage meter on? While ShyCore's setup window is
-- open its game settings decide; otherwise a first setup does (Furnish).
local function MeterComing()
	local picked = Shy.Setup.Picked("damageMeter")
	if picked ~= nil then return picked end
	return not ns.char.furnished
end

-- The plan now, or at another size and layout. whole: as a setup would leave
-- it, everything Furnish turns on counted as on, or with `grow` the bars of the
-- step the abilities call for (for the previews): true for that step, a number
-- for a step, "all" for every bar (the "every bar now" choice), nil or false
-- for the bars as they are.
function L.Plan(size, whole, style, grow)
	if not (size or whole or style or grow) then
		-- The plan now: the kept one while nothing it reads has changed (Kept), and the kept one must be as it was made.
		-- The look is written into the same tables each time; only a change is copied out.
		Kept.asked = (Kept.asked or 0) + 1
		local look, seen = Now(false, Kept.spare), Kept.seen
		if seen and Kept.Alike(look, seen, 1) and Kept.Alike(Kept.now, seen, 1) then return Kept.g, Kept.now end
		Kept.why = Kept.Differs(look, seen)
		if Kept.Back(look) then return Kept.g, Kept.now end
		local now = Kept.Copy(look, 1)
		Kept.seen = Kept.Into(Kept.Shelve(), look, 1)
		Kept.now, Kept.g, Kept.c, Kept.fight = now, nil, nil, nil
		Console.kept.now, Console.kept.g = nil, nil
		Kept.g = Console.Build(now)
		Console.kept.now, Console.kept.g = now, Kept.g
		return Kept.g, now
	end
	local coming = false
	if whole then
		coming = { meter = MeterComing() or nil }
		if grow == "all" or (not grow and not ns.char.furnished) then
			coming.bar2, coming.bar3, coming.right, coming.left = true, true, true, true
		elseif grow then
			local step = L.StepOf((type(grow) == "number" or type(grow) == "table") and grow or L.GrowStep())
			coming.bar2, coming.bar3, coming.right, coming.left = step.bar2, step.bar3, step.right, step.left
		end
	end
	local now = Now(coming)
	if size then now.size = size end
	if Console.STYLES[style] then
		now.style = style
		Mapped(now)
	end
	if size or style then now.alone, now.gameBars, now.gameFrames, now.gamePlayer, now.gamePad = nil, nil, nil, nil, nil end   -- (a console drawn: its own housing)
	return Console.Build(now), now
end

-- Plans for many layouts from one look at the screen (the layouts' pictures): it is measured once, as a setup would
-- leave it, and each layout planned from a copy of that with its own bars. What the copies share is only read.
--   local plan = L.Planner(size)
--   local g, now = plan(style, bars)   bars: { bar2, bar3, right, left } (a step, L.StepOf), nil for every bar
function L.Planner(size)
	local base = Now({ meter = MeterComing() or nil, bar2 = true, bar3 = true, right = true, left = true })
	if size then base.size = size end
	base.alone, base.gameBars, base.gameFrames, base.gamePad = nil, nil, nil, nil
	local real = base.low or base.map
	return function(style, bars)
		local now = {}
		for key, value in pairs(base) do now[key] = value end
		now.low, now.map = nil, real
		if bars then
			now.bar2, now.bar3 = bars.bar2 and true or false, bars.bar3 and true or false
			local first, second
			for _, def in ipairs(SIDE_BARS) do
				if bars[def[3]] then
					if first == nil then first = def[2] elseif second == nil then second = def[2] end
				end
			end
			now.rackRight, now.rackLeft = first, second
		end
		if Console.STYLES[style] then now.style = style end
		Mapped(now)
		return Console.Build(now), now
	end
end

-- A plan's inputs with the bags' row under the menu's, or without it, whatever stands now: a choice not
-- made yet (the previews), or one that waits for a reload (a setup).
function L.WithBags(now, on)
	now.bagsGone = not on
	now.column.bags = on and now.bagsRow or nil
end

-- Cooldowns in combat only: the essential and utility rows' own Edit Mode visibility, written into
-- the console's layout. The game applies a layout's settings at a reload.

local function ViewerInfo(layout, key)
	return Find(layout, System.CooldownViewer, Enum.EditModeCooldownViewerSystemIndices[HIDES[key]])
end

-- Writes the option into `layout`. fresh: the layout was just copied from the player's, so what
-- the rows had is theirs. Turned off, each row gets back what it had before (ns.char.shown).
-- Returns true when something changed.
local function Visibility(layout, fresh)
	local visible = Enum.CooldownViewerVisibleSetting
	if fresh then wipe(ns.char.shown) end
	ns.char.off = ns.char.off or {}
	if fresh then wipe(ns.char.off) end
	local was, off, changed = ns.char.shown, ns.char.off, false
	-- A row switched off (L.RowOn) is written hidden; what it had is kept (ns.char.off) and given back when it is on.
	for key, name in pairs(VIEWERS) do
		local info = Find(layout, System.CooldownViewer, Enum.EditModeCooldownViewerSystemIndices[name])
		if info then
			local now = Value(info, Viewer.VisibleSetting)
			if not L.RowOn(key) then
				if now ~= visible.Hidden then
					off[key] = now or visible.Always
					Set(info, Viewer.VisibleSetting, visible.Hidden)
					changed = true
				end
			elseif off[key] ~= nil then
				Set(info, Viewer.VisibleSetting, off[key])
				off[key] = nil
				changed = true
			end
		end
	end
	for key in pairs(HIDES) do
		local info = ViewerInfo(layout, key)
		if info and L.RowOn(key) then
			local now, want = Value(info, Viewer.VisibleSetting), nil
			if T.db.cooldownsInCombat then
				if was[key] == nil then was[key] = now or visible.Always end
				want = visible.InCombat
			elseif was[key] ~= nil then
				want, was[key] = was[key], nil
			end
			if want ~= nil and want ~= now then
				Set(info, Viewer.VisibleSetting, want)
				changed = true
			end
		end
	end
	return changed
end

-- Does the layout in use show this cooldown row ("essential" or "utility") only in combat?
function L.CombatOnly(key)
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	local entry = layout and ViewerInfo(layout, key)
	return entry ~= nil and Value(entry, Viewer.VisibleSetting) == Enum.CooldownViewerVisibleSetting.InCombat
end

-- Does a fight beginning or ending show or hide any of these frames (global names) by its own setting: an action
-- bar's visibility in Edit Mode ("InCombat", "OutOfCombat"), a cooldown viewer's? Only then can a fight's edge
-- move what is measured round them. Read from the frames, as the game keeps them; nothing is written.
L.FIGHT_SHOWN = { InCombat = true, OutOfCombat = true }
function L.FightShows(names)
	local viewer = Enum.CooldownViewerVisibleSetting and Enum.CooldownViewerVisibleSetting.InCombat
	for _, name in ipairs(names) do
		local frame = rawget(_G, name)
		if type(frame) == "table" then
			local bar, rows = rawget(frame, "visibility"), rawget(frame, "visibleSetting")
			if (type(bar) == "string" and L.FIGHT_SHOWN[bar]) or (viewer ~= nil and rows == viewer) then return true end
		end
	end
	return false
end

-- The option changed: written into the console's layout at once if it is in use, with the reload
-- asked for; otherwise it waits for the next setup. In a fight, once the fight is over.
local afterFight, owedCooldowns
function L.CooldownsInCombat()
	if not L.Plated() then return end
	if InCombatLockdown() then
		if not afterFight then
			afterFight = CreateFrame("Frame")
			afterFight:SetScript("OnEvent", function(self)
				self:UnregisterEvent("PLAYER_REGEN_ENABLED")
				L.CooldownsInCombat()
			end)
		end
		afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
		owedCooldowns = true
		return
	end
	owedCooldowns = nil
	Forget()
	local info = C_EditMode.GetLayouts()
	local mine = Mine(info.layouts)
	if not (mine and Visibility(info.layouts[mine])) then return end
	Shy.HUD.SaveLayouts(info)
	Forget()
	Shy.Settings.Refresh()
	Shy.Reload("Your cooldown setting is saved. Reload to see it.")
end

-- The option is on but the console's layout in use was written without it. The layout is never
-- rewritten unasked, so this is only said (once per character). Not while a fight holds the writing up.
function L.CooldownsWaiting()
	return T.db.cooldownsInCombat and not owedCooldowns and next(ns.char.shown) == nil and L.Plated() and not L.CombatOnly("essential")
end

-- First setup, and per-size text

-- A character's first setup turns on what the console is built from, the way
-- the default options do:
--     SetActionBarToggles    bars 2 and 3 (housing), 4 and 5 (racks)
--     damageMeterEnabled     the right wing
-- Once per character (ns.char.furnished): what the player turns off later stays off.
-- With a step (bars that grow), every setup sets bars 2 to 5 to that step's.
-- From ShyCore's setup window the meter is its game settings' to switch
-- (opts.pieces = false): the game step runs first, and here only the bars are.
local PIECES = {
	{ cvar = "damageMeterEnabled", name = "the damage meter" },
}
local left = false   -- L.Leave ran: nothing of the game's is switched again this session

-- The bars' switches as they stood before the first one switched here, kept once for the character (L.Leave).
local function KeepBars()
	if ns.char.barsWas == nil then ns.char.barsWas = L.Toggles() end
end

-- The cooldown manager and the personal resource display, as our settings have them (any row on, L.ROW_ON, and
-- T.db.display): every setup switches them so. The rows are the plate's only with a layout of ours: `ours` says one
-- is being written. With none, the game's own cooldown manager is yours: left as you have it.
function L.Switch(ours)
	if left then return end
	local mine = ours or L.IsActive()
	local want = { [K.DISPLAY_CVAR] = T.db.display and true or false }
	if mine then want[K.VIEWER_CVAR] = ViewerWanted() end
	for cvar, on in pairs(want) do
		if C_CVar.GetCVarBool(cvar) ~= on then C_CVar.SetCVar(cvar, on and "1" or "0") end
	end
end

-- The game's own cooldown rows and swing bars, by their Edit Mode systems.
L.GAME_ROWS = {
	{ system = System.CooldownViewer, indices = "EditModeCooldownViewerSystemIndices", names = { "Essential", "Utility", "BuffIcon", "BuffBar" } },
	{ system = System.SwingTimer, indices = "EditModeSwingTimerSystemIndices", names = { "MainHand", "OffHand", "Ranged" } },
}

-- Does a system of the game's stand as the game ships it in the layout in use: where its layout puts it, its settings a
-- preset's? True with one of the game's layouts in use, or an old console's left over (what stands in it is its
-- doing, never yours). nil while the console is in use: it places them itself. `systems`: { { system, index }, ... },
-- true only when every one of them does.
function Kept.Shipped(presets, entry, system, index)
	if not entry.isInDefaultPosition then return false end
	if #presets == 0 then return true end
	for _, preset in ipairs(presets) do
		local own = Find(preset, system, index)
		if own then
			local same = true
			for _, setting in ipairs(own.settings or Kept.NONE) do
				local now = Value(entry, setting.setting)
				if now ~= nil and now ~= setting.value then
					same = false
					break
				end
			end
			if same then return true end
		end
	end
	return false
end

function L.AsShipped(systems)
	if L.IsActive() then return nil end
	if L.Leftover() then return true end
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if not layout then return true end
	local presets = Kept.ShippedPresets() or Kept.NONE
	for _, each in ipairs(systems) do
		local entry = Find(layout, each[1], each[2])
		if entry and not Kept.Shipped(presets, entry, each[1], each[2]) then return false end
	end
	return true
end

-- The game's cooldown rows and swing bars, as the game ships them (L.AsShipped).
function L.GameRowsAsShipped()
	local systems = {}
	for _, rows in ipairs(L.GAME_ROWS) do
		local indices = Enum[rows.indices]
		for _, name in ipairs(rows.names) do
			local index = indices and indices[name]
			if index ~= nil then systems[#systems + 1] = { rows.system, index } end
		end
	end
	return L.AsShipped(systems)
end

-- "a", "a and b", "a, b and c".
local function Listed(items)
	if #items < L.AND_ONLY then return table.concat(items, " and ") end
	return table.concat(items, ", ", 1, #items - 1) .. " and " .. items[#items]
end

local function Bars(numbers)
	return (#numbers > 1 and "action bars " or "action bar ") .. Listed(numbers)
end

-- Returns what to pass to Now as `coming`: what a first setup just turned on
-- (every bar, and the meter unless `pieces` is false), the step's bars with a
-- step, else false.
local function Furnish(step, pieces)
	local first = not ns.char.furnished
	if not (first or step) then return false end
	ns.char.furnished = true
	pieces = first and pieces
	local new, gone = {}, {}
	local coming = { meter = pieces or nil }
	local on, bars = L.Toggles(), {}
	local was = { on[1], on[2], on[3], on[4] }
	if step then
		local want = L.StepOf(step)
		for _, def in ipairs(TOGGLED) do
			local now = want[def.key]
			coming[def.key] = now
			if now and not on[def.toggle] then bars[#bars + 1] = tostring(def.bar) end
			if on[def.toggle] and not now then gone[#gone + 1] = tostring(def.bar) end
			on[def.toggle] = now
		end
	elseif first then
		for _, def in ipairs(TOGGLED) do
			if not on[def.toggle] then bars[#bars + 1] = tostring(def.bar) end
			on[def.toggle] = true
			coming[def.key] = true
		end
	end
	if on[1] ~= was[1] or on[2] ~= was[2] or on[3] ~= was[3] or on[4] ~= was[4] then
		KeepBars()
		Shy.Bars.Want(Shy.Bars.FromSwitches(on), { by = "console" })
	end
	if #bars > 0 then new[#new + 1] = Bars(bars) end
	if pieces then
		for _, piece in ipairs(PIECES) do
			if not C_CVar.GetCVarBool(piece.cvar) then
				C_CVar.SetCVar(piece.cvar, "1")
				new[#new + 1] = piece.name
			end
		end
	end
	ns.char.news = #new > 0 and Listed(new) or nil
	ns.char.stowed = #gone > 0 and Bars(gone) or nil
	return coming
end

-- Text sizes per console size: chat font size, and the meter's Edit Mode text size in percent.
L.WEAR = {
	compact = { chat = 11, meter = 90 },
	roomy = { chat = 12, meter = 100 },
	grand = { chat = 14, meter = 110 },
}

-- A chat window's text size: on the window now, and kept. The two things the game's own text size menu does. No
-- FCF_ function is called: chat must stay untainted.
function L.ChatText(i, size)
	local frame = _G["ChatFrame" .. i]
	if frame and frame.GetFont and frame.SetFont then
		local file, _, flags = frame:GetFont()
		-- (A window never sized is kept as 0: the game shows its default for that.)
		if file then frame:SetFont(file, size > 0 and size or CHAT_FRAME_DEFAULT_FONT_SIZE, flags) end
	end
	SetChatWindowSize(i, size)
end

local function Wear(wear)
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local _, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
		if shown or docked then L.ChatText(i, wear.chat) end
	end
end

-- After the reload: report what the setup turned on, and what it put away.
local function Tell()
	local news, stowed = ns.char.news, ns.char.stowed
	ns.char.news, ns.char.stowed = nil, nil
	if news then
		T:Print("setup turned on " .. news
			.. ". Turn any of them off in the game's options. Setting up again won't turn them back on.")
	end
	if stowed then
		T:Print("put away " .. stowed .. " until you learn more abilities. You keep their buttons.")
	end
end
Shy:On("SHY_LOGIN", function() C_Timer.After(L.WAIT.tell, Tell) end)

-- Live: the setup window's picks and the Screen room's go on the screen as they are made. The layout is
-- written and applied at once (Activate), with no reload. Edit Mode applying a layout for an addon leaves
-- what it writes tainted until the next reload, so the setup window's Finish reloads, and closing it puts
-- back what stood before the first pick (Unpreview) and asks for one (Owed). The room keeps what it put on
-- (Keep) with no reload. It asks for one only if the game blocks something of the family's after the pick.
local before   -- what stood before the first live pick: the layouts, the bars' switches, chat's text sizes, ns.char
local owed     -- a layout was applied live since the last reload
local wearing  -- a live pick waiting for the bars it switched on (L.Wear)

local function Hold()
	if before then return end
	local chat = {}
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local _, size = GetChatWindowInfo(i)
		chat[i] = size
	end
	-- (Exactly as it stood: the game's layouts whole, the bars, chat, the console's own record, and where every piece
	-- of ours was, since a layout takes them in: Arrange.TakeIn.)
	before = { info = C_EditMode.GetLayouts(), toggles = L.Toggles(), chat = chat, char = Shy.CopyTable(ns.char),
		display = C_CVar.GetCVar(K.DISPLAY_CVAR), viewer = C_CVar.GetCVar(K.VIEWER_CVAR), places = Shy.HUD.Places(),
		meta = L.Meta.Capture(), key = L.Key(),
		db = { menuDrawer = T.db.menuDrawer, arrange = T.db.arrange, swing = T.db.swing, swingTaken = T.db.swingTaken or false,
			gryphons = ns.Gryphons() },
		bars = ns.Bars and ns.Bars.Hold() or nil,
		moved = {} }
	Shy:Fire("SHY_TRYING", true)
end
-- A piece you move or size yourself while a layout is tried (setup's earlier pages, the Screen room): yours, so the
-- layout let go of leaves it where you put it (L.Unpreview). Only your own let-go says this; code placing a piece doesn't.
Shy:On("SHY_HUD_MOVED", function(box)
	if before and box and box.id then before.moved[box.id] = true end
end)

-- The game's own swing timer on as a layout of ours goes on: our swing row takes its place in the cooldown manager (the
-- game's bars faded, Swing.lua), so it isn't left standing on its own by your frames. Once: turned off after, it stays.
function L.TakeSwing()
	if T.db.swingTaken or T.db.swing or not C_CVar.GetCVarBool("showSwingTimer") then return end
	T.db.swing, T.db.swingTaken = true, true
	-- (The open setup's Add more pick follows, so its Finish keeps it on rather than writing back what stood before.)
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	if plan and plan.pieces then plan.pieces["Dock.swing"] = true end
	if ns.Swing then ns.Swing.Apply() end
	if Shy.Settings then Shy.Settings.Refresh() end
end

-- Applies layout `index` now (or by `call`, which makes it the one in use). The game applies one from inside
-- SetActiveLayout (EDIT_MODE_LAYOUTS_UPDATED); for the one already in use it may not, and then it is sent to
-- another and back.
local applied = false
local applying = CreateFrame("Frame")
applying:SetScript("OnEvent", function() applied = true end)
local function Activate(index, call)
	Shy.HUD.WroteEditMode()   -- (Edit Mode runs tainted until the reload: its ways in reload first)
	applied = false
	applying:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	if call then call() else Shy.HUD.SetActiveLayout(index) end
	if not applied then
		-- (The other layout is only passed through: nothing of the family's follows it there.)
		local editor = Shy.HUD.Editor
		local hold = editor and editor.Hold
		if hold then hold(true) end
		Shy.HUD.SetActiveLayout(Shy.HUD.Through(index))
		if hold then hold(false) end
		Shy.HUD.SetActiveLayout(index)
	end
	applying:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	Forget()
	owed = true
end

-- Bars 2 to 5 switched (Shy.Bars shows them once the game has its switches back): the pieces built round them are
-- laid again.
local function ShowBars()
	-- (Our bars are laid the moment they're switched: only the game's wait for their switches from the server.)
	if Shy.Bars.Provided() then return end
	for _, wait in ipairs(L.WAIT.bars) do
		C_Timer.After(wait, function()
			if InCombatLockdown() then return end
			T:Apply()
		end)
	end
end

-- Bus: "SHY_TRYING" (on, cancelled) as a layout goes on to be tried, and as it is kept or let go of (`cancelled`: what
-- stood before is back).
function L.Previewing() return before ~= nil end
-- The character's records a layout let go of leaves as they stand (L.Unpreview): the meter's, which setup keeps apart
-- from any layout (Meter.lua).
L.OUTLIVES = { "meterPlaced", "meterHad" }
function L.Owed() return owed == true end
function L.Wearing() return wearing ~= nil end

-- Finish: what is on the screen is the answer. The bars it switched on or put away since the first pick are
-- told after the reload, as a setup's are.
-- now: no reload is coming (a pick kept as it stands): told at once.
function L.Keep(now)
	local was = before
	before, wearing = nil, nil
	if not was then return end
	Shy:Fire("SHY_TRYING", false)
	local on, new, gone = L.Toggles(), {}, {}
	for _, def in ipairs(TOGGLED) do
		if on[def.toggle] and not was.toggles[def.toggle] then new[#new + 1] = tostring(def.bar) end
		if was.toggles[def.toggle] and not on[def.toggle] then gone[#gone + 1] = tostring(def.bar) end
	end
	ns.char.news = #new > 0 and Bars(new) or nil
	ns.char.stowed = #gone > 0 and Bars(gone) or nil
	if now then Tell() end
end

-- Puts back what stood before the first live pick: the layouts as they were (ours taken out again when a
-- pick added it), the one in use, the bars' switches, chat's text sizes and this character's console
-- settings. In a fight, once it is over.
-- places = false: your pieces stay where they stand now (Edit Mode's Revert and Undo put those back themselves).
local putting
function L.Unpreview(places)
	wearing = nil
	if not before then return end
	if InCombatLockdown() then
		if not putting then
			putting = CreateFrame("Frame")
			putting:SetScript("OnEvent", function(self)
				self:UnregisterEvent("PLAYER_REGEN_ENABLED")
				L.Unpreview(self.places)
			end)
		end
		putting.places = places
		putting:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	local was = before
	before = nil
	Shy.HUD.WroteEditMode()
	local added = not Mine(was.info.layouts) and Mine(C_EditMode.GetLayouts().layouts)
	Shy.HUD.SaveLayouts(was.info)
	if added then C_EditMode.OnLayoutDeleted(Presets() + added) end
	Activate(was.info.activeLayout)
	Shy.Bars.Want(Shy.Bars.FromSwitches(was.toggles), { by = "console" })
	-- (A live pick switches the cooldown manager and the display: back as they were.)
	for cvar, value in pairs({ [K.DISPLAY_CVAR] = was.display, [K.VIEWER_CVAR] = was.viewer }) do
		if C_CVar.GetCVar(cvar) ~= value then C_CVar.SetCVar(cvar, value) end
	end
	for i, size in pairs(was.chat) do
		local _, now = GetChatWindowInfo(i)
		if size and now ~= size then L.ChatText(i, size) end
	end
	-- (What setup put on apart from a layout stays as it is now: the meter it seats beside chat, and whether you had
	-- one on before. A layout let go of was never theirs.)
	local outlive = {}
	for _, key in ipairs(L.OUTLIVES) do outlive[key] = ns.char[key] end
	wipe(ns.char)
	for k, v in pairs(was.char) do ns.char[k] = v end
	for key, v in pairs(outlive) do ns.char[key] = v end
	Designs.Wear()   -- (each layout in the design it had before the pick)
	for k, v in pairs(was.db) do T.db[k] = v end
	-- (ShyBars and its bars as they stood: settings, rules and homes.)
	if ns.Bars then ns.Bars.Back(was.bars) end
	L.Meta.Restore(was.meta, { fold = true })
	-- Every piece of ours back where it stood, its size too; but one you moved or sized since stays as you left it.
	if places ~= false then
		local stood = was.places
		if next(was.moved) then
			local now = Shy.HUD.Places()
			stood = Shy.CopyTable(was.places)
			for id in pairs(was.moved) do stood[id] = now[id] end
		end
		Shy.HUD.PutPlaces(stood)
	end
	ShowBars()
	T:Apply()
	-- (Each piece laid again once everything it stands by is back: a piece docked to one that came back after it.)
	Shy.HUD.Act.ApplyAll()
	Shy:Fire("SHY_TRYING", false, true)
	Shy:Fire("SHY_CONSOLE")
	TellRole()
	Shy.HUD.Settled()
end

-- size: a key of Console.SIZES; style: a key of Console.STYLES; nil keeps the one in use.
-- opts: grow (true or false: keep it for this character), step (the bars of that step,
-- whether growing or not), words (what the reload panel says), pieces (false: a first
-- setup leaves the meter, cooldown manager and personal resource display alone), bags and drawer
-- (true or false: the bag bar under the menu, the menu in a drawer, as the settings will be after the
-- reload when they aren't yet: a setup that changes profile), live (true: applied now, no reload asked;
-- what stood before is kept for Unpreview), keep (true: the menu's drawer stays as the player left it), design (the
-- layout's design to take, Console.DESIGNS: nil keeps the one this character is on).
function L.SetUp(size, style, opts)
	opts = opts or {}
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() then return false, "gamepad" end   -- (the gamepad's screen has its own bars: only our plate goes there)
	local leaving = L.Key()   -- (your places in it are kept as it is left: Move)
	-- (Live: before anything is written, once SetUp's checks have passed.)
	if opts.live then
		local ok, why = L.CanSetUp()
		if not ok then return false, why end
		Hold()
	end
	-- (The console stands on bars of ours: on before anything is laid, so the bars' switches below are theirs.)
	if ns.Bars then ns.Bars.Take() end
	L.TakeSwing()
	Forget()
	local info = C_EditMode.GetLayouts()
	local saved, presets, active = info.layouts, Presets(), info.activeLayout
	local mine = Mine(saved)
	-- (Over the starter the console is written fresh, in the starter's place: nothing in it was the console's.)
	local starter = mine ~= nil and ns.char.starter == true
	-- (Over an old console's layout with no record of it, the console is written fresh from the game's own: what stands
	-- in it isn't yours to keep, and back goes to the game's.)
	local leftover = mine ~= nil and active == presets + mine and not starter and not L.IsActive()
	local again = mine ~= nil and active == presets + mine and not starter and not leftover

	local layout, index
	if again then
		layout = saved[mine]
		layout.layoutName = L.NAME
	else
		-- Copy the active layout: a preset or one of the player's.
		if leftover then active = C_EditMode.GetEditModeDefaultLayout() + 1 end
		local source = active <= presets and EditModePresetLayoutManager:GetCopyOfPresetLayouts()[active]
			or saved[active - presets]
		if not source then return false, "none" end
		if not mine then
			index = NewIndex(saved)
			if not index then return false, "full" end
		end
		layout = {
			layoutName = L.NAME, layoutType = Character, interfaceStyle = source.interfaceStyle,
			systems = Shy.CopyTable(source.systems),
		}
		-- (The starter kept what stood before it: that is still where "back" goes.)
		if not (starter and active == presets + mine) then
			ns.char.previous = active <= presets and { preset = active }
				or { name = source.layoutName, type = source.layoutType }
		end
	end
	ns.char.starter, ns.char.plate, ns.char.preset = nil, nil, nil

	if Console.SIZES[size] then ns.char.size = size end
	if Console.STYLES[style] then ns.char.style = style end
	-- (Its design: the one asked for, else the one this character is on. Worn before anything is planned.)
	Designs.Take(Console.STYLES[ns.char.style] and ns.char.style or Console.STYLE, opts.design)
	if opts.grow ~= nil then ns.char.grow = opts.grow and true or false end
	local coming = "console:" .. L.Style()
	-- Only save `leaving` into ns.char.kept when leaving your real starting layout (not intermediate previewed layouts).
	local saveLeaving = leaving and leaving ~= coming and (not before or leaving == before.key)
	-- Already on ShyUI (core.db.hud is ShyUI's table): save leaving, take pieces in, and recall/resize the minimap
	-- BEFORE Now() measures it so the layout is written for the final minimap size on the very first click (no jump).
	-- Preset previews (opts.live) always show the clean preset unless returning to the layout you started from (before.key).
	if not opts.fit and again then
		if saveLeaving then L.KeepPlaces(leaving) end
		ns.Arrange.TakeIn()
		local recalled
		if leaving and leaving == coming then
			if type(ns.char.kept) == "table" then ns.char.kept[coming] = nil end
		elseif not opts.live then
			recalled = L.Recall(coming)
		end
		if not recalled then Shy:Fire("SHY_HUD_PLACES") end
	end
	-- The bars: a step given, the one the abilities call for while growing, or every bar when "every bar" is picked.
	local step = L.StepOf(opts.step) and opts.step or (ns.char.grow and L.GrowStep()) or (opts.grow == false and #L.STEPS) or nil
	ns.char.loose = {}   -- pieces taken out or moved in Edit Mode are seated again
	ns.char.barsAt = nil   -- and the tracked bars' home goes back to its planned place
	L.Switch(true)
	local now = Now(Furnish(step, opts.pieces ~= false))
	-- (The rows as the layout being written keeps them, not as the one before it did.)
	now.column.menu.stands, now.bagsRow.stands = nil, nil
	if opts.bags ~= nil then L.WithBags(now, opts.bags) end
	if opts.drawer ~= nil then
		now.drawer = opts.drawer and T.db.arrange and true or false
		now.tucked = now.drawer
	end
	-- Text sizes are only applied for a new size or a fresh layout, so a
	-- repeat setup keeps the sizes the player picked since.
	if not again or ns.char.dressed ~= now.size then
		now.wear = L.WEAR[now.size]
		Wear(now.wear)
		ns.char.dressed = now.size
	end
	-- The meter shows always, a piece of every layout; the minimal layout shows it only in a fight (Console.ROLE's
	-- `combat`). Written for a fresh layout or a new one, so a choice made in Edit Mode since stands. Bars 2 and 3
	-- show always: the minimal layout fades them instead (`reveal`), and its bars are written so every time, as the
	-- layout once hid them out of fights.
	local role = Console.ROLE[now.style]
	if not again or (ns.char.styled or Console.STYLE) ~= now.style then
		local fights = role and role.combat
		now.shows = fights and Enum.DamageMeterVisibility.InCombat or Enum.DamageMeterVisibility.Always
		now.barsShow = Enum.ActionBarVisibleSetting.Always
		ns.char.styled = now.style
	end
	if role and role.reveal then now.barsShow = Enum.ActionBarVisibleSetting.Always end
	local g = Console.Build(now)
	ns.char.placed, ns.char.written = Write(layout, g, now, again)
	ns.char.drop = g.floor - ((g.xp or 0) + (now.under or 0))
	-- The game's own unit frames stand where a layout by role put them: a classic layout gives them back (GameFrame).
	ns.char.roleFrames = g.role ~= nil or nil
	Visibility(layout, not again)
	ns.char.built = Signature(now)
	Shy.HUD.EdgeLaid(L.Laid)   -- (laid round the edges' stacks as they are now)
	ns.char.settle = true
	ns.char.shape, ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil, nil
	-- Coming from another Edit Mode layout: save leaving while its HUD table is still active; TakeIn and Recall run
	-- after Activate below once Editor.Follow has switched core.db.hud to ShyUI's table.
	if not opts.fit and not again and saveLeaving then L.KeepPlaces(leaving) end
	-- The menu's drawer goes back to its default (tucked) for the layout being written; not while setup's picks
	-- go on live (or are kept), where it stays as the player left it (pinned out stays out).
	if Shy.Drawer and not (opts.live or opts.keep) then
		if ns.Drawers and ns.Drawers.Menu then ns.Drawers.Menu() end   -- (made on first need: its pin is dropped too)
		Shy.Drawer.Reset("menu", "tucked")
	end

	if not opts.live then Shy.HUD.WroteEditMode() end   -- (live, Activate says it)
	if mine then
		saved[mine] = layout
		Shy.HUD.SaveLayouts(info)
		Forget()
		if opts.live then Activate(presets + mine) elseif not again then Shy.HUD.SetActiveLayout(presets + mine) end
	else
		table.insert(saved, index - presets, layout)
		Shy.HUD.SaveLayouts(info)
		local function Add() C_EditMode.OnLayoutAdded(index, true, false) end
		if opts.live then Activate(index, Add) else Add() end
	end
	Forget()
	if not opts.fit and not again then
		ns.Arrange.TakeIn()
		local recalled
		if leaving and leaving == coming then
			if type(ns.char.kept) == "table" then ns.char.kept[coming] = nil end
		elseif not opts.live then
			recalled = L.Recall(coming)
		end
		if not recalled then Shy:Fire("SHY_HUD_PLACES") end
	end
	C_Timer.After(0, TellRole)   -- another layout by role over the one in use switches no layout
	if opts.live then
		-- Unfold collapsed panels during live preview so the player sees the full layout.
		if not opts.fit then L.Meta.Unfold() end
		-- Measured before it moved, as a setup's reload would; taken as it stands once it has.
		ShowBars()
		L.LayNow("layout preview")
		C_Timer.After(L.WAIT.settle, function() L.Settle(true) end)
		return true
	end
	-- Addons can't call C_UI.Reload on this client; Shy.Reload shows a button the player clicks.
	Shy.Reload(opts.words or "Your layout is saved. Reload to apply it.")
	return true
end

-- The plate alone: the cooldown manager as ours under your character (your cooldowns, your health and power, the cast
-- bar's and swing timer's row, the stance bar and what stands over it), the rest of your screen exactly as you have it.
-- Written into a copy of the layout in use (or ours, while it holds the plate already): only the plate's pieces, as a
-- setup writes them (PLACES' `plate`), the rows as their settings have them (Visibility). ns.char.plate says so; the
-- console, set up after, takes it over. live: applied now, what stood kept for putting back (Hold, L.Unpreview), and
-- Finish's reload keeps it; else a reload is asked for. preset: copied from the game's own layout instead (UsePreset),
-- the console's too, and back still goes where it went. Returns true, or false and why.
function L.PlateUp(opts)
	opts = opts or {}
	if InCombatLockdown() then return false, "combat" end
	if L.IsActive() and not opts.preset then return true end   -- (the console's plate is the plate already)
	if opts.live then
		local ok, why = L.CanSetUp()
		if not ok then return false, why end
		Hold()
	end
	local leaving = L.Key()
	Forget()
	local info = C_EditMode.GetLayouts()
	local saved, presets, active = info.layouts, Presets(), info.activeLayout
	local mine = Mine(saved)
	local again = not opts.preset and mine ~= nil and active == presets + mine and ns.char.plate == true
	local layout, index
	if again then
		layout = saved[mine]
	else
		-- (Over an old console's layout left over, from the game's own: what stands in it isn't yours.)
		if opts.preset then
			active = opts.preset + 1
		elseif L.Leftover() then
			active = C_EditMode.GetEditModeDefaultLayout() + 1
		end
		local source = active <= presets and EditModePresetLayoutManager:GetCopyOfPresetLayouts()[active]
			or saved[active - presets]
		if not source then return false, "none" end
		if not mine then
			index = NewIndex(saved)
			if not index then return false, "full" end
		end
		layout = {
			layoutName = L.Pad() and L.PAD_NAME or L.NAME, layoutType = Character, interfaceStyle = source.interfaceStyle,
			systems = Shy.CopyTable(source.systems),
		}
		-- (Back goes to the layout it was copied from; over the starter, to what stood before it.)
		if not (opts.preset or (ns.char.starter and mine and active == presets + mine)) then
			ns.char.previous = active <= presets and { preset = active } or { name = source.layoutName, type = source.layoutType }
		end
		ns.char.loose = {}
	end
	ns.char.plate, ns.char.starter = true, nil
	if not again then ns.char.preset = opts.preset end
	L.Switch(true)
	local now = Now(false)
	local g = Console.Build(now)
	ns.char.placed, ns.char.written = Write(layout, g, now, again, nil, true)
	-- (Written whole as this release lays it: current, with no update waiting.)
	ns.char.shape, ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil, nil
	Visibility(layout, not again)
	-- (A game layout picked goes on now as well, the same index as the console's it replaces: Activate. It isn't
	-- tried, nothing is kept to put back, and the reload is still asked for.)
	local apply = opts.live or opts.preset
	if not apply then Shy.HUD.WroteEditMode() end
	if mine then
		saved[mine] = layout
		Shy.HUD.SaveLayouts(info)
		Forget()
		if apply then Activate(presets + mine) elseif not again then Shy.HUD.SetActiveLayout(presets + mine) end
	else
		table.insert(saved, index - presets, layout)
		Shy.HUD.SaveLayouts(info)
		local function Add() C_EditMode.OnLayoutAdded(index, true, false) end
		if apply then Activate(index, Add) else Add() end
	end
	if opts.preset and not opts.live then owed = nil end   -- (its reload is asked below, in its own words)
	Forget()
	-- (A game layout picked under the plate: your places in it come back, as they do going to it alone. It shares its
	-- table of places with the layout left, so that one's docks and sizes are cleared first.)
	if opts.preset then
		local coming = "game:" .. (opts.preset + 1)
		L.Move(leaving, coming, leaving ~= coming)
		if ns.Bars then ns.Bars.Game() end
	end
	T:Apply()
	if opts.live then return true end
	Shy.Reload(opts.words or "Your cooldown manager is set. Reload to see it.")
	return true
end

-- The plate alone let go: what stood before it. Tried live in setup (L.Previewing): put back whole, as any live pick
-- is. Else the layout before it is in use again, and a reload is asked for. The console's plate isn't this one's.
function L.PlateDown(opts)
	opts = opts or {}
	if not (ns.char and ns.char.plate) or L.IsActive() then return false end
	if InCombatLockdown() then return false, "combat" end
	if L.Previewing() then
		L.Unpreview()
		return true
	end
	local info = C_EditMode.GetLayouts()
	local was, target = ns.char.previous, nil
	if was and was.preset then
		target = was.preset
	elseif was then
		for i, layout in ipairs(info.layouts) do
			if layout.layoutName == was.name and layout.layoutType == was.type then target = Presets() + i end
		end
	end
	target = target or C_EditMode.GetEditModeDefaultLayout() + 1
	ns.char.plate, ns.char.preset, ns.char.placed, ns.char.written = nil, nil, {}, nil
	if opts.live then Activate(target) else
		Shy.HUD.WroteEditMode()
		Shy.HUD.SetActiveLayout(target)
	end
	Forget()
	T:Apply()
	if not opts.live then Shy.Reload("Your cooldown manager is the game's again. Reload to finish.") end
	return true
end

-- The bars' switches a setup with `opts` leaves (as SetUp's Furnish works them out): the step's while
-- growing, or every bar, or every bar on a first setup; else as they are.
local function Wanted(opts)
	local on = L.Toggles()
	local grow = opts.grow
	if grow == nil then grow = ns.char.grow end
	local step = L.StepOf(opts.step) and opts.step or (grow and L.GrowStep()) or (opts.grow == false and #L.STEPS) or nil
	for _, def in ipairs(TOGGLED) do
		if step then
			on[def.toggle] = L.StepOf(step)[def.key] and true or false
		elseif not ns.char.furnished then
			on[def.toggle] = true
		end
	end
	return on
end

-- Has the game the bars switched as wanted? (Its switches come back from the server a moment after they're set.)
local function Switched(want)
	for _, def in ipairs(TOGGLED) do
		if Shy.Bars.On("bar" .. def.bar) ~= (want[def.toggle] and true or false) then return false end
	end
	return true
end

-- A live pick, in the order a setup's reload brings things: the bars switched on first (and what the
-- caller switched on just before: settle), then, once the game has them up, the layout written and applied
-- (SetUp's live way), so it is measured with them there. A newer pick drops one still waiting; done runs
-- once it is laid out. Shy.Bars gives up waiting on the game after a while and shows the bars anyway.
-- With our bars (Shy.Bars.Provided) they are laid as they're switched, so the layout goes on in that same frame:
-- the screen never draws the new bars in the old layout's places.
local WEAR_WAIT = 0.1
function L.Wear(size, style, opts, done)
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() then return false, "gamepad" end
	local ok, why = L.CanSetUp()
	if not ok then return false, why end
	Hold()
	-- (opts.picked: a layout picked in place of what stood. Its gryphons off, once what stood is held.)
	if opts.picked then ns.GryphonsOff(style) end
	L.TakeSwing()
	local token = {}
	wearing = token
	local want, settle = Wanted(opts), opts.settle
	if not Switched(want) then
		KeepBars()
		settle = true
	end
	local function Go()
		if wearing ~= token or InCombatLockdown() then return end
		wearing = nil
		L.SetUp(size, style, { grow = opts.grow, step = opts.step, pieces = false, live = true, fit = opts.fit, design = opts.design })
		if done then done() end
	end
	local set = {}
	for _, def in ipairs(TOGGLED) do set["bar" .. def.bar] = want[def.toggle] and true or false end
	Shy.Bars.Want(set, { by = "console", done = function()
		if settle and not Shy.Bars.Provided() then C_Timer.After(WEAR_WAIT, Go) else Go() end
	end })
	return true
end

-- The layout you had before the console: its index among Edit Mode's. Deleted since: the game's default.
local function Previous()
	local info = C_EditMode.GetLayouts()
	local was, target = ns.char.previous, nil
	if was and was.preset then
		target = was.preset
	elseif was then
		for i, layout in ipairs(info.layouts) do
			if layout.layoutName == was.name and layout.layoutType == was.type then target = Presets() + i end
		end
	end
	return target or C_EditMode.GetEditModeDefaultLayout() + 1
end

-- Switch back to the previous layout. Ours stays in Edit Mode's list.
function L.GoBack()
	if InCombatLockdown() then return false, "combat" end
	if not (L.IsActive() or L.Started()) then return false, "elsewhere" end
	local target = Previous()
	local leaving, coming = L.Key(), L.KeyAt(target)
	Shy.HUD.WroteEditMode()
	Shy.HUD.SetActiveLayout(target)
	Forget()
	L.Move(leaving, coming)
	Shy.Reload("You're back on your old layout. Reload to finish.")
	return true
end

-- Our layout in use again, as it was before something else was put on (the game puts its Modern layout on as its
-- gamepad mode turns off): the console, or the plate alone. A reload is asked for.
-- opts.live: applied now with no reload, in either mode (Pad.lua, as the gamepad mode turns).
function L.Return(opts)
	local live = opts and opts.live
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() and not live then return false, "gamepad" end
	local info = C_EditMode.GetLayouts()
	local mine = Mine(info.layouts)
	if not mine then return false, "none" end
	local leaving = L.Key()
	if live then Activate(Presets() + mine) else
		Shy.HUD.WroteEditMode()
		Shy.HUD.SetActiveLayout(Presets() + mine)
	end
	Forget()
	L.Move(leaving, L.Key())
	T:Apply()
	if not live then Shy.Reload("Your layout is back. Reload to finish.") end
	return true
end

-- Whether our layout for keys and mouse was in use as you went into gamepad mode, or is to come back to as you leave it:
-- the console, or the plate alone, by that mode's record.
function L.KeysOurs()
	local char = ns.char
	if not char then return false end
	local keys = (char.side or "keys") == "keys" and char or L.Away()
	return keys.plate == true or keys.built ~= nil
end

-- The game's own Modern or Classic layout in use (`preset`: Enum.EditModePresetLayouts), in your theme as everything
-- else of ours stays. Ours stays in Edit Mode's list, and the layout you had before setup stays noted. Our cooldown
-- manager in use stays too: the game's layout is copied and the plate alone written into it (PlateUp).
local GAME_WORDS = "You're on the game's own layout. Reload to finish."
function L.UsePreset(preset)
	if InCombatLockdown() then return false, "combat" end
	if L.Plated() then return L.PlateUp({ preset = preset, words = GAME_WORDS }) end
	local leaving = L.Key()
	Shy.HUD.WroteEditMode()
	Shy.HUD.SetActiveLayout(preset + 1)
	Forget()
	L.Move(leaving, L.KeyAt(preset + 1))
	if ns.Bars then ns.Bars.Game() end
	Shy.Reload(GAME_WORDS)
	return true
end
-- The game's own layout tried live, as a console is: `preset` (Enum.EditModePresetLayouts), or nil for the one you
-- had before the console (GoBack's). On the screen at once, what stood before the first live pick held to put back
-- (L.Unpreview); L.Keep keeps it, and the reload owed settles it. A console being tried is let go of first.
-- Our cooldown manager in use stays, over a copy of the game's layout (PlateUp). Returns true, or false and why.
function L.TryGame(preset)
	if InCombatLockdown() then return false, "combat" end
	local target = not preset and Previous() or nil
	if L.Previewing() then L.Unpreview() end
	if preset and L.Plated() then return L.PlateUp({ preset = preset, live = true }) end
	Hold()
	local leaving = L.Key()
	Activate(target or preset + 1)
	Forget()
	L.Move(leaving, L.KeyAt(target or preset + 1))
	-- (Our bars where the game's layout lays its own, now it has laid them.)
	if ns.Bars then ns.Bars.Game() end
	T:Apply()
	return true
end

-- Whether the game's preset `preset` is the layout in use, or our cooldown manager over a copy of it.
function L.OnPreset(preset)
	local info = Layouts()
	if info == nil then return false end
	if info.activeLayout == preset + 1 then return true end
	return ns.char ~= nil and ns.char.preset == preset and L.Plated()
end

-- The game's own layout `preset` as it ships, read for a picture of it (Preview.lua). Nothing is written.
--   L.Shipped(preset) -> layout, or nil while the game's layouts can't be read
--   L.ShippedAt(layout, frame) -> anchorInfo, entry   where it anchors one of the game's frames; nil: it has no place
--   L.ShippedSize(entry) -> wide, tall                 a bar by its icons, rows and size, chat by its size settings;
--                                                      nil: the layout doesn't say (the frame's own size stands)
function L.Shipped(preset)
	for _, layout in ipairs(Kept.ShippedPresets() or Kept.NONE) do
		if layout.layoutIndex == preset then return layout end
	end
	return nil
end
function L.ShippedAt(layout, frame)
	local system = frame.system
	if system == nil or issecretvalue(system) then return nil end
	local entry = Find(layout, system, frame.systemIndex)
	if not (entry and entry.anchorInfo) then return nil end
	return entry.anchorInfo, entry
end
function L.ShippedSize(entry)
	if entry.system == Enum.EditModeSystem.ChatFrame then
		local S = Enum.EditModeChatFrameSetting
		local wide = (Value(entry, S.WidthHundreds) or 0) * 100 + (Value(entry, S.WidthTensAndOnes) or 0)
		local tall = (Value(entry, S.HeightHundreds) or 0) * 100 + (Value(entry, S.HeightTensAndOnes) or 0)
		if wide > 0 and tall > 0 then return wide, tall end
		return nil
	end
	if entry.system ~= Enum.EditModeSystem.ActionBar then return nil end
	local A = Enum.EditModeActionBarSetting
	local icons, rows, size = Value(entry, A.NumIcons), Value(entry, A.NumRows), Value(entry, A.IconSize)
	if not (icons and rows and size) then return nil end
	local slider = Slider(Enum.EditModeSystem.ActionBar, A.IconSize)
	local k = (slider.ConvertValue and slider:ConvertValue(size, true) or size) / 100
	local gap = Value(entry, A.IconPadding) or Console.SPACING
	local across = math.ceil(icons / rows)
	local long = (across * Console.BUTTON + (across - 1) * gap) * k
	local short = (rows * Console.BUTTON + (rows - 1) * gap) * k
	if Value(entry, A.Orientation) == Enum.ActionBarOrientation.Vertical then return short, long end
	return long, short
end

-- Out of the game's lists for good (Shy.Leave): the layout you had before is in use again and ours is deleted.
-- The bars a setup switched on are as they were, and the cooldown manager and your health and power under your
-- character as the game ships them. Your layout and size picks stay, for a setup later.
-- Whether the layout in use hides the game's gryphons (its Edit Mode setting on them). The game's presets never do.
function L.CapsHidden()
	local info = Layouts()
	local presets = Presets()
	local layout = info and info.activeLayout and info.activeLayout > presets and info.layouts[info.activeLayout - presets]
	if not layout then return false end
	local cap = Find(layout, Enum.EditModeSystem.MainActionBarEndCap, Enum.EditModeMainActionBarEndCapSystemIndices.EndCapLeft)
	return cap ~= nil and Value(cap, Enum.EditModeMainActionBarEndCapSetting.Hidden) == 1
end

function L.Leave()
	if InCombatLockdown() then return false, "combat" end
	left = true
	Forget()
	local info = C_EditMode.GetLayouts()
	local presets, mine = Presets(), Mine(info.layouts)
	if mine then
		local target = info.activeLayout
		if target == presets + mine then
			local was = ns.char.previous
			target = nil
			if was and was.preset then
				target = was.preset
			elseif was then
				for i, layout in ipairs(info.layouts) do
					if i ~= mine and layout.layoutName == was.name and layout.layoutType == was.type then target = presets + i end
				end
			end
			target = target or C_EditMode.GetEditModeDefaultLayout() + 1
		end
		table.remove(info.layouts, mine)
		if target > presets + mine then target = target - 1 end
		info.activeLayout = target
		Shy.HUD.SaveLayouts(info)
		C_EditMode.OnLayoutDeleted(presets + mine)
		Activate(target)
	end
	local bars = ns.char.barsWas
	if bars then Shy.Bars.Want(Shy.Bars.FromSwitches(bars), { by = "console" }) end
	ns.char.barsWas, ns.char.furnished, ns.char.previous = nil, nil, nil
	-- (The plate went with the layout: its record and what it wrote go too.)
	ns.char.plate, ns.char.preset, ns.char.starter, ns.char.placed, ns.char.written = nil, nil, nil, {}, nil
	-- Bars of ours as they were before the console took them: off again asks for ShyBars' own reload.
	if ns.Bars then ns.Bars.Give() end
	for _, cvar in ipairs({ K.VIEWER_CVAR, K.DISPLAY_CVAR }) do
		local ships = C_CVar.GetCVarDefault(cvar)
		if ships ~= nil and C_CVar.GetCVar(cvar) ~= ships then C_CVar.SetCVar(cvar, ships) end
	end
	return true
end

-- Layout updates
--
-- A release can move what a setup writes into the layout (where the game's own unit frames, the group or the bars
-- stand). L.SHAPE is the arrangement's version: raised with such a change, a console set up before is offered the
-- new places (Update.lua). Only systems as the last setup left them move (Untouched); what the player moved or
-- changed in Edit Mode stays theirs, and so do the pieces of ours they moved (those follow their homes live). The
-- layout as it was is kept, so the update can be put back in one press (L.UndoUpdate).
-- 3: the pet bar is the console's own, in a deck under the main housing (the classic layouts stand that much
-- higher); the experience bar is the main housing's width.
-- 4: the essential cooldowns stand in one row, however many (GEMS). Over the game's own layout too.
-- 5: each bottom bar is docked on the bar in the row under it (Row), so the lowest carries the others when you drag it.
-- 6: the console stands on bars of ours (Bars.lua): laid and homed by its plan, each row docked under the one over it;
-- the game's bars rest in the layout as they were.
-- 7: on the gamepad the experience bars hang under the class buttons under the gamepad's bars, not through them.
-- The gamepad's screen is never offered an update: it is brought current as it comes up (L.PadCurrent).
L.SHAPE = 7

-- The console's bars wait to become ours: a console on the game's bars from before L.SINCE.bars, ShyBars there.
function L.BarsWaiting()
	return ns.Bars ~= nil and not ns.char.plate and (ns.char.shape or 0) < L.SINCE.bars and not L.OurBars()
		and C_AddOns.DoesAddOnExist(ns.Bars.NAME)
end

-- Our layout in use, and its index in the saved list: nil while the console isn't in use. fresh: a copy of its own,
-- to be written (else the family's, only read).
local function InUse(fresh)
	local info = fresh and C_EditMode.GetLayouts() or Layouts()
	local mine = Mine(info.layouts)
	if not (mine and info.activeLayout == Presets() + mine and not ns.char.starter) then return nil end
	return info, mine
end

-- How many systems stand or are set otherwise in `b` than in `a` (two copies of a layout).
local function Moved(a, b)
	local count = 0
	for i, was in ipairs(a.systems) do
		local now, differs = b.systems[i], false
		local p, q = was.anchorInfo or {}, now.anchorInfo or {}
		if p.point ~= q.point or p.relativePoint ~= q.relativePoint or (p.relativeTo or "UIParent") ~= (q.relativeTo or "UIParent")
			or abs((p.offsetX or 0) - (q.offsetX or 0)) >= Console.HAIR
			or abs((p.offsetY or 0) - (q.offsetY or 0)) >= Console.HAIR then
			differs = true
		end
		for _, entry in ipairs(now.settings) do
			local before = Value(was, entry.setting)
			if before == nil or (type(before) == "number" and abs(before - entry.value) >= Console.HAIR) then differs = true end
		end
		if differs then count = count + 1 end
	end
	return count
end

-- The layout as an update would write it, and how many of its systems would move. nil while neither the console nor
-- our cooldown manager alone (ns.char.plate: only its own pieces) is in use.
local function Updated(fresh)
	local info, mine = InUse(fresh)
	if not info then return nil end
	local layout = info.layouts[mine]
	local now = Now()
	now.column.menu.stands, now.bagsRow.stands = nil, nil
	local g = Console.Build(now)
	local copy = Shy.CopyTable(layout)
	local placed, written = Write(copy, g, now, true, true, ns.char.plate == true)
	return Moved(layout, copy), info, mine, copy, placed, written, g.floor - ((g.xp or 0) + (now.under or 0))
end

-- An update's places written into the layout and the character's record: what it left alone keeps its record from
-- the setup, still the player's own to L.Custom.
local function Commit(info, mine, copy, placed, written)
	local kept, set = Shy.CopyTable(ns.char.placed or {}), Shy.CopyTable(ns.char.written or {})
	for key, at in pairs(placed) do kept[key] = at end
	for key, values in pairs(written) do set[key] = values end
	ns.char.placed, ns.char.written = kept, set
	info.layouts[mine] = copy
	Shy.HUD.SaveLayouts(info)
	Forget()
end

-- Does this character's console (or our cooldown manager alone) wait for an update it hasn't skipped? The number of
-- systems it would move: 0 when it is current (an update that moves nothing marks it so), nil while neither is in use.
function L.UpdateWaiting()
	-- (The gamepad's screen brings itself current as it comes up: L.PadCurrent.)
	if L.Pad() then return nil end
	if not ((ns.char.built and L.IsActive()) or L.Plated()) then return nil end
	-- (The game's own layout, the plate alone over it: nothing of a console's to update.)
	if L.OnGame() then return nil end
	if (ns.char.shape or 0) >= L.SHAPE or (ns.char.skipped or 0) >= L.SHAPE then return 0 end
	local moved = Updated()
	-- (The bars count as one: they move onto ours together.)
	if moved and L.BarsWaiting() then moved = moved + 1 end
	if moved == 0 then ns.char.shape = L.SHAPE end
	return moved
end

-- Writes the update: the untouched systems in their new places, the rest left as they are. Ends in the reload panel
-- when anything moved.
function L.Update()
	if InCombatLockdown() then return false, "combat" end
	if not ns.char or L.UpdateWaiting() == nil then return false, "elsewhere" end
	Forget()
	-- (Bars of ours first: the layout written next leaves the game's bars as they stand.)
	local bars = L.BarsWaiting() and ns.Bars.Take() or false
	local moved, info, mine, copy, placed, written, drop = Updated(true)
	if not moved then return false, "elsewhere" end
	if bars then
		moved = moved + 1
		ns.Arrange.Soon("bars")
	end
	if moved > 0 then
		local layout = info.layouts[mine]
		ns.char.undo = { systems = Shy.CopyTable(layout.systems), placed = ns.char.placed, written = ns.char.written,
			shape = ns.char.shape, settle = ns.char.settle, drop = ns.char.drop, bars = bars or nil }
		-- (A console that fit the screen as set up is measured again after the reload, as a setup's is.)
		if not ns.char.plate and not L.IsStale() then ns.char.settle = true end
		Commit(info, mine, copy, placed, written)
		ns.char.drop = drop
		ns.char.updated = true
	end
	ns.char.shape, ns.char.skipped = L.SHAPE, nil
	if moved > 0 then Shy.Reload("Your layout is updated. Reload to finish.") end
	return true, moved
end

-- The gamepad's screen brought to this release's shape where it stands, live and with nothing asked, as it comes
-- up: the game's reload into gamepad mode is the only one. What you moved in Edit Mode stays yours (Updated keeps
-- it). Idempotent: a current screen writes nothing. -> how many pieces moved.
function L.PadCurrent()
	if not (ns.char and L.Pad() and L.Plated()) or InCombatLockdown() then return 0 end
	if (ns.char.shape or 0) >= L.SHAPE then return 0 end
	Forget()
	local moved, info, mine, copy, placed, written = Updated(true)
	if not moved then return 0 end
	if moved > 0 then
		Commit(info, mine, copy, placed, written)
		Activate(Presets() + mine)
		T:Apply()
	end
	ns.char.shape, ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil, nil
	return moved
end

-- Not asked for this update again (a later one is).
function L.SkipUpdate()
	ns.char.skipped = L.SHAPE
end

-- Puts the layout back as it was before the update, and asks for this update no more.
function L.UndoUpdate()
	if InCombatLockdown() then return false, "combat" end
	local undo = ns.char.undo
	if not undo then return false, "undone" end
	Forget()
	local info, mine = InUse()
	if not info then return false, "elsewhere" end
	info.layouts[mine].systems = undo.systems
	ns.char.placed, ns.char.written, ns.char.shape, ns.char.settle = undo.placed, undo.written, undo.shape, undo.settle
	ns.char.drop = undo.drop
	ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil
	Shy.HUD.SaveLayouts(info)
	Forget()
	-- (The bars it made ours go back as they were: ShyBars off asks for its own reload, the one asked for below.)
	if undo.bars and ns.Bars then ns.Bars.Give() end
	Shy.Reload("Your layout is back as it was. A quick reload settles your bars.")
	return true
end

local WHY = {
	combat = "you're in combat. Try again after combat.",
	full = "this character has no free Edit Mode layout slots. Delete a layout in Edit Mode, then set up again.",
	none = "couldn't read your current layout. Open and close Edit Mode once, then try again.",
	elsewhere = "you aren't on one of our layouts, so there is nothing to go back from.",
	undone = "there's no layout update to put back.",
	gamepad = "our layouts are for keys and mouse. On a gamepad, pick where your frames stand in /shy screen.",
	keys = "that is for Gamepad UI. Turn it on in the game's options first.",
}

function L.Report(ok, why)
	if not ok then T:Print(WHY[why]) end
	return ok
end

-- SetUp's checks without writing anything; returns the same reasons.
function L.CanSetUp()
	if InCombatLockdown() then return false, "combat" end
	local info = C_EditMode.GetLayouts()
	local saved, presets, active = info.layouts, Presets(), info.activeLayout
	local mine = Mine(saved)
	if mine ~= nil and active == presets + mine then return true end
	local source = active <= presets and EditModePresetLayoutManager:GetCopyOfPresetLayouts()[active]
		or saved[active - presets]
	if not source then return false, "none" end
	if not mine and not NewIndex(saved) then return false, "full" end
	return true
end

-- A reason as a capitalised sentence (WHY's lines start lower case for chat).
function L.Words(why)
	return (WHY[why]:gsub("^%l", string.upper))
end

-- For other addons: is the console's layout the one in use (ShySkin hides the gryphons' highlights then).
-- Bars switched on or off by another part (your keys, laid out or put back: SHY_BARS switched by someone else): the console's layout
-- in use is fitted again round them at once, each bar in its place and its housing (a side bar the layout had none of
-- would stand where the game puts it, bare, over what stands there). Every bar while your keys want them; else the
-- bars as the game has them now. Not while setup is open (its Finish writes the layout with them), nor in a fight:
-- after it.
-- A side bar on that the layout gave no rack (you had it off, no flank to pull out) comes out in plain view in its
-- rack, never tucked in a drawer you didn't ask for (its pin: side.left / side.right).
local barsOwed
-- The bars a layout fitted again keeps: every bar while your keys want them, else the bars as the game has them now.
function L.BarsNow()
	if Shy.Keys and Shy.Keys.Wanted and Shy.Keys.Wanted() then return L.KEYED end
	local on = L.Toggles()
	return { bar2 = on[1] and true or false, bar3 = on[2] and true or false, right = on[3] and true or false,
		left = on[4] and true or false }
end
-- The side bars on now that the layout in use didn't place: by side key ("right", "left").
local function Unplaced()
	local right, left = RackBars()
	local out = {}
	-- (Bars of ours: placed where the plan has a rack for them.)
	local rack = L.OurBars() and L.Plan().rack or nil
	for key, index in pairs({ right = right, left = left }) do
		if index then
			local placed
			if rack then placed = rack[key] else placed = L.InPlace(Enum.EditModeSystem.ActionBar, index) end
			if not placed then out[#out + 1] = key end
		end
	end
	return out
end
local function BarsSwitched()
	if not L.IsActive() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return end
	if InCombatLockdown() then
		barsOwed = true
		return
	end
	barsOwed = nil
	-- (A layout being worn lays itself out round the bars it switched, these with them: worn again now, the one
	-- picked would be dropped for the one before. One that stands as laid out, every side bar in its place, has
	-- nothing to fit: a layout let go of with your keys put back as they were.)
	if wearing then return end
	local unplaced = Unplaced()
	if #unplaced == 0 and not L.IsStale() then return end
	for _, key in ipairs(unplaced) do Shy.Settings.Change("Dock", "side." .. key, true) end
	L.Wear(L.Size(), L.Style(), { step = L.BarsNow() })
end
Shy:On("SHY_BARS", function(what)
	local by = what.switched
	if not by then return end
	for name in pairs(by) do
		if name ~= "console" then return BarsSwitched() end
	end
end)
local barsFight = CreateFrame("Frame")
barsFight:RegisterEvent("PLAYER_REGEN_ENABLED")
barsFight:RegisterEvent("PLAYER_ENTERING_WORLD")
barsFight:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if barsOwed then BarsSwitched() end
		if barsFight.map then L.FitMap() end
		if barsFight.under then L.FitUnder() end
		return
	end
	-- (Logged in with your keys laid out and a side bar the layout never placed: fitted once, a moment on, once the
	-- game's bars and its layouts are in.)
	C_Timer.After(L.LOGIN_LOOK, function()
		if Shy.Keys and Shy.Keys.Wanted and Shy.Keys.Wanted() and L.IsActive() and #Unplaced() > 0 then BarsSwitched() end
		L.FitMap()   -- (the map sized or dressed otherwise while the bars couldn't follow)
	end)
end)

-- The map between your bars (a layout's map = "mid") let go of at another size: the layout is fitted again round it
-- at once, the bars closing in on it or making room, as round bars switched on. Only while it is still in the
-- layout's place: a map you put somewhere of your own leaves the bars be. Not while setup is open (its Finish writes
-- the layout round the map as it stands), nor in a fight: after it. A layout you were trying stays one you can go
-- back from; else what is on the screen is kept.
-- What stands under your action bars changed (your XP bar, ShyPanel's bar under it or its two bars): the layout is
-- fitted round it at once, as round the map. After a fight, and once setup or Edit Mode is done.
-- A piece in hand: fitted once it is let go (a bar lifted off an edge's stack leaves it while in hand, and its drop in
-- the open changes no stack).
function L.FitUnder()
	if not L.IsActive() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return end
	if Shy.HUD.InHand() then
		barsFight.hand = true
		return
	end
	barsFight.hand = nil
	if InCombatLockdown() then
		barsFight.under = true
		return
	end
	barsFight.under = nil
	if not L.IsStale() then return end
	local trying = L.Previewing()
	L.Wear(L.Size(), L.Style(), { step = L.BarsNow(), fit = true }, function()
		if not trying then L.Keep() end
	end)
end

-- How far the console written for this character stands off the bars on the screen's "top" or "foot": the stack it
-- was laid out round (its signature's part of that name). The game's frames at home there move by only the rest
-- (Shy.HUD.EdgeLaid). 0 with no console of ours: nothing of the game's was laid round the stack.
function L.Laid(edge)
	local built = ns.char and ns.char.built
	if type(built) ~= "string" or not L.IsActive() then return 0 end
	return tonumber(built:match(" " .. edge .. "(%d+)")) or 0
end

function L.FitMap()
	if not L.IsActive() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return end
	local role = Console.ROLE[L.Style()]
	local map = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
	if not (role and role.map == "mid" and map) or ns.Placed(map) or Shy.HUD.InHand() then return end
	if InCombatLockdown() then
		barsFight.map = true
		return
	end
	barsFight.map = nil
	if not L.IsStale() then return end
	local trying = L.Previewing()
	L.Wear(L.Size(), L.Style(), { step = L.BarsNow(), fit = true }, function()
		if not trying then L.Keep() end
	end)
end
-- (A frame on: the handle has let go of it by then, and its size is kept.)
Shy:On("SHY_HUD_MOVED", function(box)
	if box and MinimapCluster and box == Shy.HUD.Adopted(MinimapCluster) then C_Timer.After(0, L.FitMap) end
	-- (A fit put off while a piece was in hand: the piece is down now.)
	if barsFight.hand and not Shy.HUD.InHand() then C_Timer.After(0, L.FitUnder) end
end)
-- (Another look gives the map's panel another rim, and so another width: once it is dressed.)
-- (Another color is no other rim: nothing to fit.)
L.mapWorn = {}
Shy:On("SHY_THEME", function()
	local worn, Theme = L.mapWorn, Shy.Theme
	local look, stamp = Theme.Look(), Theme.LookStamp()
	if worn.look == look and worn.stamp == stamp then return end
	worn.look, worn.stamp = look, stamp
	C_Timer.After(L.WAIT.settle, L.FitMap)
end)

function T:ConsoleActive()
	return L.IsActive()
end

-- The layout picked, for a setup carried to another character: nil while the console's layout isn't the one in use.
-- design: which of the layout's designs this character is on (Console.DESIGNS), 1 the first. Bus SHY_CONSOLE as it changes.
function T:Layout()
	if not L.IsActive() then return nil end
	local style = L.Style()
	return { style = style, size = L.Size(), grow = L.Grows(), design = Console.Rev(style) }
end

-- Where ShyPanel's info bars go in the layout in use (Console.Panel): "split" or "under"; nil while the console isn't
-- in use. On the gamepad's screen with our cooldown manager over its bars: "split", one under chat and one under the
-- damage meter across from it (Meter.lua), so the map's column stays the map's and the quests'.
function T:PanelPlace()
	if not L.IsActive() then return (L.Pad() and L.Plated()) and "split" or nil end
	return Console.Panel(L.Style())
end

-- Whether a layout fits this screen: false and why in the player's words ("unknown": not one of ours).
function T:LayoutFits(style)
	style = Console.Known(style)
	if not Console.STYLES[style] then return false, "unknown" end
	return Console.Fits(style, UIParent:GetWidth(), UIParent:GetHeight())
end

function T:LayoutName(style)
	return ns.Preview and ns.Preview.STYLES[Console.Known(style)] or nil
end

-- Set up as picked, from a click and out of a fight. It asks for the reload itself, in `words`.
function T:SetLayout(style, size, grow, words)
	style = Console.Known(style)
	if not Console.STYLES[style] then return false, "unknown" end
	return L.SetUp(Console.SIZES[size] and size or L.Size(), style, { grow = grow and true or false, words = words })
end

-- Back on the layout you had before the console's.
function T:LayoutBack()
	return L.GoBack()
end
