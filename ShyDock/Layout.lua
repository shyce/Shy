-- Plans the screen layout (bars, chat, damage meter, cooldowns, minimap) and saves it as an Edit Mode layout.
--
-- Setup copies the active layout, changes the copy, saves it through C_EditMode the way Edit Mode does (MakeNewLayout in
-- Blizzard_EditMode/Shared/EditModeManager.lua), and asks for a reload. Applying a layout from an addon without one
-- taints Edit Mode's manager, and the game could then block its bars in combat. Activate does that, for layouts you're
-- trying and for fitting the layout to the screen again.
--
-- - Never save or apply a layout in combat.
-- - There's one layout per character, and one more for gamepad mode. Running again rewrites it. The layout used before
--   is kept for GoBack.
-- - Picking a layout places everything in PLACES. After that, pieces without `ours` are left alone once you've moved them.
-- - Every size must be one its Edit Mode slider can reach.
--
-- Names used here:
--   cockpit, vessel   our cooldown manager: cooldowns, health and power, stances, cast bar (Cockpit.lua draws it)
--   plate             its background; "the plate alone" is the cooldown manager on a layout that isn't ours
--   gems, tiles       the essential cooldowns; the stances and utility cooldowns
--   blades            a rogue's combo points
--   flap, rib         the panel beside it for tracked bars, and the strip that joins them
--   bay, strip        ShyTip's ping and marker buttons, beside it
--   hand row          the row for your cast bar or swing timer
--   rack              a side bar's housing (Rack.lua)
--   loose             pieces you've taken out (ns.char.loose); the plan keeps no room for them. While another layout is
--                     on, ours are in ns.char.out (L.KeepOut)
--
-- The cooldown manager is planned at its original size, measured from the middle of its top edge. Its size setting
-- (T.db.cockpitScale) is applied afterwards, so changing it never needs a new layout.

local ADDON, ns = ...
local T = ns.T
local Console = ns.Console
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local L = {}
ns.Layout = L

L.NAME = Shy.Brand.FAMILY   -- our Edit Mode layout's name
L.WAS = Shy.Brand.OLD      -- its old name; renamed the next time we save it

-- Whether bars 2 to 8 are on, in the game's order.
L.SWITCH_IDS = { "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
function L.Toggles()
	if not Shy.Bars.Provided() then return { GetActionBarToggles() } end
	local out = {}
	for i, id in ipairs(L.SWITCH_IDS) do out[i] = Shy.Bars.On(id) and true or false end
	return out
end

-- True with ShyBars on: its bars are placed directly, not through the Edit Mode layout.
function L.OurBars()
	return ns.Bars ~= nil and ns.Bars.Ours()
end

local System = Enum.EditModeSystem
local Bar, BarSetting = Enum.EditModeActionBarSystemIndices, Enum.EditModeActionBarSetting
local Chat, Meter = Enum.EditModeChatFrameSetting, Enum.EditModeDamageMeterSetting
local Character = Enum.EditModeLayoutType.Character

L.OVER = 13                 -- least room kept over your unit frames for what ShyFrames adds on top (see Now)
local CLEAR = Console.SEAM  -- gap between the bars (or unit frames) and what sits on them
-- In a table because of Lua's 200-local limit.
--   SWING, SWING_STEP   how far above the cooldown manager the game's swing timers go, and the distance between them
--   EXTRA...            the extra ability button (L.Over)
--   LEAVE               the Leave Vehicle button's height
--   ..._NATURAL         sizes at 100%, for when the frame can't be measured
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
	PANELS_TALL = { one = 1066, two = 1110 },   -- the screen height for one or two info bars between the map and the game's side bars
	VIEWER_CVAR = "cooldownViewerEnabled",
	DISPLAY_CVAR = "nameplateShowSelf",
}
-- Rounding for slider values: to the nearest step, or to the step at or under the value.
L.STEP = { nearest = 0.5, under = 0.0001 }
L.MAP_UNREAD = 256          -- minimap width and height to assume while they can't be read
-- A bag bar at least `column` tall is standing upright. `pad` is its padding around a bag button.
L.BAG_BAR = { column = 80, pad = 8 }
-- Cooldown rows: icons per row, icon size (percent), and what the game takes off the padding setting
-- (GetAdditionalPaddingOffset).
L.VIEWER = { across = 8, size = 100, padOff = 4 }
L.CAST_SIZE = 100           -- cast bar size (percent)
-- Rounding the cooldown manager to whole pixels. The health and power bars are built from fifths. The `Least` values
-- are minimums in pixels.
L.GRID = { fifth = 5, fifthLeast = 2, pitchLeast = 8, bladesLeast = 4, squeezeLeast = 4 }
-- How far icons may shrink to fit their row. `share` is for buffs that share a row.
L.SQUEEZE = { tiles = 0.6, buffs = 0.6, share = 0.85, gems = 0.6 }
L.BUFF_PLACES = 3           -- room for this many tracked buffs until we've seen the row
-- ShyTip's four pings and eight markers. `rows` is tried in order. `columns` and `pingColumns` are by row count.
L.STRIP = { pings = 4, markers = 8, rows = { 3, 2 }, columns = { 12, 6, 4 }, pingColumns = { 4, 2, 4 } }
-- Seconds to wait before the login message, for bar switches to come back from the server, and for a layout to settle.
L.WAIT = { tell = 4, bars = { 0.3, 1 }, settle = 0.5 }
L.SINCE = { pet = 3, bars = 6 }   -- the L.SHAPE version that added each piece
L.AND_ONLY = 3              -- shorter lists are joined with "and", without commas
-- The cooldown manager's box. The essential cooldowns and combo points stick out of its top edge by half. The stances
-- and utility cooldowns stick out of its bottom edge by half.
local BOX_W = 300
local BOX_IN = 12                        -- from the box's side to its icons
local GEM, GEM_SIZE = 60, 30             -- essential cooldowns: size setting (percent), and the icon size it gives
local GEMS = 20                          -- essential cooldowns per row: the game's maximum, so they never wrap
local GEM_GAP = 4
local SLOT_PAD = 4                       -- padding around a group of icons
local BLADES_W, BLADES_H = 112, 14       -- must match DOCK in ShyRogue's Combo.lua
local DISPLAY, DISPLAY_W = 140, 280      -- health and power: width setting (percent), and the width it gives
local HEALTH, POWER = 15, 10             -- bar heights
-- Gap between the health and power bars. The game's setting can't go under 4, so Cockpit.lua moves the power bar up
-- after the game has placed it.
local BARS_GAP = 1
local TILE, TILE_SIZE = 80, 24           -- stances and utility cooldowns: size setting, and the icon size it gives
-- Tracked buffs: size settings (normal, and the slider's minimum), and the icon size at 100% (FitBuffs).
local BUFF, BUFF_SMALL, BUFF_BASE = 60, 50, 40
local BUFF_GAP = 2
local BAR = 220                          -- a tracked bar's width at 100%
local BAR_TEMPLATE = 30                  -- a tracked bar's height at 100%
local BAR_H = HEALTH                     -- the height we draw it at
local BAR_GAP = 2
K.BAR_PITCH = BAR_H + BAR_GAP
-- Gap between pieces inside the cooldown manager. CLEAR is for separate pieces.
local TIGHT = 2
local PAD_IN = 6                         -- the plate's padding around its rows
local RIB = 16                           -- width of the strip joining the tracked bars' panel
-- How much of the top and bottom rows sticks out of the plate.
local MOUNT = 0.5
-- Offsets down from the box's top edge.
local BAR_FRAME = 2                          -- must match the bar frame in ShySkin's Personal.lua
local SLOT_REACH = GEM_SIZE / 2 + SLOT_PAD
local BARS_TOP = SLOT_REACH + BAR_FRAME + TIGHT
local TILES_TOP = BARS_TOP + HEALTH + BARS_GAP + POWER + BAR_FRAME + TIGHT + SLOT_PAD
local EDGE_H = TILES_TOP + TILE_SIZE / 2     -- box height
-- Gap between the cooldowns and the cast bar's row under them. The plate's edge takes about 1 of it.
L.APART = 5
-- The sizes above, for other files.
L.UNITS = {
	BOX_W = BOX_W, BOX_IN = BOX_IN, GEM_SIZE = GEM_SIZE, GEM_GAP = GEM_GAP, SLOT_PAD = SLOT_PAD, SLOT_REACH = SLOT_REACH,
	DISPLAY_W = DISPLAY_W, HEALTH = HEALTH, POWER = POWER, BARS_GAP = BARS_GAP, BAR_FRAME = BAR_FRAME, TILE_SIZE = TILE_SIZE,
	BUFF_GAP = BUFF_GAP, BAR = BAR, BAR_H = BAR_H, BAR_TEMPLATE = BAR_TEMPLATE,
	CLEAR = CLEAR,
	BLADES_W = BLADES_W, BLADES_H = BLADES_H, TIGHT = TIGHT, RIB = RIB, PAD_IN = PAD_IN,
	MOUNT = MOUNT,
}
-- The cooldown manager's rows.
--   height    row height to use when nothing can be measured
--   set       we write the row's size ourselves, so always use `height`
--   items     the frame keeps room for hidden icons, so measure the shown ones instead
--   stead     a second frame to try when the first shows nothing
--   limit     icons per row
--   leftward  icons grow leftward from the right end
--   fit       icon size depends on how many there are (tracked buffs)
--   group     the Shy.HUD group that shows it in Edit Mode
local ROWS = {
	{ key = "cast", frame = "PlayerCastingBarFrame", height = 11, group = "cast" },
	{ key = "stances", frame = "StanceBar", stead = "PossessActionBar", height = TILE_SIZE, items = true, set = true, group = "special" },
	{ key = "utility", frame = "UtilityCooldownViewer", height = TILE_SIZE, items = true, viewer = "Utility", limit = 8, size = TILE, set = true,
		group = "screen" },
	{ key = "essential", frame = "EssentialCooldownViewer", height = GEM_SIZE, items = true, viewer = "Essential", limit = GEMS, size = GEM, gap = GEM_GAP, set = true,
		group = "screen" },
	{ key = "display", frame = "PersonalResourceDisplayFrame", height = HEALTH + BARS_GAP + POWER, core = true, set = true, group = "screen" },
	{ key = "buffs", frame = "BuffIconCooldownViewer", height = BUFF_BASE * BUFF / 100, items = true, viewer = "BuffIcon", size = BUFF,
		gap = BUFF_GAP, leftward = true, fit = true, set = true, group = "trackers" },
	-- Keep `height` at TILE_SIZE, or saved layouts would count as out of date. The bars are drawn at BAR_H.
	{ key = "bars", frame = "BuffBarCooldownViewer", height = TILE_SIZE, items = true, viewer = "BuffBar", bars = true,
		size = BAR_H / BAR_TEMPLATE * 100, gap = BAR_GAP, shownOnly = true, set = true, group = "trackers" },
}
L.ROWS = ROWS
-- The rows "Cooldowns in combat only" hides, by Edit Mode name.
local HIDES = { essential = "Essential", utility = "Utility" }
-- Every row of the game's cooldown manager by Edit Mode name, and the T.db setting for each. Turning one off saves
-- the row as hidden in our layout (Visibility).
local VIEWERS = { essential = "Essential", utility = "Utility", buffs = "BuffIcon", bars = "BuffBar" }
L.ROW_ON = { essential = "cooldowns", utility = "utility", buffs = "trackedBuffs", bars = "trackedBars" }
function L.RowOn(key) return T.db[L.ROW_ON[key]] ~= false end

-- Reusable tables, so L.Plan makes no garbage each time it runs. `spare` holds them by name. Without it, every call
-- gets new tables.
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
-- Puts the arguments in one shared list. Returns it and the count. The next call overwrites it.
function Into.Children(...)
	local list, n = Into.children, select("#", ...)
	for i = 1, n do list[i] = (select(i, ...)) end
	for i = #list, n + 1, -1 do list[i] = nil end
	return list, n
end

-- How many cooldowns you have for a row, for rows we haven't seen on screen yet. nil if the game can't say.
-- Uses C_CooldownViewer because reading the settings window's data from an addon causes taint.
-- Into.known holds the counts of the current frame (`at`: its GetTime()), because changing the layout plans many times in
-- one frame. A count of 0 isn't stored, since the game's data may not be loaded yet.
Into.known = { at = nil, counts = {} }
do
	local news = CreateFrame("Frame")
	for _, event in ipairs({ "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "COOLDOWN_VIEWER_DATA_LOADED",
		"COOLDOWN_VIEWER_TABLE_HOTFIXED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }) do
		news:RegisterEvent(event)
	end
	news:SetScript("OnEvent", function() Into.known.at = nil end)
end
local function Known(key)
	local known, at = Into.known, GetTime()
	if known.at ~= at then
		wipe(known.counts)
		known.at = at
	end
	if known.counts[key] then return known.counts[key] end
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
	if count > 0 then known.counts[key] = count end
	return count
end

-- Returns a row's left, bottom, right, top. With `items` it covers only the shown icons, and also returns how many.
-- nil: nothing shows. false: the position is a secret value.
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
					-- Selection is Edit Mode's outline, not an icon.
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

-- The icon size for tracked buffs: the smaller one if that makes them fit next to your cooldowns, or next to the bottom
-- row when combo points have the top. The game's row never wraps and keeps room for every tracked buff, shown or not.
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
		if now.tracked * size + (now.tracked - 1) * BUFF_GAP <= room then return icon end
	end
	return BUFF
end
local CORNER = Console.SEAM      -- gap from the screen's corners

-- Edit Mode settings

local function Slider(system, setting)
	return EditModeSettingDisplayInfoManager:GetSystemSettingDisplayInfoMap(system)[setting]
end

-- The narrowest the experience bar can be: its size slider's minimum.
function L.LeastStatusWidth()
	local slider = Slider(Enum.EditModeSystem.StatusTrackingBar, Enum.EditModeStatusTrackingBarSetting.Size)
	return MainStatusTrackingBarContainer:GetExpectedWidth() * slider.minValue / 100
end

-- The Background setting in percent. The damage meter's background uses it while our skin for it is off.
local function Strength()
	return floor(Shy.UI.GroundAlpha() * 100 + 0.5)
end

local function Range(system, setting, into)
	local slider = Slider(system, setting)
	into = into or {}
	into[1], into[2], into[3] = slider.minValue, slider.maxValue, slider.stepSize or 1
	return into
end

-- Rounds a value to a step of its slider and converts it to what the layout saves (ConvertValue: a step count for
-- percentages, an offset for sizes).
-- under: round down, for a size that has to fit inside something.
local function Stored(system, setting, value, under)
	local slider = Slider(system, setting)
	local step = slider.stepSize or 1
	value = max(slider.minValue, min(slider.maxValue, value))
	value = slider.minValue + floor((value - slider.minValue) / step + (under and L.STEP.under or L.STEP.nearest)) * step
	if slider.ConvertValue then return slider:ConvertValue(value) end
	return value   -- some settings are saved as shown (the cooldown rows' icon limit)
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

-- `coming` (here and below): what Furnish has just switched, which the game won't report until the reload.
-- A table { bar2, bar3, right, left, meter }; missing keys use what the game reports. false: use that for everything.
local function Coming(coming, key, now)
	if coming and coming[key] ~= nil then return coming[key] end
	return now
end

local function MeterOn(coming)
	local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_DamageMeter")
	return loaded and Coming(coming, "meter", C_CVar.GetCVarBool("damageMeterEnabled")) and true or false
end

-- The side bars: ID in Shy.Bars, Edit Mode index, and key in `coming`.
local SIDE_BARS = { { "bar4", Bar.RightBar1, "right" }, { "bar5", Bar.RightBar2, "left" } }

function L.SideShown(id)
	local bar = Shy.Bars.Get(id)
	return bar ~= nil and bar.frame ~= nil and bar:Shown() == true
end

-- Returns the Edit Mode index of the right side's bar and the left side's, nil for an empty side.
-- The game's bars fill the right side first. With ShyBars, bar 4 is always right and bar 5 always left.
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

-- The side bar's frame for a side (1 right, -1 left), or nil.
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

-- How much room ShyFrames' player and target frames need over the bars. 0 without ShyFrames, or once you've moved
-- both somewhere else.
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

-- The cooldown manager's size and the side its tracked bars are on. `now.vessel` overrides the saved ones, to preview
-- another choice.
L.SCALE_MIN, L.SCALE_MAX, L.SCALE_STEP = 0.75, 1.5, 0.05

function L.ClampScale(scale)
	scale = tonumber(scale) or 1
	scale = max(L.SCALE_MIN, min(L.SCALE_MAX, scale))
	scale = floor(scale / L.SCALE_STEP + 0.5) * L.SCALE_STEP
	return floor(scale * 100 + 0.5) / 100   -- removes floating point error, so saved scales compare equal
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

-- Whether the cast bar's row should be open: during a cast and briefly after it, in Edit Mode, and for a whole fight
-- when Swing.lua keeps the row open. live: leave out that last one, so true means the bar is on screen.
-- IsShown isn't enough: the game's cast bar stays shown while it fades out.
function L.Casting(live)
	local bar = _G.PlayerCastingBarFrame
	if not bar then return false end
	local box = Shy.HUD.Adopted(bar)
	if box and Shy.HUD.Sampling(box) then return true end
	if ns.Cockpit and ns.Cockpit.CastHeld and ns.Cockpit.CastHeld() then return true end
	if not live and ns.Swing and ns.Swing.HeldEmpty and ns.Swing.HeldEmpty() then return true end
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

-- Two game settings decide what the cooldown manager can show: cooldownViewerEnabled for every cooldown row, and
-- nameplateShowSelf for health and power. Our settings switch them (L.Switch). Before the first setup they aren't
-- ours yet, so SwitchedOn answers from our settings.
local function ViewerWanted()
	for key in pairs(VIEWERS) do
		if L.RowOn(key) then return true end
	end
	return false
end
local function SwitchedOn(cvar)
	if not (ns.char and ns.char.furnished) then
		if cvar == K.VIEWER_CVAR then return ViewerWanted() end
		return T.db.display and true or false
	end
	return C_CVar.GetCVarBool(cvar) == true
end

-- The pieces that keep their room in the plan while they're out as "kept" (Pieces.lua).
L.KEEPS = { essential = true, utility = true, stances = true, display = true, buffs = true }
-- Which pieces are in the cooldown manager: switched on, not taken out, and something your character has. A "kept" piece
-- counts too, so check ns.char.loose before drawing or placing one.
local function In(key)
	local loose = ns.char.loose[key]
	return not loose or (loose == "kept" and L.KEEPS[key] == true)
end
function L.Present(now, into)
	local loose = ns.char.loose
	local icons, display = SwitchedOn(K.VIEWER_CVAR), SwitchedOn(K.DISPLAY_CVAR)
	local out = into or {}
	out.gems = icons and L.RowOn("essential") and In("essential")
	out.utility = icons and L.RowOn("utility") and In("utility")
	-- A layout can have a written place for the stance bar (Bare.Set). It's not in the cooldown manager then.
	local set = ns.Places and ns.Places.For(now)
	out.stances = In("stances") and (now.forms or 0) > 0 and not (set and set.stances)
	out.tiles = out.utility or out.stances
	out.display = display and In("display")
	out.cast = not loose.cast and L.WasSeated("cast")
	out.buffs = icons and L.RowOn("buffs") and In("buffs")
	out.bars = icons and L.RowOn("bars") and not loose.bars
	out.blades = now.blades and true or false
	out.swing = T.db.swing and not loose.swing and true or false
	return out
end

-- "Bare": the cooldown manager has no cooldowns and no health and power. The stance bar then moves down onto the
-- action bars (Bare.Lip).
-- A cooldown row counts only if you have cooldowns for it (now.wide).
-- The stance bar can't move in combat, so the answer is kept through a fight and checked again after.
local Bare = {}
function Bare.Want(present, wide)
	wide = wide or {}
	if present.display then return false end
	if present.gems and wide.essential then return false end
	if present.utility and wide.utility then return false end
	return true
end
-- live: this is for the screen now, not a preview, so keep the answer through a fight.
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
-- The kept answer for a plan, or a new one if its inputs changed since (a preview with example cooldowns).
function Bare.Of(now, present)
	local want = Bare.Want(present, now.wide)
	if now.bare ~= nil and now.bareWant == want then return now.bare end
	return want
end
-- Whether the plan uses the places that came after version 6.3.0: rows centered over the cast bar when the cooldown
-- manager has no health and power, the stance bar's resting place, and a default position in the middle of the written
-- place. ns.char.newPlaces is set when a layout is picked and for a character new to the addon. For the others nothing
-- moves until they pick one. A picture of a layout (now.shipped) shows it as picking it would.
local function NewPlaces(now) return now.shipped or ns.char.newPlaces or false end

-- The stance bar's resting place (also the totem bar's): while the cooldown manager shows nothing, the bar is centered at
-- the bottom of the cooldown manager's written place, with larger icons. It goes back to its place in the row when a
-- cooldown row or a tracked buff shows, when a fight starts and in Edit Mode.
-- The bar is protected and can't move in combat. PLAYER_REGEN_DISABLED is the last moment it can: Move.lua calls L.Fight
-- and M.Sync there. `fight` stays set until the fight ends, so nothing in it changes the plan's `resting`.
--   GROW   icon size, times the size in the cooldown manager
local Rest = { fight = false, GROW = 1.25, ROWS = { "essential", "utility", "buffs" } }
function L.Fight(on) Rest.fight = on end

-- Whether the bar should be in its resting place now. now: the plan's input, with `present` and `bare` already set.
function Rest.Wanted(now)
	if not NewPlaces(now) then return false end
	local loose = ns.char.loose
	local stances = (now.forms or 0) > 0 and not loose.stances
	if not stances and not (now.totems and not loose.totems and HasMultiCastActionBar()) then return false end
	if not (ns.Places and ns.Places.For(now)) then return false end
	-- With no cooldown rows at all it always rests. Bare.Held keeps `bare` the same through a fight.
	if now.bare then return true end
	if Rest.fight or InCombatLockdown() or Shy.HUD.IsUnlocked() then return false end
	if now.present.display or now.swinging then return false end
	for _, key in ipairs(Rest.ROWS) do
		if now.shown[key] and not loose[key] then return false end
	end
	local points = now.blades and Shy.HUD.Find("shyrogue-combo")
	return not (points and points:IsShown())
end

-- The resting place's sizes in pixels: { foot (its bottom), tile, gap, pitch }. m: the grid before any row is squeezed.
function Rest.Grid(m, top)
	local tile, gap, pitch = Rest.Pitch(m.tilePitch * Rest.GROW)
	return { foot = top - L.Depth(m), tile = tile, gap = gap, pitch = pitch }
end

-- Puts the bar in its resting place in the plan `c`.
function Rest.Set(c, now)
	local at = c.rest
	if not at then return end
	local ppu, forms = c.ppu or 1, now.forms or 0
	local wide = forms * at.pitch - at.gap
	c.stancesLeft, c.stancesRow, c.totemsMiddle = floor(c.x * ppu - wide / 2 + 0.5) / ppu, at.foot / ppu, c.x
	c.rects.stances = forms > 0 and { c.stancesLeft, c.stancesRow, c.stancesLeft + wide / ppu, c.stancesRow + at.tile / ppu } or nil
	c.stancesOff = true
	-- The cached plan's scales are shared, so change a copy.
	local scales = {}
	for key, scale in pairs(c.scales) do scales[key] = scale end
	scales.stances = Rest.Scale(at.pitch) / ppu
	scales.totems = scales.stances
	c.scales = scales
end

-- Copies `present` without the cooldowns and stances.
function Bare.Present(present)
	local out = {}
	for key, value in pairs(present) do out[key] = value end
	out.gems, out.utility, out.stances, out.tiles = false, false, false, false
	return out
end

function L.Style()
	local style = ns.char.style
	-- A layout that doesn't fit this screen falls back to the default one.
	if not Console.STYLES[style] then return Console.STYLE end
	-- Most layouts have no hard minimum, so the screen isn't measured for them. This runs thousands of times while a
	-- layout changes.
	local ruled = ns.Places.old
	local needs = Console.Needs(style, ruled)
	if not needs or not (needs.wide or needs.tall) then return style end
	local wide, tall = UIParent:GetSize()
	return Console.Fits(style, wide, tall, true, ruled) and style or Console.STYLE
end

-- When we redesign a layout, characters already using it keep the old design. ns.char.designs has the design number
-- (Console.DESIGNS) for each layout a character has used. A layout new to them starts on the newest design. Older saves
-- without this table count as design 1. Only picking a design changes it (opts.design in L.SetUp).
local Designs = {}
L.Designs = Designs
-- Returns `rev` if the layout has that design, else nil.
function Designs.Valid(base, rev)
	return type(rev) == "number" and rev >= 1 and rev <= Console.Latest(base) and rev or nil
end
-- The layouts a character has used, worked out from an older save: the picked one, the last one saved, and any with
-- kept positions (L.KeepPlaces).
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
-- Whether picking a layout gives its written places even to a character on the old rules (Before.lua): only if they never
-- used it. Picking one they used brings back their version of it, with the rules that was made on.
function Designs.Fresh(style)
	return not (ns.char and Designs.Used(ns.char)[Console.Base(style)])
end
-- Whether picking a layout gives this character places that are worked out (Before.lua), for Console.Fits.
function Designs.Ruled(style)
	return ns.Places.old and not Designs.Fresh(style) or false
end
-- Your design number for a layout, or the newest if you've never used it.
function Designs.Of(style)
	local base = Console.Base(style)
	local kept = ns.char and type(ns.char.designs) == "table" and ns.char.designs[base]
	return Designs.Valid(base, kept) or Console.Latest(base)
end
-- Whether this character has ever used the layout.
function Designs.Worn(style)
	local kept = ns.char and type(ns.char.designs) == "table" and ns.char.designs[Console.Base(style)]
	return kept ~= nil
end
-- Switches every layout to this character's design.
function Designs.Wear()
	for base in pairs(Console.DESIGNS) do Console.Wear(base, Designs.Of(base)) end
end
-- Runs as ns.char loads: fills in older saves, then applies the designs.
function Designs.Load()
	local char = ns.char
	if type(char.designs) ~= "table" then char.designs = {} end
	for base in pairs(Designs.Used(char)) do
		if char.designs[base] == nil then char.designs[base] = 1 end
	end
	Designs.Wear()
end
-- Saves a design for a layout and applies it. rev: nil keeps the character's current one.
function Designs.Take(style, rev)
	local base = Console.Base(style)
	if type(ns.char.designs) ~= "table" then ns.char.designs = {} end
	rev = Designs.Valid(base, rev) or Designs.Of(base)
	local had = ns.char.designs[base]
	ns.char.designs[base] = rev
	-- Positions kept from the old design don't fit the new one.
	if had ~= nil and had ~= rev and type(ns.char.kept) == "table" then
		for key in pairs(ns.char.kept) do
			local style = type(key) == "string" and key:match("^console:(.+)$")
			if style and Console.Base(style) == base then ns.char.kept[key] = nil end
		end
	end
	return Console.Wear(base, rev)
end

-- Measures what's on screen when the cooldown manager is used on a layout that isn't ours (now.alone), so it can sit on
-- the action bars and clear of everything else. Rects are { left, bottom, right, top }, x from the screen's middle.
-- Hidden frames count too: your target's frame only shows once you have a target.
local Game = {
	BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight" },
	FRAMES = { "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "PartyFrame", "ChatFrame1", "MultiBarLeft",
		"MultiBarRight" },
	OURS = { "player", "target", "targettarget", "focus", "pet", "party" },
}
-- A game bar by name, or the ShyBars bar that replaces it.
function Game.Bar(name)
	local frame = _G[name]
	local bars = Shy.Bars
	if not (frame and bars and bars.StandIn) then return frame end
	for _, game in ipairs(bars.Game()) do
		if game.frame == frame then return game:Visible() == false and bars.StandIn(game.id) or frame end
	end
	return frame
end
-- The cooldown manager sits on the bars, so place it again when they change.
Shy:On("SHY_BARS", function()
	if ns.char and ns.char.plate and ns.Move and ns.Move.Touch and not L.IsActive() then ns.Move.Touch() end
end)
-- The classes with a pet bar, and that bar's height.
Game.PETS, Game.PET = { HUNTER = true, WARLOCK = true }, 30
-- The top edge of the bottom action bars. 0 if none can be read. Where ShyBars moved the pet bar out from under the chat,
-- its row counts too for a class with a pet, whether you have one now or not.
function Game.BarsTop()
	local top = 0
	for _, name in ipairs(Game.BARS) do
		local frame = Game.Bar(name)
		local t = frame and select(4, Console.Rect(frame))
		if t then top = max(top, t) end
	end
	local bars = Shy.addons.Bars
	if top > 0 and Game.PETS[select(2, UnitClass("player"))] and bars and bars.StanceStart and bars:StanceStart() then
		top = top + BOTTOM_ACTION_BARS_SPACER_Y + Game.PET
	end
	local pad = Game.PadBlock()
	if pad then top = max(top, pad[4]) end
	return top
end
Game.DEPTH = 3   -- how deep to look for child frames that stick out of the gamepad bars
Game.reach = { {}, {}, {} }
-- The rect of the gamepad bars and everything on them, or nil without them.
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
-- How far the class buttons and shoulder prompts hang below the gamepad bars. Hidden ones count too, so the layout is
-- the same for every class. 0 if they can't be read.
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
-- Puts the arguments in `list` and returns how many.
function Game.ReachInto(list, ...)
	local n = select("#", ...)
	for i = 1, n do list[i] = (select(i, ...)) end
	for i = #list, n + 1, -1 do list[i] = nil end
	return n
end
-- Widens l, r, t to include a frame and its visible children, `depth` levels down.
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
-- Whether a frame is hidden for good, so it needs no room: replaced by one of our frames (the game's roleset filter,
-- which also applies to its children), or put away in gamepad mode.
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
-- The main bar's left and right ends from the screen's middle, written into `into`. nil if they can't be read.
-- The stance bar sits on it when there are no cooldowns (Bare.Lip).
function Game.Span(into)
	local bar = Game.Bar("MainActionBar")
	local l, _, r = nil, nil, nil
	if bar then l, _, r = Console.Rect(bar) end
	if not (l and r) or r <= l then return nil end
	local half = UIParent:GetWidth() / 2
	into[1], into[2] = l - half, r - half
	return into
end

-- Where the minimap is: "low", "mid", "west" (see Console.ROLE's `map`), or false or nil for the top right. Written places
-- decide by the map's point, so a layout without a role can have it anywhere too.
function L.MapAt(now)
	local at = ns.Places and ns.Places.MapAt(now)
	if at ~= nil then return at end
	local board = Console.ROLE[now.style]
	return board and board.map
end

-- Sets now.map, which the right column hangs under. In layouts that put the minimap elsewhere (L.MapAt), the real map
-- moves to now.low and now.map becomes an empty stand-in as wide as the column.
-- Run it again whenever now.style changes.
local function Mapped(now, spare)
	local real = now.low or now.map
	if L.MapAt(now) then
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
-- The size at 100% of a row that goes under the minimap ({ w, h }), or `fallback` if it can't be measured. An upright
-- bag bar is as tall as all its bags, so its row height comes from one bag button instead.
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

-- Sets now.map (or now.low, see Mapped) to the minimap panel's size. The layout places MinimapCluster, so it also keeps
-- how far the cluster's top right corner reaches past the panel's.
function Into.Map(now, spare)
	local cl, cb, cr, ct = Into.Rect(MinimapCluster)
	local skin = Shy.addons.Skin
	local left, bottom, right, top, turned = nil, nil, nil, nil, nil
	if skin and skin.MinimapPanel then left, bottom, right, top, turned = skin:MinimapPanel() end
	if not left then left, bottom, right, top = cl, cb, cr, ct end
	local map = Into.Sub(spare, "map")
	map.width, map.height = left and right - left or L.MAP_UNREAD, top and top - bottom or L.MAP_UNREAD
	map.pastRight, map.pastTop = (cr and right) and cr - right or 0, (ct and top) and ct - top or 0
	-- ShySkin aligns its panel with the side the cluster is anchored by. The layout anchors the cluster by its right side, so
	-- nothing sticks out there. A measured value would be from the old anchor, because the panel is redrawn after this.
	if skin and skin.MinimapBare and not skin:MinimapBare() then map.pastRight = 0 end
	now.map, now.low = map, nil
	-- `turned`: the map is above its header, so the panel's top is no use here. Use the last value from before.
	if turned then
		now.map.pastTop = L.mapPastTop or 0
	elseif left then
		L.mapPastTop = now.map.pastTop
	end
	Mapped(now, spare)
	-- A map made smaller for a short screen (ns.char.mapFit) leaves the column under it as wide as ever.
	if ns.char.mapFit and not now.low then map.width = max(map.width, Console.DECK) end
end

-- The minimap's size in the layout you're using, as a share of its usual width.
function L.MapShare()
	local style = L.Style()
	local role = Console.ROLE[style]
	local PL = ns.Places
	local set = PL and not PL.old and PL.Set(style, L.Size(), UIParent:GetWidth(), UIParent:GetHeight())
	if set then return set.map.scale or role and role.mapScale or 1 end
	return (role and role.mapScale or 1) * (ns.char.mapFit or 1)
end

-- Plans `now`. If the minimap's column is too tall for the screen, or a map between the bars is too wide, ShySkin draws
-- the map smaller until it fits, and that is kept in ns.char.mapFit. The map's header keeps its size, so it can take a
-- second pass.
function L.Fitted(now)
	local g = Console.Build(now)
	if g.set then return g end   -- the written places have the map's size
	local skin = Shy.addons.Skin
	local box = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
	if not (skin and skin.SizeMap and box) or ns.Placed(box) then return g end
	for _ = 1, 3 do
		local short, wide, fit = Console.ColumnShort(now, g), Console.MapWide(g), ns.char.mapFit or 1
		if short < 1 and wide < 1 or fit <= Console.MAP_LEAST then break end
		local map = now.low or now.map
		local over = max(short / map.height, wide / map.width)
		ns.char.mapFit = max(Console.MAP_LEAST, floor(fit * (1 - over) * 100) / 100)
		skin:SizeMap(L.MapShare())
		Into.Map(now)
		g = Console.Build(now)
	end
	return g
end

-- How far the chat panel reaches past ChatFrame1 (Shy.wings.chat), with the game's button column if it always shows.
-- Layouts picked before the column counted keep the place they have: ns.char.chatColumn is set when one is picked.
-- Returns the same table until a value changes, because plans are compared by it.
local columned = {}
function L.ChatReach()
	local reach, column = Shy.wings.chat, Shy.wings.chatColumn or 0
	if not reach or column == 0 or not (ns.char and ns.char.chatColumn) then return reach end
	if columned.from ~= reach or columned.column ~= column then
		columned = { from = reach, column = column, reach = { reach[1] + column, reach[2], reach[3], reach[4] } }
	end
	return columned.reach
end

-- Everything the plan needs to know, read from the screen now. spare: tables to reuse (Into).
local function Now(coming, spare)
	local now = Into.Sub(spare, "now")
	now.ours = L.OurBars()
	local on2, on3
	if now.ours then
		on2, on3 = Shy.Bars.On("bar2"), Shy.Bars.On("bar3")
	else
		on2, on3 = MultiBar1_IsVisible(), MultiBar2_IsVisible()   -- MultiBarBottomLeft, MultiBarBottomRight
	end
	now.bar2 = Coming(coming, "bar2", on2) and true or false
	now.bar3 = Coming(coming, "bar3", on3) and true or false
	now.chat = L.ChatReach()
	now.meter = MeterOn(coming) and (Shy.wings.meter or Into.Sub(spare, "reach")) or false
	now.threat = ns.Parts.ThreatPiece()
	now.screen = UIParent:GetWidth()
	now.size = L.Size()
	now.style = L.Style()
	now.design = Console.Rev(now.style)   -- never read, but it makes a plan for another design compare as different
	now.under, now.second = 0, 0
	now.plates = L.Plates()
	now.gryphons = ns.Gryphons()   -- they need room beside the bars (Console.GRYPHON)
	now.pad = Console.Refit()   -- how far the art around the bars sticks out; depends on the theme
	-- Width of ShyFrames' small frames on each side, so chat and the meter stay clear of them.
	now.beside = Into.Sub(spare, "beside")
	now.beside.left, now.beside.right = 0, 0
	local frames = Shy.addons.Frames
	if now.plates > 0 and frames and frames.Beside then now.beside.left, now.beside.right = frames:Beside() end
	-- ShyFrames' buff check and combo points stick out above its unit frames.
	local over = 0
	if now.plates > 0 then over = max(L.OVER, frames and frames.Overhang and frames:Overhang() or 0) end
	now.rise = now.plates + over + CLEAR
	now.class = UnitClassBase("player")
	now.totems = now.class == "SHAMAN"
	now.blades = now.class == "ROGUE" and T.db.arrange and T.db.blades and not ns.char.loose.blades
		and Shy.HUD.Find("shyrogue-combo") ~= nil
	now.scale = L.Scale()   -- measurements below are divided by it
	-- A druid's mana bar while shapeshifted: a third bar under health and power.
	now.altH = 0
	local display = _G.PersonalResourceDisplayFrame
	if display and display.AlternatePowerBar then
		local shown = display.AlternatePowerBar:IsShown()
		if not issecretvalue(shown) and shown then now.altH = BARS_GAP + POWER end
	end
	-- facts: the room ShyPanel's bars need under chat and the meter.
	-- roofFacts: the same under the meter alone, when it sits on top of another window.
	local panel = Shy.addons.Panel
	now.facts, now.roofFacts = nil, nil
	if panel and panel.Room then now.facts, now.roofFacts = panel:Room() end
	-- Room taken by bars docked to the bottom and top of the screen.
	local hud = Shy.HUD
	now.footStack = floor(hud.Stacked(hud.ScreenEdge("foot"), "TOP") + 0.5)
	now.topStack = floor(hud.Stacked(hud.ScreenEdge("top"), "BOTTOM") + 0.5)
	-- With the minimap in the top left, your group goes under it and anything docked to its bottom.
	local board = Console.ROLE[now.style]
	now.mapStack = board and board.map == "west" and MinimapCluster
		and floor(hud.Stacked(hud.Adopted(MinimapCluster), "BOTTOM") + 0.5) or 0
	-- Room for the experience bars under the action bars: ShyXP's, or the game's one or two.
	local first, second = MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer
	local xp = Shy.addons.XP
	local room = xp and xp.UnderRoom and xp:UnderRoom()
	if room then
		now.under = room
	elseif first:IsShown() then
		now.under = first:GetHeight()
		now.second = now.under - 1   -- the game overlaps the two by a pixel
		if second:IsShown() then now.under = now.second + second:GetHeight() end
	end
	-- Only with ShyBars' bars, and not with the game's experience bars, which are between the two housings.
	local main = now.ours and (room or not first:IsShown()) and Shy.Housings and hud.Find("shybars.bar1")
	now.petGap = main and Shy.Housings.Spacing(main) or nil
	now.petFoot = main and select(4, Shy.Housings.Pads(Shy.Housings.Worn(main))) - Console.RIM or nil
	now.petBare = main and now.petGap == 0 and Shy.UI.LookSays("separator", Shy.Housings.Worn(main).look) == false or nil
	Into.Map(now, spare)
	if Shy.wings.tracker then
		now.tracker = Shy.wings.tracker
	else
		local none = Into.Sub(spare, "tracker")
		none[1], none[2], none[3], none[4] = 0, 0, 0, 0
		now.tracker = none
	end
	-- The rows under the minimap: the micro menu, and the bag bar unless ShyBags hides it. Each gets the largest size
	-- that fits the map's width.
	now.bagsGone = Shy.addons.Bags ~= nil and Shy.addons.Bags.owns.bagbar == true
	-- Measured even when hidden, for L.WithBags.
	local room = now.map.width - 2 * Console.PAD
	now.bagsRow = Console.RowFit(Into.Natural(BagsBar, K.BAGS_NATURAL, Into.Sub(spare, "bagsNatural")), room,
		Range(System.Bags, Enum.EditModeBagsSetting.Size, Into.Sub(spare, "bagsRange")), Into.Sub(spare, "bagsRow"))
	now.column = Into.Sub(spare, "column")
	now.column.menu = Console.RowFit(Into.Natural(_G.MicroMenu, K.MENU_NATURAL, Into.Sub(spare, "menuNatural")), room,
		Range(System.MicroMenu, Enum.EditModeMicroMenuSetting.Size, Into.Sub(spare, "menuRange")), Into.Sub(spare, "menuRow"))
	now.column.bags = not now.bagsGone and now.bagsRow or nil
	-- The sizes saved in the layout you're using now. They can differ from the ones above if the map has been resized
	-- since. Arrange.lua places the rows by these (`fit` in Console.Column).
	now.column.menu.stands = L.Held(System.MicroMenu, Enum.EditModeMicroMenuSetting.Size)
	now.bagsRow.stands = L.Held(System.Bags, Enum.EditModeBagsSetting.Size)
	-- With "Menu in a drawer" on (Drawers.lua), a closed drawer only needs room for its handle. An open one needs room
	-- for the rows too.
	now.drawer = T.db.menuDrawer and T.db.arrange and true or false
	local drawer = now.drawer and Shy.Drawer and Shy.Drawer.Find("menu")
	now.tucked = now.drawer and not (drawer and drawer:IsOpen())
	now.raid = Console.Raid(now.size, Into.Sub(spare, "raid"))
	local frames = Shy.addons.Frames
	-- True when the game's party frames are in use, not ShyFrames'.
	now.partyOurs = not (frames and frames.db and frames.db.units and frames.db.units.party)
	-- True while the group's frames are in the top left corner. The guide panel then goes under them.
	now.raiding = IsInRaid() or (IsInGroup() and not now.partyOurs)
	now.grouped = IsInGroup() and true or false   -- the raid manager's tab is showing, so a map top left makes room
	-- Unit frame sizes: ShyFrames', or else the game's. Unreadable ones are left out, and Parts.lua fills them in.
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
	now.height = UIParent:GetHeight()
	Mapped(now, spare)   -- again, now that the unit frames and the screen's height are measured
	-- Screen pixels per UI unit. The cooldown manager is planned in whole pixels (L.Grid).
	local _, physical = GetPhysicalScreenSize()
	now.ppu = (physical and physical > 0 and now.height > 0) and physical / now.height or 1
	now.forms = GetNumShapeshiftForms()
	now.stances = now.forms > 0
	-- Our cooldown manager on a layout that isn't ours.
	if ns.char.plate and not coming then
		now.alone, now.gameBars, now.gameFrames = true, Game.BarsTop(), Game.Frames(spare)
		now.gamePlayer, now.gamePad = Game.Player(spare), Game.PadBlock(spare)
		now.gameSpan = Game.Span(Into.Sub(spare, "gameSpan"))
	end
	now.viewer, now.wide, now.tall = Into.Sub(spare, "viewer"), Into.Sub(spare, "wide"), Into.Sub(spare, "tall")
	now.shown, now.count = Into.Sub(spare, "shown"), Into.Sub(spare, "count")
	-- Measure each row. `seen` remembers the sizes of rows that only show in combat. Only heights go in the signature.
	local seen, k = ns.char.seen, now.scale
	for _, def in ipairs(ROWS) do
		local height = def.height
		local l, b, r, t, count = L.RowRect(def)
		-- A secret rect (false) counts as showing.
		now.shown[def.key] = l ~= nil
		if l then
			now.wide[def.key], now.tall[def.key], now.count[def.key] = (r - l) / k, (t - b) / k, count
			if not def.set then height = (t - b) / k end
			if HIDES[def.key] then
				seen[def.key] = seen[def.key] or {}
				seen[def.key][1], seen[def.key][2], seen[def.key][3] = (r - l) / k, (t - b) / k, count
			end
		elseif l == nil and HIDES[def.key] and seen[def.key] then
			now.wide[def.key], now.tall[def.key], now.count[def.key] = seen[def.key][1], seen[def.key][2], seen[def.key][3]
		elseif l == nil and HIDES[def.key] then
			-- Never seen: work out the size from the cooldowns you have.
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
	-- How many buffs and bars you track. The game keeps a frame for each, shown or not.
	local tracked = _G.BuffIconCooldownViewer
	now.tracked = tracked and tracked.itemFramePool:GetNumActive() or 0
	local bars = _G.BuffBarCooldownViewer
	local pool = bars and bars.itemFramePool
	now.barsTracked = pool and pool.GetNumActive and pool:GetNumActive() or 0
	now.buffIcon = FitBuffs(now)
	now.viewer.buffs = BUFF_BASE * now.buffIcon / 100
	now.casting = L.Casting()
	-- The swing timer (Swing.lua): whether its row is open, and how many weapons it shows.
	local swing = ns.Swing
	now.swinging = swing ~= nil and swing.Wanted ~= nil and swing.Wanted() or false
	now.hands = swing ~= nil and swing.Hands ~= nil and swing.Hands() or 1
	now.present = L.Present(now, Into.Sub(spare, "present"))
	now.bareWant = Bare.Want(now.present, now.wide)
	now.bare = Bare.Held(now.bareWant, spare ~= nil)
	-- Only for the screen now. A saved layout and the previews have the stance bar in the cooldown manager.
	now.resting = spare ~= nil and Rest.Wanted(now) or false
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

-- Everything that affects the saved layout, as one string. When it no longer matches the one saved at setup, the layout
-- is out of date (L.IsStale).
-- Change the first word when the plan itself changes, so every older layout counts as out of date.
-- The cooldown manager's position isn't included, because it moves without a new layout (Move.lua).
local function Signature(now)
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
	if now.ours then parts[#parts + 1] = "ours" end
	if now.facts then parts[#parts + 1] = "facts" .. now.facts end
	-- Only matters in layouts with the meter on top of a chat window.
	local roofed = Console.ROLE[now.style] and Console.ROLE[now.style].meter
	if now.roofFacts and (roofed == "second" or roofed == "chat") then parts[#parts + 1] = "roof" .. now.roofFacts end
	if (now.footStack or 0) > 0 then parts[#parts + 1] = "foot" .. now.footStack end
	if (now.topStack or 0) > 0 then parts[#parts + 1] = "top" .. now.topStack end
	if (now.mapStack or 0) > 0 then parts[#parts + 1] = "map" .. now.mapStack end
	-- When only some layouts change, add a word for just those. This one is for layouts with the minimap or cooldowns in
	-- the middle, where both side bars are now in one block.
	local board = Console.ROLE[now.style]
	if board and (board.map == "mid" or board.middle) and now.rackLeft and now.rackRight then parts[#parts + 1] = "block" end
	-- Width only, because the height changes when the map flips above or below its header. Rounded, because the measured
	-- value varies slightly.
	if now.low then parts[#parts + 1] = math.floor(now.low.width + 0.5) end
	return table.concat(parts, " ")
end

-- Placements

-- under: round the size down to a step of its slider instead of to the nearest.
local function BarSettings(size, spacing, more, under)
	local out = more or {}
	out[BarSetting.Orientation] = Enum.ActionBarOrientation.Horizontal
	out[BarSetting.NumRows] = 1
	out[BarSetting.IconSize] = Stored(System.ActionBar, BarSetting.IconSize, size, under)
	out[BarSetting.IconPadding] = Stored(System.ActionBar, BarSetting.IconPadding, spacing)
	return out
end

local function Twelve()
	return { [BarSetting.NumIcons] = Stored(System.ActionBar, BarSetting.NumIcons, Console.BUTTONS) }
end

-- The entry for a bottom action bar. Each is anchored to the bar under it, so dragging the lowest one in Edit Mode moves
-- them all.
-- Everything in the layout is anchored by its bottom edge: Edit Mode misplaces frames anchored by their top.
-- fades: write the bar's Visibility setting (now.barsShow).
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
				local apart = g.aparts and g.aparts[row]
				if apart then return "BOTTOM", "BOTTOM", apart.x, apart.y end
				local below = RowUnder(g, row)
				if below then return "BOTTOM", "BOTTOM", 0, g.rows[row] - g.rows[below], ROW_FRAMES[below], g.rows[row] end
				return "BOTTOM", "BOTTOM", g.x or 0, g.rows[row]
			end,
			settings = function(g, now)
				-- A written size between two steps of the slider is rounded down, so the bar fits its room.
				local out = BarSettings(g.icon or Console.ICON, Console.SPACING, Twelve(), true)
				local apart = g.aparts and g.aparts[row]
				if apart then out[BarSetting.NumRows] = apart.lines end
				if row == "main" and g.columns then out[BarSetting.NumRows] = Console.BUTTONS / g.columns end
				for setting, value in pairs(more or {}) do out[setting] = value end
				if fades and now.barsShow ~= nil then out[BarSetting.VisibleSetting] = now.barsShow end
				return out
			end,
		}
	end
end

-- The entry for the pet bar: centred under the main bars, in every layout and for every class.
-- since: the L.SHAPE version that added it, so an update can place it for older layouts.
local function PetRow(index)
	return {
		system = System.ActionBar, index = index, ours = true, since = L.SINCE.pet,
		place = function(g) return "BOTTOM", "BOTTOM", (g.pet.left + g.pet.right) / 2, g.petRow end,
		settings = function(g)
			local row = g.petBar or Console.PET.row
			return BarSettings(row.icon, row.spacing)
		end,
	}
end

-- The cooldown manager's plan (`c`): x from the screen's middle, y from its bottom.
--   top, foot              the box's top and bottom
--   gems, gemsLeft         essential cooldowns: bottom and left
--   blades                 combo points: right end
--   bars                   health and power: bottom
--   row, utilityLeft       stances and utility cooldowns: bottom, and left of the utility cooldowns
--   cast, castLeft, castWidth, castHeight   the cast bar
--   castSide, castGap      its spell icon's size, and the gap between icon and bar
--   castIn                 "block": joined under health and power. "own": in a separate frame
--   casting, swinging      what the hand row is open for, if anything
--   castFoot, restFoot     the box's bottom with that row open, and closed
--   low                    the lowest it ever reaches
--   hangs                  bottom of whatever hangs below the box, or nil
--   hand                   the swing timer: rects for its icons, bars and seams
--   buffsIn                tracked buffs: "top" or "foot" (in that row) or "above" (over the box)
--   buffsRight, buffs      their right end and bottom
--   buffsSpan              their width with every buff up
--   above                  bottom of what goes above the box
--   barsLeft, barsFoot     tracked bars: left and bottom, nil when taken out
--   present                which pieces are in it (L.Present)
--   scale, barsSide        the settings the plan was made with
--   m, px                  L.Grid's sizes, in units and in pixels
--   scales                 each piece's scale, by key
--   ppu                    screen pixels per unit
--   strip                  ShyTip's ping and marker buttons (L.Bay)
--   rects                  { left, bottom, right, top } per piece, for the art. barsWing is the tracked bars' panel
-- L.Seated makes the plan in whole pixels. L.Cockpit adds the tracked bars and the strip, then converts it to units.
local TILE_GAP = 2   -- gap between stances, and between utility cooldowns; the stance bar's minimum

-- A ping or marker button's size, and the smallest it gets in three rows and in two.
local STRIP_CELL, STRIP_GOOD, STRIP_LEAST = 24, 20, 16

local function Round(v) return floor(v + 0.5) end
local function Half(v) return floor(v / 2) end

-- "Pitch" is an icon plus its gap. Splits a pitch in whole pixels, keeping size and gap in proportion.
-- Returns icon, gap, pitch.
local function Pitch(size, gap, pitch)
	local icon = Round(size * pitch / (size + gap))
	return icon, pitch - icon, pitch
end

-- Every size the plan uses, rounded to whole screen pixels, so edges stay sharp at any size or UI scale.
--   s                          pixels per design unit
--   pad                        the plate's padding
--   tight, clear               gaps between rows, and between groups in a row
--   slot                       padding around a group of icons
--   frame, seam                the border around health and power, and the gap between the bars
--   gem, tile, buff            icon sizes, each with a Gap and a Pitch (gemGap, gemPitch)
--   displayW, health, power    multiples of a fifth, which keeps the 15 to 10 ratio whole
--   scales                     the frame scale that gives each piece these sizes. They differ a little from piece to
--                              piece because of the rounding.
function L.Grid(now, k)
	k = k or L.Scale(now)
	local ppu = now.ppu or 1
	local s = k * ppu
	local function Px(units) return max(1, Round(units * s)) end
	local m = { ppu = ppu, k = k, s = s }
	m.pad, m.tight, m.clear, m.slot, m.frame, m.rib = Px(PAD_IN), Px(TIGHT), Px(CLEAR), Px(SLOT_PAD), Px(BAR_FRAME), Px(RIB)
	m.apart = Px(L.APART)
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
	m.barH = BAR_H * fifth / G.fifth
	m.barGap = max(1, Round(BAR_GAP * fifth / G.fifth))
	m.barPitch = m.barH + m.barGap
	m.barW = Round(BAR * m.barH / BAR_H)
	m.cell, m.cellGood, m.cellLeast = Px(STRIP_CELL), Px(STRIP_GOOD), Px(STRIP_LEAST)
	m.castH = m.health
	local tiles = m.tilePitch / (TILE_SIZE + TILE_GAP) / ppu
	m.scales = {
		display = fifth / G.fifth / ppu, swing = fifth / G.fifth / ppu, essential = m.gemPitch / (GEM_SIZE + GEM_GAP) / ppu,
		utility = tiles, stances = tiles, totems = tiles, buffs = m.buffPitch / (m.buffBase + BUFF_GAP) / ppu,
		bars = m.barH / (BAR_H * ppu), blades = m.bladesH / BLADES_H / ppu, cast = k,
	}
	return m
end

-- For Rest: a stance bar's icon size, gap and pitch in whole pixels, and the frame scale that gives that pitch.
function Rest.Pitch(pitch) return Pitch(TILE_SIZE, TILE_GAP, Round(pitch)) end
function Rest.Scale(pitch) return pitch / (TILE_SIZE + TILE_GAP) end

-- The height of a whole cooldown manager below its top, in pixels (Vessel.Drop).
function L.Depth(m)
	local bars = m.health + m.seam + m.power + (UnitClassBase("player") == "DRUID" and m.seam + m.power or 0)
	return m.gem + m.tight + 2 * m.frame + bars + m.tight + m.tile + m.slot + m.seam + m.castH
end

-- For "gem", "tile" or "buff": the icon size, the gap, and the pieces that use it.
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

-- Sets an icon to `want` pixels.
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

-- Makes an icon a pixel bigger or smaller if needed, so it can be centred beside something `beside` pixels tall
-- without landing on half a pixel.
function L.Even(m, key, beside)
	if (m[key] - beside) % 2 == 0 then return end
	local size = Sized(m, key)
	L.Tune(m, key, size * m.s < m[key] and m[key] - 1 or m[key] + 1)
end

-- Shrinks icons until `count` of them fit in `room` pixels. Returns false and changes nothing if they'd have to go under
-- `least` (a share of their size). `beside`: prefer a size that centres beside it, as in L.Even.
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

-- Starts a plan. Returns it and its grid, both in pixels.
function L.Begin(now, top)
	local m = L.Grid(now)
	local c = { m = m }
	-- Where you dragged it, or the middle of its written place, which isn't always the middle of the screen.
	local x, set = T.db.cockpitX or 0, ns.Places and ns.Places.For(now)
	if x == T.defaults.cockpitX and set and NewPlaces(now) then x = (set.cooldowns[1] + set.cooldowns[3]) / 2 end
	c.x = Round(x * m.ppu)
	c.top = Round((top or floor(now.height * T.db.cockpit / 100 + 0.5)) * m.ppu)
	c.present = now.present or L.Present(now)
	c.bare = Bare.Of(now, c.present) or nil
	if c.bare then c.present = Bare.Present(c.present) end
	-- In layouts with your party in a row on top of this, the extra ability button goes beside it (partyRow). If your
	-- unit frames are there, it goes above the party instead (partyRise, the party row's height). See L.Over.
	local role = not now.alone and Console.ROLE[now.style]
	c.partyRow = role and role.group.low == true and role.frames == nil or nil
	c.partyRise = role and role.group.low == true and role.frames ~= nil and not now.raiding and not now.partyOurs
		and ns.Parts.RowTall(now) or nil
	return c, m
end

-- Works out each row's size in pixels from how many icons it has.
-- fit: the most width a row may use ({ tiles, buffs, gems }). Longer rows get smaller icons, so the cooldown manager
-- never gets wider as you learn abilities.
function L.Lines(c, now, fit)
	local m, present = c.m, c.present
	local wide, tall, shown = now.wide or {}, now.tall or {}, now.shown or {}
	-- Returns a row's icons across, down, and in all. nil if we've never seen the row.
	-- Uses the icon count and the row's proportions, since those don't depend on its scale.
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
	-- Essential cooldowns: always one row. Room for two if we've never seen them.
	local _, _, gems = Count("essential", GEM_SIZE, GEM_GAP)
	gems = gems or 2
	if fit and fit.gems and present.gems then L.Squeeze(m, "gem", gems, fit.gems, L.SQUEEZE.gems) end
	local across, down = gems, 1
	r.gemsWide, r.gemsTall = across * m.gemPitch - m.gemGap, down * m.gemPitch - m.gemGap
	c.gemsAcross, c.gemsCount = across, gems   -- for previews
	r.gems = present.gems and shown.essential ~= false
	-- Stances and utility cooldowns. tilesW is the width of what shows now and sets where the plate ends. tilesRoom
	-- includes hidden utility cooldowns and sets the positions, so nothing moves when a fight starts.
	-- `~= false`: a row that hasn't been measured (nil, as in previews) counts as shown.
	local forms = now.forms or 0
	c.stanceWidth = (present.stances and forms > 0 and now.shown.stances ~= false) and (forms * m.tilePitch - m.tileGap) or 0
	local room = (present.utility and utilityAcross > 0) and (utilityAcross * m.tilePitch - m.tileGap) or 0
	r.utility, r.utilityRoom = shown.utility ~= false and room or 0, room
	r.tilesTall = (room > 0 and utilityDown or 1) * m.tilePitch - m.tileGap
	local function Both(utility) return c.stanceWidth + utility + ((c.stanceWidth > 0 and utility > 0) and m.clear or 0) end
	r.tilesW, r.tilesRoom = Both(r.utility), Both(room)
	-- buffsSpan has room for every tracked buff. buffsWide reaches from the first buff that's up to the last.
	r.count = now.tracked or 0
	c.buffsSpan = r.count > 0 and (r.count * m.buffPitch - m.buffGap) or 0
	local places = L.BUFF_PLACES
	if wide.buffs and (tall.buffs or 0) > 0 then
		places = max(1, Round((wide.buffs / tall.buffs * m.buffBase + BUFF_GAP) / (m.buffBase + BUFF_GAP)))
	end
	r.buffsWide = places * m.buffPitch - m.buffGap
	r.buffH = m.buff
	r.buffsUp = present.buffs and r.count > 0
	r.blades = now.blades and true or false
	r.bladesW, r.bladesH = m.bladesW + 2 * m.slot, m.bladesH + 2 * m.slot
	r.displayH = m.health + m.seam + m.power + ((now.altH or 0) > 0 and (m.seam + m.power) or 0)
	r.span = m.displayW + 2 * m.frame   -- the width of health and power with their border
	-- The hand row pushes the rows below it down. The stance and totem bars can't move in combat, so with those
	-- Swing.lua opens the row as the fight starts and keeps it open to the end. A cast takes over from the swing timer.
	r.cast = present.cast and now.casting == true
	r.swing = present.swing and now.swinging == true and not r.cast
	r.open = r.cast or r.swing
	r.hands = now.hands == 2 and 2 or 1
	return r
end

-- How far a second row of utility cooldowns reaches below the first.
function L.Hang(m, tall)
	return max(0, (tall or 0) - m.tile)
end

-- Places health and power with their top at `y`. Returns their bottom, or `y` when they're off.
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

-- Fills in c.rects and places the hand row (cast bar or swing timer): an icon on the left, then the bar. The row is
-- joined under health and power (c.castJoin), or in a separate frame at c.blockTop when those are off.
-- c.grown: the caller has already made room for the open row.
function L.Finish(c, r, box, blades)
	local m, present = c.m, c.present
	local s = m.slot
	local tilesRight = c.utilityLeft + r.utility
	local ub = c.utilityRow or c.row
	local tilesBottom = min(c.row, ub)
	local stances = c.stanceWidth > 0 and { c.stancesLeft, c.row, c.stancesLeft + c.stanceWidth, c.row + m.tile } or nil
	local tl = (stances and r.utility == 0) and stances[1] or c.utilityLeft
	local tr = stances and stances[3] or tilesRight
	local tilesTop = c.row + m.tile
	-- With the utility cooldowns on top, `tiles` goes round them only.
	if c.swapped then tl, tr, tilesBottom, tilesTop = c.utilityLeft, tilesRight, ub, ub + max(r.tilesTall, m.tile) end
	c.rects = {
		box = box,
		gems = { c.gemsLeft - s, c.gems - s, c.gemsLeft + r.gemsWide + s, c.gems + r.gemsTall + s },
		blades = blades,
		display = { c.displayLeft, c.bars, c.displayLeft + m.displayW, c.bars + r.displayH },
		stances = stances,
		utility = { c.utilityLeft, ub, tilesRight, ub + max(r.tilesTall, m.tile) },
		tiles = { tl - s, tilesBottom - s, tr + s, tilesTop + s },
		buffs = { c.buffsRight - r.buffsWide, c.buffs, c.buffsRight, c.buffs + r.buffH },
	}
	local F, H = m.frame, m.castH
	local bl = c.displayLeft - F
	local br = bl + m.displayW + 2 * F
	local joined = c.castJoin and present.display
	-- The hand row's top, and how much taller the plate gets when it opens.
	local top = joined and (c.bars - m.seam) or (c.blockTop - F)
	local grow = c.held and 0 or joined and (m.seam + H) or (H + 2 * F + m.tight)
	c.castIn = joined and "block" or "own"
	c.cast = top - H
	c.castLeft = bl + F + H + m.seam
	c.castWidth = br - F - c.castLeft
	c.castHeight, c.castSide, c.castGap = H, H, m.seam
	c.rects.cast = { bl, c.cast - F, br, joined and top or (top + F) }
	-- The swing timer: weapon icon, then the bar. With two weapons the off hand mirrors it from the right end.
	if present.swing then
		local il, ir, y0, y1, seam, left = bl + F, br - F, c.cast, c.cast + H, m.seam, c.castLeft
		local hand = { icons = { { il, y0, il + H, y1 } }, bars = {}, seams = { { il + H, y0, left, y1 } } }
		if r.hands == 2 then
			-- Both bars stay the same width. An odd pixel goes in the gap between them.
			local inner = ir - H - seam - left
			local wide = Half(inner - seam)
			local gap = inner - 2 * wide
			local mid = left + wide
			hand.bars[1] = { left, y0, mid, y1 }
			hand.bars[2] = { mid + gap, y0, ir - H - seam, y1 }
			hand.seams[2] = { mid, y0, mid + gap, y1 }
			hand.seams[3] = { ir - H - seam, y0, ir - H, y1 }
			hand.icons[2] = { ir - H, y0, ir, y1 }
		else
			hand.bars[1] = { left, y0, ir, y1 }
		end
		c.hand = hand
		c.rects.swing = { il, y0, ir, y1 }
	end
	c.casting, c.swinging = r.cast, r.swing
	if r.open and not c.grown then box[2] = box[2] - grow end
	c.restFoot = r.open and (box[2] + grow) or box[2]
	c.castFoot = c.restFoot - grow
	c.low = min(c.restFoot, c.castFoot)
	-- Without health and power, count what hangs below the plate too, so an open row never overlaps the action bars.
	if not joined and c.hangs then c.low = min(c.low, r.open and c.hangs or (c.hangs - grow)) end
	c.foot = box[2]
	return c
end

-- Places every row of the cooldown manager:
--   top row      essential cooldowns on the left; a rogue's combo points, or else tracked buffs, on the right
--   middle       health and power, then the cast bar or swing timer
--   bottom row   utility cooldowns on the left; stances or totems on the right, with a rogue's tracked buffs beside them
-- The top and bottom rows sit half outside the plate. The plate's width never changes.
-- Without health and power (`held`) the hand row is under both rows instead, and only it gets a plate (Cockpit.lua). It
-- keeps its room while it's closed, so no icon moves when a cast starts or ends. The cooldowns are centered over it,
-- unless something at the row's right end needs the room. Without NewPlaces(now) the hand row is between the two rows, and
-- both start at the left end, as in version 6.3.0.
-- Tracked buffs that don't fit beside their neighbours shrink a little, then move to a separate row on top. They come
-- and go during a fight, so they never change the plate's shape.
-- With T.db.rowOrder on "utility" (c.swapped) the essential and the utility cooldowns swap rows. A second row of utility
-- cooldowns reaches up from the top row then, instead of hanging below the bottom row.
function L.Seated(now, top)
	local c, m = L.Begin(now, top)
	local rest = now.resting and Rest.Grid(m, c.top) or nil
	c.rest = rest
	local present = c.present
	local P, G, CL = m.pad, m.tight, m.clear
	local W = m.displayW + 2 * m.frame
	local cl = c.x - W / 2
	local cr = cl + W
	local forms = now.forms or 0
	local swapped = T.db.rowOrder == "utility"
	c.swapped = swapped or nil
	-- What tracked buffs share a row with, so they can be centred beside it.
	local beside = (now.blades and true or false) ~= swapped and "tile" or "gem"
	local bladesRoom = now.blades and (m.bladesW + 2 * m.slot + CL) or 0
	local fit = { tiles = W, buffs = W, gems = W - bladesRoom }
	if swapped then
		fit.tiles = W - bladesRoom
		fit.gems = W - ((present.stances and forms > 0) and (forms * m.tilePitch - m.tileGap + CL) or 0)
	end
	local r = L.Lines(c, now, fit)
	L.Even(m, "buff", m[beside])
	r = L.Lines(c, now, fit)
	-- Tracked buffs that don't fit beside the essential cooldowns (or in a rogue's bottom row) get a separate row.
	local taken = r.blades and r.tilesRoom or (present.gems and r.gemsWide or 0)
	if swapped then
		taken = r.utilityRoom
		if r.blades then
			local gems = present.gems and r.gemsWide or 0
			taken = gems + c.stanceWidth + ((gems > 0 and c.stanceWidth > 0) and CL or 0)
		end
	end
	local room = W - taken - (taken > 0 and CL or 0)
	local share = r.buffsUp and (c.buffsSpan <= room or L.Squeeze(m, "buff", r.count, room, L.SQUEEZE.share, m[beside]))
	if share then r = L.Lines(c, now, fit) end
	local topShare, footShare = share and not r.blades, share and r.blades
	local own = r.buffsUp and not share
	local centered = NewPlaces(now)
	local held = centered and not present.display and (present.cast or present.swing) and (present.gems or present.tiles) and true or false
	-- Whether the cooldowns in the top and the bottom row are centered. Tracked buffs at the right end have to fit beside
	-- them.
	local middle = held and not r.blades and (not topShare or c.buffsSpan <= Half(W - (swapped and r.utilityRoom or r.gemsWide)) - CL)
	local middleFoot = held and not r.blades and forms == 0 and not now.totems
	-- How far the box reaches past the rows while `held`. With the tracked bars joined to it a plate is drawn there.
	local rim = present.bars and P or m.seam
	local left, right = cl - P, cr + P
	-- Top row. `band` is its height with everything in it, `shows` only what's up now and not counting buffs. The plate's
	-- edge follows `shows`.
	-- topH: the height of its cooldowns' icons. topOn, topUp: whether it has cooldowns, and whether they show now.
	local topH, topOn, topUp = m.gem, present.gems, r.gems
	if swapped then topH, topOn, topUp = m.tile, present.utility and r.utilityRoom > 0, r.utility > 0 end
	local band = max(topOn and topH or 0, topShare and r.buffH or 0, r.blades and r.bladesH or 0)
	local shows = max(topUp and topH or 0, r.blades and r.bladesH or 0)
	local y, edge, blades = c.top, nil, nil
	c.gemsLeft, c.gems = middle and c.x - Half(r.gemsWide) or cl, y - m.gem
	local upper = y - topH   -- the bottom of the top row's cooldowns
	c.buffsIn, c.buffsRight, c.buffs = "top", cr, c.top
	if band > 0 then
		local foot = y - band
		if shows > 0 then edge = y - Half(band) end
		upper = foot + Half(band - topH)
		c.gems = upper
		if r.blades then
			c.blades = cr - m.slot
			local by = foot + Half(band - m.bladesH)
			blades = { c.blades - m.bladesW, by, c.blades, by + m.bladesH }
		end
		if topShare then c.buffs = foot + Half(band - r.buffH) end
		y = foot - (held and m.gemGap or G)
	end
	if band == 0 then y = y - P end
	edge = edge or (y + P)
	-- Buffs in a separate row go above everything. The gap leaves room for the glow around a ready cooldown.
	local stand = topUp and (upper + (swapped and max(r.tilesTall, m.tile) or r.gemsTall)) or (shows > 0 and c.top or edge)
	if held and shows > 0 then edge = max(stand, blades and blades[4] or stand) + rim end
	if own then c.buffsIn, c.buffs = "above", stand + CL end
	local blockTop = y
	y = L.Stand(c, r, y)
	c.blockTop = blockTop
	-- Make room for the hand row while it's open.
	c.castJoin = present.display
	if r.open and not held then
		y = y - (c.castJoin and (m.seam + m.castH) or (m.castH + 2 * m.frame))
		c.grown = true
	end
	if y ~= blockTop then y = y - G end
	-- Bottom row. A second row of utility cooldowns hangs below the first.
	local first = m.tile
	local hang = (present.tiles and r.tilesRoom > 0) and L.Hang(m, r.tilesTall) or 0
	local ride = (present.tiles and r.tilesRoom > 0) and first or 0
	local footShows = (present.tiles and r.tilesW > 0) and first or 0
	if swapped then
		local stances = c.stanceWidth > 0 and first or 0
		hang, ride, footShows = 0, max(present.gems and m.gem or 0, stances), max(r.gems and m.gem or 0, stances)
	end
	local footH = max(ride, footShare and r.buffH or 0)
	local hug = (y ~= blockTop and y + G or y) - P   -- the plate's bottom when there's no bottom row
	-- Placed by how many stances you have, shown or not, so the stance bar is in the right place when it appears.
	c.utilityLeft = middleFoot and c.x - Half(r.tilesRoom) or cl
	if swapped then
		c.utilityLeft = middle and c.x - Half(r.utilityRoom) or cl
		c.gemsLeft = middleFoot and c.x - Half(r.gemsWide) or cl
		c.gems = footH > 0 and (y - footH + Half(footH - m.gem)) or (y - m.gem)
	end
	c.stancesLeft = cr - max(c.stanceWidth, forms > 0 and (forms * m.tilePitch - m.tileGap) or 0)
	c.totemsRight = cr
	if footH > 0 then
		c.row = y - footH + Half(footH - first)
		if footShare then
			c.buffsIn = "foot"
			c.buffsRight = c.stancesLeft - (c.stanceWidth > 0 and CL or 0)
			c.buffs = y - footH + Half(footH - r.buffH)
		end
		c.foot = footShows > 0 and (y - Half(footH)) or hug
		-- A hidden row counts too, so hiding or showing it moves nothing here.
		c.hangs = (centered or footShows > 0 or footShare or hang > 0) and (y - footH - hang) or nil
	else
		c.row = y - m.tile
		c.foot = hug
	end
	c.utilityRow = swapped and upper or c.row - hang
	if held then
		c.held, c.grown, c.rim = true, true, rim
		c.blockTop = (footH > 0 and y - footH - hang or y + m.gemGap) - m.apart
		c.foot = c.blockTop - m.castH - 2 * m.frame - rim
		-- A cast outside a fight shows over the stance bar's resting place.
		local lift = rest and max(0, rest.foot + rest.tile + G - c.foot) or 0
		c.blockTop, c.foot = c.blockTop + lift, c.foot + lift
		c.hangs = c.foot
	end
	-- Buffs count here even when none are up, so what's above doesn't move.
	c.above = max(stand, (own or topShare) and (c.buffs + r.buffH) or stand) + CL
	c.shows = { gems = r.gems, utility = r.utility > 0, buffs = r.buffsUp }
	return L.Finish(c, r, { left, c.foot, right, edge }, blades)
end

-- Places the tracked bars' panel beside the plate, on the c.barsSide side. The first bar lines up with the health bar,
-- and more bars stack upward.
function L.Flap(c, now)
	local present, m = c.present, c.m
	if not present.bars then
		c.barsLeft, c.barsFoot, c.rects.bars, c.rects.barsWing, c.rects.rib, c.barsUp = nil, nil, nil, nil, nil, nil
		return
	end
	local box, wide = c.rects.box, now.wide or {}
	local up = wide.bars and ((now.count or {}).bars or max(1, Round((now.viewer.bars + BAR_GAP) / K.BAR_PITCH))) or 2
	-- Room for every bar you track, for L.Beside and L.Home.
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

-- Finds free room for the tracked bars when they aren't joined to the cooldown manager.
function L.Beside(c, now)
	if now and now.alone then return ns.Parts.AloneBars(now, c) end
	return ns.Parts.ClassicBars(Console.Build(now), now, c)
end

-- Moves the tracked bars' rect `r` to where you dragged it, kept on screen. ns.char.barsAt is { left from the screen's
-- middle, top, bottom }. Bars that grow up keep their bottom edge there, others their top.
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

-- Puts the tracked bars' panel at `r`, apart from the cooldown manager. grow: "up" fills it from the bottom, "down" from
-- the top.
function L.Home(c, r, grow)
	local ppu = c.ppu or 1
	r = { Round(r[1] * ppu) / ppu, Round(r[2] * ppu) / ppu, Round(r[3] * ppu) / ppu, Round(r[4] * ppu) / ppu }
	local pad = Console.BarsPad(c, ppu)
	c.rects.barsWing, c.rects.rib, c.barsApart, c.barsGrow = r, nil, true, grow == "up" and "up" or "down"
	c.barsLeft, c.barsFoot, c.barsTop = r[1] + pad, r[2] + pad, r[4] - pad
	c.barsWidth = r[3] - r[1] - 2 * pad
	c.rects.bars = { c.barsLeft, c.barsFoot, r[3] - pad, c.barsTop }
end

-- Places ShyTip's ping and marker buttons on the end of the plate that has no tracked bars. As many rows as fit:
--   three   the pings, then two rows of four markers
--   two     pings two by two, with the markers beside them
--   one     all twelve in a line
-- c.strip.at has each button's top left corner, counted from the strip's: the four pings, then the markers.
function L.Bay(c)
	local m, box = c.m, c.rects.box
	local P = m.pad
	-- restFoot, so a cast doesn't change the strip.
	local foot = c.restFoot or box[2]
	local tall = max(box[4] - foot, m.cellLeast + 2 * P)
	local inner = tall - 2 * P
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
	-- A few spare pixels go in the gaps. With more than that, the grid is centred.
	local down = 0
	if rows > 1 and spare / (rows - 1) <= m.tight then
		gap = gap + spare / (rows - 1)
	else
		down = Half(spare)
	end
	local columns = S.columns[rows]
	local pings = S.pingColumns[rows]                         -- columns used by pings
	local apart = rows == most and 0 or max(0, P - gap)       -- extra gap between pings and markers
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

-- Converts a plan from pixels to UI units. A new position or size in the plan has to be listed here.
local PLACED = { "x", "top", "gemsLeft", "blades", "utilityLeft", "stancesLeft", "totemsRight", "castLeft", "buffsRight",
	"displayLeft", "barsLeft", "gems", "bars", "row", "utilityRow", "cast", "castFoot", "restFoot", "low", "hangs", "above",
	"buffs", "foot", "rim", "barsFoot", "barsPad", "castWidth", "castHeight", "castSide", "castGap", "buffsSpan", "stanceWidth" }
local MEASURES = { "pad", "tight", "apart", "clear", "slot", "frame", "rib", "seam", "displayW", "health", "power", "gem", "gemGap",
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

-- Makes cooldown manager plans, and caches the last few (memo).
local Vessel = { same = 1e-6, stood = {}, memo = {}, MOST = 12, gen = 0, at = 0 }

function Vessel.Make(now, at)
	local c = L.Seated(now, at)
	c.barsSide = L.BarsSide(now)
	L.Flap(c, now)
	L.Bay(c)
	return L.Units(c)
end

-- A copy of a cached plan that callers can change without touching the cached one. The `rects` table is new, but
-- the rects inside are shared, so replace a rect instead of editing it. `meta` is { __index = the cached plan }.
function Vessel.Copy(c, meta)
	local rects = {}
	for k, r in pairs(c.rects) do rects[k] = r end
	return setmetatable({ rects = rects }, meta)
end

function Vessel.Forget()
	wipe(Vessel.memo)
	Vessel.at = 0
end

-- Plans the cooldown manager with its lowest edge at `base`. We can't know its height before planning it, so this may
-- plan twice: once to measure, once in place. It starts from the last top that worked, so usually once is enough.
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
	-- If its height setting already puts it there, use that unchanged.
	local own = Round(floor(now.height * T.db.cockpit / 100 + 0.5) * c.ppu) / c.ppu
	if abs(own - drop - base) <= Console.HAIR then return Made(now) end
	local want = base + drop
	if abs(want - guess) < Vessel.same then return c end
	stood[key] = want
	return Made(now, want)
end

-- The height of a whole cooldown manager below its top, in UIParent units: every row at its largest icon size, with the
-- cast row open. A druid's has the mana bar shown in forms too. Doesn't depend on which rows show now.
function Vessel.Drop(now)
	local m = L.Grid(now)
	return L.Depth(m) / m.ppu
end

-- With no cooldowns shown, puts the stance bar on top of the action bars at the left end, and totems at the right.
-- c.lip is the top edge they sit on: the action bars', or your unit frames' if those are on the bars.
-- c.rects.box isn't changed: the cast bar, swing timer and tracked buffs are still placed by it.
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
	c.stancesOff = true
end
-- Puts the stance bar, or a shaman's totems, in the place `at` that a layout has for it, whatever the cooldown manager
-- shows. side: "right" lines the stances up with the place's right edge, "middle" centers them, otherwise the left one.
-- c.stancesOff: the stance bar isn't on the cooldown manager's plate. Bare.Lip sets it too.
function Bare.Set(c, now, at, side)
	local ppu, m, forms = c.ppu or 1, c.m, now.forms or 0
	local function Snap(v) return Round(v * ppu) / ppu end
	local wide = forms * (m.tile + m.tileGap) - m.tileGap
	local left = side == "right" and at[3] - wide or side == "middle" and (at[1] + at[3] - wide) / 2 or at[1]
	c.stancesLeft, c.stancesRow, c.totemsRight = Snap(left), Snap(at[2]), Snap(at[3])
	c.rects.stances = forms > 0 and { c.stancesLeft, c.stancesRow, c.stancesLeft + wide, c.stancesRow + m.tile } or nil
	c.stancesOff = true
end

-- The cache for the current plan. L.Plan measures the screen each time and only plans again if something changed.
-- The cooldown manager also depends on things that aren't in `now` (Kept.Outside), so Kept.Check compares those too.
--   now, seen   what the current plan was made from, and a copy to compare with
--   g, c        the plan, and the cooldown manager's plan
--   fight       the cooldown manager's plan with the rows that only show in combat
--   gen         goes up whenever the plan or anything it depends on changes
local Kept = { out = {}, look = {}, n = 0, held = {}, DEEP = 6, spare = {}, top = {}, NONE = {} }
-- The Kept.Outside entries that change the cooldown manager itself, by index. Keep in step with Kept.Outside.
Kept.VESSEL = { 7, 8, 14, 15, 16, 17 }

-- Only plans for the current screen are cached, not previews.
function Vessel.Keeps(now)
	return now ~= nil and (now == Kept.now or (now == Kept.shown and Kept.shownOf == Kept.now))
end

-- Whether everything a cached plan read is the same in `now`.
function Vessel.Same(e, now)
	if e.now == now then return true end
	local was, Alike = e.now, Kept.Alike
	for k in pairs(e.reads) do
		if not Alike(now[k], was[k], 1) then return false end
	end
	return true
end

-- Returns a cooldown manager plan, from the cache if possible. Each cached plan remembers which fields of `now` it read,
-- so an unrelated change (the minimap moved, someone joined your group) doesn't cost a new one.
-- Kept.Current raises Vessel.gen when a setting changes, which drops them all.
function Vessel.Made(now, at)
	if not Vessel.Keeps(now) then return Vessel.Make(now, at) end
	local memo, gen = Vessel.memo, Vessel.gen
	for i = 1, #memo do
		local e = memo[i]
		if e.at == at and e.gen == gen and Vessel.Same(e, now) then return Vessel.Copy(e.c, e.meta) end
	end
	-- This stand-in for `now` records every field that's read.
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

-- Whether two values are equal. Plain tables are compared by content. Secret values never count as equal.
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

-- The name of the first field that changed, for the debug log.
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

-- Like Kept.Copy, but reuses the tables of an older copy.
function Kept.Into(into, a, depth)
	if type(a) ~= "table" or getmetatable(a) or depth > Kept.DEEP then return a end
	if type(into) ~= "table" or getmetatable(into) or into == a then into = {} end
	for k, v in pairs(a) do into[k] = Kept.Into(rawget(into, k), v, depth + 1) end
	for k in pairs(into) do
		if rawget(a, k) == nil then into[k] = nil end
	end
	return into
end

-- Fills `into` with everything else the cooldown manager's plan depends on. Returns how many values.
-- Kept.VESSEL refers to these by index.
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
	local flap = ns.Cockpit and ns.Cockpit.flap
	into[14], into[15], into[16], into[17] = Shy.UI.LookBorder(flap and flap.shyLook)
	n = 17
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, Kept.top)
	for _, each in ipairs(top or Kept.NONE) do
		into[n + 1], into[n + 2], into[n + 3] = each.y, each.width, each.height
		n = n + 3
	end
	return n
end

-- Drops the cached cooldown manager plans if your settings, the pieces you've taken out or anything in Kept.Outside
-- changed.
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
	local moved = not heldSame
	for _, i in ipairs(Kept.VESSEL) do
		if look[i] ~= Kept.out[i] then moved = true end
	end
	if moved then Vessel.gen = Vessel.gen + 1 end
	Kept.look, Kept.out, Kept.n = Kept.out, look, n
	Kept.c, Kept.fight = nil, nil
	Kept.gen = (Kept.gen or 0) + 1
end

-- A number that changes whenever the current plan does, for other caches to compare with. nil for a preview's plan.
function L.KeptAt(now)
	if now == nil or now ~= Kept.now then return nil end
	Kept.Check(now)
	return Kept.gen
end

-- Runs Kept.Current, at most once per pass (Console.Pass) or per L.Plan call in a frame.
function Kept.Check(now)
	local pass = Console.pass
	if pass.now ~= nil and pass.now == now and pass.checked then return end
	local at = GetTime()
	if Kept.checked == Kept.asked and Kept.checkedAt == at then return end
	Kept.Current()
	Kept.checked, Kept.checkedAt = Kept.asked, at
	if pass.now ~= nil and pass.now == now then pass.checked = true end
end

-- The last few plans before the current one, newest first. The screen often goes back to how it was a moment ago (a cast
-- ends, Edit Mode closes), and then we can reuse the old plan.
Kept.shelf = { MOST = 3 }

-- Puts the current plan on the shelf and drops the oldest. Returns the oldest one's `seen` table, to reuse.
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

-- Swaps in a plan from the shelf if one matches. Returns whether it did.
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

-- The game's preset Edit Mode layouts. Cached because the game copies all of them on every call (about 77 KB).
-- Don't change what this returns.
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
	Kept.shown, Kept.shownOf, Kept.room = nil, nil, nil
	Kept.presets.list = nil
	Vessel.Forget()
	Console.kept.now, Console.kept.g = nil, nil
	for i = 1, Kept.shelf.MOST do Kept.shelf[i] = nil end
end
if Shy.Memory then
	Shy.Memory.Cache("ShyDock: the plan kept", Kept.Forget, function() return (Kept.now and 1 or 0) + #Kept.shelf + #Vessel.memo end)
end

-- Plans the cooldown manager for the layout in `now`. top: plan it at this height instead.
local function Cockpit(now, top)
	now.present = now.present or L.Present(now)
	local set = ns.Places and ns.Places.For(now)
	if set then
		-- Everything hangs from one top, whichever rows show.
		if not top and T.db.cockpit == T.defaults.cockpit then top = set.cooldowns[2] + Vessel.Drop(now) end
		local c = Vessel.Made(now, top)
		c.set = set
		if c.bare then
			Bare.Lip(c, now)
			-- Centered in the cooldown manager's place, which is free then. The left end of the bars isn't: the focus frame
			-- or the player frame is over it in many layouts.
			if NewPlaces(now) then Bare.Set(c, now, { set.cooldowns[1], c.stancesRow, set.cooldowns[3] }, "middle") end
		end
		if set.stances then Bare.Set(c, now, set.stances, set.stances.side) end
		if now.resting then Rest.Set(c, now) end
		if c.rects.barsWing and (Console.ROLES[now.style] or not T.db.joined) then
			local grow = set.tracked.grow
			L.Home(c, L.Moved(set.tracked, now, grow), grow)
		end
		return c
	end
	-- In the layouts from Console.ROLES it sits just above the action bars, whatever its height setting.
	local role = not now.alone and Console.ROLES[now.style]
	if role then
		local g = Console.Build(now)
		local c
		if top then
			c = Vessel.Made(now, top)
		else
			local foot = max(g.housing.top, g.rack and g.rack.top or 0) + CLEAR
			-- Some layouts put it higher, at your character's feet.
			if g.role and g.role.cockpit then foot = max(foot, now.height / 2 + g.role.cockpit * g.k) end
			-- With the minimap at the bottom middle, it goes above the minimap.
			if g.x and g.low then foot = max(foot, g.low[4] + CLEAR) end
			-- role.middle puts it between two blocks of bars. If it's too wide for that, it goes above them.
			if g.role and g.role.middle and g.x then
				c = Vessel.Stood(now, g.housing.bottom + CLEAR)
				local box = c.rects.box
				if max(abs(box[1]), abs(box[3])) > -g.housing.right - CLEAR then c = Vessel.Stood(now, foot) end
			else
				c = Vessel.Stood(now, foot)
			end
		end
		if c.bare then Bare.Lip(c, now) end
		-- The tracked bars always get a separate place here. Planned with the combat rows showing, as Arrange.lua does
		-- for the unit frames, so the two never overlap.
		if c.rects.barsWing then
			local fight = (rawget(now, "fight") and not top) and c or L.Fighting(now)
			local plan = ns.Parts.Role(g, now, fight, ns.Parts.ThreatPiece())
			if plan and plan.bars then L.Home(c, L.Moved(plan.bars, now, plan.barsGrow), plan.barsGrow) end
		end
		return c
	end
	-- At the default height, sit just above the unit frames, or above the game's bars on a layout that isn't ours. A height
	-- you picked yourself is kept.
	local base
	if not top and T.db.cockpit == T.defaults.cockpit then
		if now.alone then
			base = now.gameBars + CLEAR
		elseif (now.plates or 0) > 0 then
			base = Console.Build(now).housing.top + now.rise + CLEAR
		end
	end
	local c = base and Vessel.Stood(now, base) or Vessel.Made(now, top)
	-- Three rows of bars on a small screen can reach the default height. Move it up if so.
	if not base and not top and not now.alone and T.db.cockpit == T.defaults.cockpit then
		local roof = Console.Build(now).housing.top
		if c.low < roof - Console.HAIR then c = Vessel.Stood(now, roof + CLEAR) end
	end
	if c.bare then Bare.Lip(c, now) end
	-- "Bars and pings on it" (T.db.joined) keeps the tracked bars joined to it. Otherwise they get a separate place.
	if c.rects.barsWing and not T.db.joined then
		local fight = (rawget(now, "fight") and not top) and c or L.Fighting(now)
		L.Home(c, L.Moved(L.Beside(fight, now), now, "up"), "up")
	end
	return c
end

-- The cooldown manager's plan with the rows that only show in combat.
local function KeptFight(now)
	if now ~= Kept.now then return Cockpit(L.Shown(now)) end
	Kept.Check(now)
	if not Kept.fight then
		-- Reuse the same view, because Vessel.Keeps only recognises this one.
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

-- Returns a view of `now` with the combat rows showing. all: also show a cast, for previews.
function L.Shown(now, all)
	local shown = {}
	for key, value in pairs(now.shown or {}) do shown[key] = value end
	for key in pairs(HIDES) do
		if (now.wide or {})[key] then shown[key] = true end
	end
	-- `fight` stops Cockpit from calling L.Fighting again. With no cooldown rows the stance bar rests in a fight too.
	local view = setmetatable({ shown = shown, casting = all and true or nil, fight = true,
		resting = now.bare and now.resting or false }, { __index = now })
	Kept.views[view] = now
	return view
end
-- The `now` a view was made from, or nil if it isn't one. Console.Build gives both the same plan.
Kept.views = setmetatable({}, { __mode = "k" })
function L.ShownOf(view) return Kept.views[view] end

-- Where a piece goes: anchor point, x, y. nil if the plan has no place for it. Used by both the saved layout (PLACES)
-- and live moves (Move.lua).
local function Seat(key, c)
	if key == "display" then return "BOTTOMLEFT", c.displayLeft, c.bars end
	if key == "essential" then return "BOTTOMLEFT", c.gemsLeft, c.gems end
	if key == "stances" then return "BOTTOMLEFT", c.stancesLeft or c.displayLeft, c.stancesRow or c.row end
	if key == "utility" then return "BOTTOMLEFT", c.utilityLeft, c.utilityRow or c.row end
	if key == "totems" and c.totemsMiddle then return "BOTTOM", c.totemsMiddle, c.stancesRow end
	if key == "totems" then return "BOTTOMRIGHT", c.totemsRight or (c.displayLeft + DISPLAY_W), c.stancesRow or c.row end
	if key == "cast" then return "BOTTOMLEFT", c.castLeft, c.cast end
	if key == "buffs" then return "BOTTOMRIGHT", c.buffsRight, c.buffs end   -- they grow leftward
	if key == "bars" then
		if not c.barsLeft then return nil end
		-- The game's frame keeps empty slots for hidden bars, so shift it until the bars that show are in place: the
		-- lowest at the bottom, or with "down" the highest at the top.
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

-- L.Cockpit, cached for the current plan (Kept) and for the length of a pass (Console.Pass).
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
L.BOX = { w = BOX_W, h = EDGE_H }

-- The least number of icons L.FullRoom makes room for in each row. With 8 essential cooldowns the tracked buffs no longer
-- fit beside them and get a separate row above.
L.FULL = { essential = 8, utility = 8, buffs = 3 }

-- A view of `now` with every switched-on row showing and the cast bar's row open.
-- least: the fewest icons per row (L.FULL), or nil for the ones the character has.
local function Filled(now, least)
	local wide = setmetatable({}, { __index = now.wide })
	local tall = setmetatable({}, { __index = now.tall })
	local count = setmetatable({}, { __index = now.count })
	for _, def in ipairs(ROWS) do
		if least and HIDES[def.key] then
			local n = max(count[def.key] or 0, least[def.key])
			local gap, limit = def.gap or TILE_GAP, def.limit
			local pitch = def.height + gap
			wide[def.key] = min(n, limit) * pitch - gap
			tall[def.key] = math.ceil(n / limit) * pitch - gap
			count[def.key] = n
		elseif def.key == "bars" and (now.barsTracked or 0) > 0 then
			wide.bars, count.bars = wide.bars or BAR, now.barsTracked
		end
	end
	local alt = now.class == "DRUID" and now.present.display and BARS_GAP + POWER or now.altH
	return setmetatable({ wide = wide, tall = tall, count = count, shown = {}, casting = true, swinging = true, fight = true, resting = false,
		altH = alt, tracked = max(now.tracked or 0, least and least.buffs or 0) }, { __index = now })
end

-- The rect the cooldown manager can fill at its present place and settings: every joined part that is switched on, full
-- rows (L.FULL, or more if the character has more), all tracked buffs up and the cast bar's row open. Edit Mode uses it
-- for the outline. It doesn't depend on what shows now, and no piece is placed by it.
-- now, c: the plan's input and the plan (L.Plan, L.Cockpit). Returns left, bottom, right, top: x from the screen's
-- middle, y from its bottom.
function L.FullRoom(now, c)
	local kept = Kept.room
	-- Kept.gen changes with every setting and part the room depends on.
	if kept and now == Kept.now and kept.now == now and kept.gen == Kept.gen and kept.top == c.top then
		return kept[1], kept[2], kept[3], kept[4]
	end
	local loose = ns.char.loose
	local box = c.rects.box
	local l, b, r, t = box[1], box[2], box[3], box[4]
	local function Add(x1, y1, x2, y2) l, b, r, t = min(l, x1), min(b, y1), max(r, x2), max(t, y2) end
	local function AddRect(rect) if rect then Add(rect[1], rect[2], rect[3], rect[4]) end end
	-- Twice, because full rows can get smaller icons (L.Squeeze) than the character's rows, and are less tall then.
	for i = 1, 2 do
		local f = Vessel.Make(Filled(now, i == 2 and L.FULL or nil), c.top)
		local on, rects = f.present, f.rects
		AddRect(rects.box)
		Add(rects.box[1], f.low, rects.box[3], rects.box[4])
		if on.gems and not loose.essential then AddRect(rects.gems) end
		if on.utility and not loose.utility then AddRect(rects.utility) end
		if not c.stancesOff and not loose.stances then AddRect(rects.stances) end
		if on.display and not loose.display then AddRect(rects.display) end
		if on.cast or on.swing then AddRect(rects.cast) end
		if on.buffs and not loose.buffs and f.buffsSpan > 0 then
			Add(f.buffsRight - f.buffsSpan, f.buffs, f.buffsRight, f.buffs + f.m.buff)
		end
		AddRect(rects.blades)
		if on.bars and not c.barsApart and ((now.barsTracked or 0) > 0 or now.shown.bars) then AddRect(rects.barsWing) end
	end
	if now == Kept.now then Kept.room = { l, b, r, t, now = now, gen = Kept.gen, top = c.top } end
	return l, b, r, t
end
L.BARS = { health = HEALTH, power = POWER, gap = BARS_GAP }
-- Edit Mode settings for the tracked bars. Icon size scales the whole bar down to BAR_H, and the width scale undoes that
-- for the width. The game takes 4 off the padding.
-- Only save these in the layout. Setting them on BuffBarCooldownViewer itself causes taint.
L.TRACKED = { icon = BAR_H / BAR_TEMPLATE, width = BAR_TEMPLATE / BAR_H, pad = BAR_GAP + 4 }

-- Where the extra ability button and an encounter's bar go: above the cooldown manager, or beside it when there's no
-- room above or your party is there.
--   written   for the saved layout: the game's size, and always above
--   ceiling   the lowest the pieces at the top middle can reach (L.TopFloor), or nil
--   into      a table to reuse
-- Returns { x, scale, foot (the button's bottom), button = { l, b, r, t }, extra (bottom of the game's frame),
-- encounter (bottom of the encounter bar) }.
function L.Over(c, written, ceiling, into)
	if c.set then
		-- In our layouts the button's place is written. `written` only changes its size.
		local at, k = c.set.extra, written and 1 or K.EXTRA_SCALE
		local out, x, half = into or {}, (c.set.extra[1] + c.set.extra[3]) / 2, K.EXTRA_BUTTON * k / 2
		local button = out.button or {}
		button[1], button[2], button[3], button[4] = x - half, at[2], x + half, at[2] + 2 * half
		out.x, out.scale, out.foot, out.button = x, k, at[2], button
		out.extra, out.encounter = at[2] - K.EXTRA_DROP * k, at[2] + 2 * half + K.EXTRA_GAP
		return out
	end
	local k = written and 1 or K.EXTRA_SCALE * (c.scale or 1)
	-- The game's swing timers are above the cooldown manager when they're in use, so go over them.
	local theirs = not T.db.swing and C_CVar.GetCVarBool("showSwingTimer")
	local over = c.bare and Console.SEAM or K.EXTRA_OVER
	local foot = c.above + ((written or theirs) and (K.SWING + 2 * K.SWING_STEP + K.EXTRA) or over)
	if written and T.db.swing then foot = c.above + over end
	local half = K.EXTRA_BUTTON * k / 2
	local x = c.lipX or c.x
	local box = not c.bare and c.rects and c.rects.box or nil
	-- Above your party's row when that's on top of the cooldown manager.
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

-- The lowest the pieces at the top middle of the screen (Shy.Top) can reach, measured from the bottom. nil if there are
-- none.
function L.TopFloor(now)
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, Into.top)
	if not top or #top == 0 then return nil end
	local reach = 0
	for _, piece in ipairs(top) do reach = max(reach, piece.y + piece.height) end
	return now.height - reach
end

-- The functions from here to PLACES make its entries.

-- A system centred above the cooldown manager, `more` above c.above.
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

-- The Edit Mode settings that our layout sets for a piece of the cooldown manager, by key: { [setting] = true }. The next
-- save would undo a change to one of them, so Edit Mode leaves them out of the piece's panel (`hidesRow` in Move.lua).
do
	local function Set(from, names)
		local out = {}
		for _, name in ipairs(names) do
			local setting = from and from[name]
			if setting ~= nil then out[setting] = true end
		end
		return out
	end
	local row = Set(Viewer, { "Orientation", "IconSize", "IconPadding", "IconDirection", "IconLimit", "VisibleSetting" })
	-- Tracked buffs have no limit in our layout. Move.lua hides it only while they're joined, in one line.
	local buffs = Set(Viewer, { "Orientation", "IconSize", "IconPadding", "IconDirection", "VisibleSetting" })
	L.WRITES = {
		essential = row, utility = row, buffs = buffs,
		bars = Set(Viewer, { "Orientation", "IconSize", "IconPadding", "IconDirection", "VisibleSetting", "BarWidthScale", "BarContent" }),
		display = Set(Display, { "BarWidth", "HealthBarHeight", "PowerBarHeight", "Padding", "ShowBarText", "HideClassInfo", "HideAltPower" }),
		cast = Set(Enum.EditModeCastBarSetting, { "BarSize" }),
		stances = Set(BarSetting, { "Orientation", "NumRows", "IconSize", "IconPadding" }),
	}
end

-- A row of the cooldown manager. bar: the index of the stance or possess bar.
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
				-- There's room for a druid's mana bar, but not for the class bar.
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
				[Viewer.IconPadding] = Stored(entry.system, Viewer.IconPadding, (def.gap or 2) + L.VIEWER.padOff),
			}
			if Viewer.IconDirection and Enum.CooldownViewerIconDirection and Enum.CooldownViewerIconDirection.Right then
				-- For a column of bars the game reads Right as "stack up" and Left as "stack down".
				local home = def.bars and now and not now.alone and Console.ROLES[now.style] and Cockpit(now)
				local left = def.leftward or (home and home.barsApart and home.barsGrow == "down")
				out[Viewer.IconDirection] = left and Enum.CooldownViewerIconDirection.Left or Enum.CooldownViewerIconDirection.Right
			end
			if def.limit then out[Viewer.IconLimit] = Stored(entry.system, Viewer.IconLimit, def.limit) end
			if def.bars then
				-- See L.TRACKED.
				out[Viewer.BarWidthScale] = Stored(entry.system, Viewer.BarWidthScale, BAR_TEMPLATE / BAR_H * 100)
				out[Viewer.BarContent] = Enum.CooldownViewerBarContent.IconAndName
			end
			return out
		end
	end
	return entry
end

-- The XP bar or the second status bar, under the action bars and a little narrower than them.
local TRIM = 2 * Console.SEAM

local function Under(index, height)
	return {
		system = System.StatusTrackingBar, index = index, ours = true,
		place = function(g, now) return "BOTTOM", "BOTTOM", (g.span.left + g.span.right) / 2, (g.xp or 0) + height(now) end,
		settings = function(g)
			local percent = (g.span.right - g.span.left - TRIM) / MainStatusTrackingBarContainer:GetExpectedWidth() * 100
			return { [Enum.EditModeStatusTrackingBarSetting.Size] =
				Stored(System.StatusTrackingBar, Enum.EditModeStatusTrackingBarSetting.Size, percent, true) }
		end,
	}
end

-- The same two bars in gamepad mode, under the gamepad bars. below: how far under the first bar this one goes.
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

-- A side bar (side -1 left, 1 right). `index` is a function because which bar goes there depends on what's on (RackBars).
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
			local shape = Console.RackShape(g.rack, side)
			return {
				[BarSetting.Orientation] = shape.flat and Enum.ActionBarOrientation.Horizontal or Enum.ActionBarOrientation.Vertical,
				[BarSetting.NumRows] = shape.lines,   -- on a vertical bar, "rows" are columns
				[BarSetting.NumIcons] = Stored(System.ActionBar, BarSetting.NumIcons, shape.icons),
				[BarSetting.IconSize] = Stored(System.ActionBar, BarSetting.IconSize, shape.percent, true),
				[BarSetting.IconPadding] = Stored(System.ActionBar, BarSetting.IconPadding, Console.SPACING),
			}
		end,
	}
end
local function NotLocked(info) return Value(info, Enum.EditModeCastBarSetting.LockToPlayerFrame) ~= 1 end

-- Where your unit frames, group and threat meter go in a layout from Console.ROLES (P.Role in Parts.lua). nil in the
-- other layouts.
local function RolePlan(g, now)
	if g.set then return ns.Places.Role(g.set) end
	if not g.role then return nil end
	return ns.Parts.Role(g, now, L.Fighting(now))
end

-- The top left corner of the raid frames and the game's party frames.
local function GroupAt(g, now)
	local plan = RolePlan(g, now)
	if plan then return "TOPLEFT", "TOPLEFT", plan.group[1] + now.screen / 2, plan.group[4] - now.height end
	return "TOPLEFT", "TOPLEFT", CORNER + Console.RAID_TAB + Console.SEAM, -CORNER - (now.topStack or 0)
end

-- The menu and bags inside the menu's box (Console.Column), which has a written place and width.
local menuNow = { map = {} }   -- reused; the rest is read from menuNow.from
setmetatable(menuNow, { __index = function(self, key)
	local from = rawget(self, "from")
	return from and from[key]
end })
function L.MenuRows(g, now)
	if not g.set then return Console.Column(now, nil) end
	menuNow.from, menuNow.map.width, menuNow.map.height = now, g.set.menu.w, now.map.height
	local menu = g.set.menu
	local column = Console.Column(menuNow, menu[4] + Console.SEAM)
	-- Under the quests, the open menu ends at its written foot. Edit Mode saves the rows of the open one.
	local over = column.tray and ns.Places.MenuBelow(g.set) and menu[2] - column.tray[2] or 0
	return over > 0 and Console.Column(menuNow, menu[4] + Console.SEAM + over) or column
end

-- The boss frames' top right corner, from the screen's top right, and their scale.
function L.BossRoom(_, now)
	if ns.Places.For(now) then return ns.Places.Boss(now) end
	return Console.BossCorner(now.style, now.screen, now.height, now.topStack)
end

-- Where the game's default layout has a system. Don't change what it returns.
local function Preset(system, index)
	local presets = Kept.ShippedPresets()
	local info = presets and presets[1] and Find(presets[1], system, index)
	return info and info.anchorInfo
end
L.ShippedAnchor = Preset

-- One of the game's unit frames. Layouts from Console.ROLES place it. The others put it back in its default place when
-- you pick them (now.fresh), or if one of those had moved it (ns.char.roleFrames).
local function GameFrame(index, key)
	return {
		system = System.UnitFrame, index = index, ours = true,
		when = function(_, g, now) return g.set ~= nil or g.role ~= nil or ns.char.roleFrames == true or now.fresh == true end,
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

-- Everything the layout can place.
--   system, index   the Edit Mode system. index can be a function(now)
--   ours            always place it. Without this, only when you pick a layout or while you haven't moved it
--   gameBar         one of the game's action bars; skipped with ShyBars on
--   plate           part of the cooldown manager; also placed on a layout that isn't ours
--   pad             only in gamepad mode
--   since           the L.SHAPE version that added it
--   when            function(info, g, now), false to skip it
--   place           function(g, now), returns point, relativePoint, x, y, relativeTo, foot. `foot` is the bottom edge on
--                   screen, for a frame anchored to another
--   settings        function(g, now), returns its Edit Mode settings
local PLACES = {
	-- The main bar's art and page arrows would stick out of the housing.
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
	-- The game's gryphons, hidden.
	{ system = System.MainActionBarEndCap, index = Enum.EditModeMainActionBarEndCapSystemIndices.EndCapLeft, ours = true,
		gameBar = true, settings = function() return { [Enum.EditModeMainActionBarEndCapSetting.Hidden] = 1 } end },
	{ system = System.MainActionBarEndCap, index = Enum.EditModeMainActionBarEndCapSystemIndices.EndCapRight, ours = true,
		gameBar = true, settings = function() return { [Enum.EditModeMainActionBarEndCapSetting.Hidden] = 1 } end },

	-- The game stacks these on the main bar, so they have to move with it.
	Under(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar1, function() return 0 end),
	Under(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar2, function(now) return now.second end),
	PadUnder(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar1, function() return 0 end),
	PadUnder(Enum.EditModeStatusTrackingBarSystemIndices.StatusTrackingBar2, function(now) return now.second or 0 end),
	PetRow(Bar.PetActionBar),
	-- Leave Vehicle, and Request Stop on a flight. It shares the extra ability button's place, as the two never show
	-- together.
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
			-- In the lower half of the screen ShySkin flips the map above its header, so anchor by the header there.
			-- Arrange.lua makes the final adjustment (LowMap).
			local low, at = now.low, g.low
			if low and at then
				local top = at[2] > now.height / 2 and at[4] or at[2] + Console.PULL
				return "TOPRIGHT", "BOTTOMRIGHT", at[3] - now.screen / 2 + low.pastRight, top + low.pastTop
			end
			local map = now.map
			if g.set then
				local r = g.set.map
				return "TOPRIGHT", "TOPRIGHT", r[3] - now.screen / 2 + map.pastRight, r[4] - now.height + map.pastTop
			end
			return "TOPRIGHT", "TOPRIGHT", -CORNER + map.pastRight, -CORNER - (now.topStack or 0) + map.pastTop
		end,
	},
	{
		system = System.ObjectiveTracker, ours = true,
		place = function(g, now)
			if g.set then
				local r = g.set.guide
				return "TOPRIGHT", "TOPRIGHT", r[3] - now.screen / 2 - now.tracker[3], r[4] - now.height + now.tracker[2]
			end
			-- The layout is always saved as if the menu drawer were closed.
			local column = Console.Column({ screen = now.screen, height = now.height, map = now.map, column = now.column,
				drawer = now.drawer, tucked = now.drawer, topStack = now.topStack })
			return "TOPRIGHT", "TOPRIGHT", -CORNER - now.tracker[3], column.foot - now.height - K.UNDER_MAP + now.tracker[2]
		end,
	},
	{
		system = System.AuraFrame or -1, index = Enum.EditModeAuraFrameSystemIndices and Enum.EditModeAuraFrameSystemIndices.BuffFrame,
		place = function(g, now)
			if g.set then
				local r = g.set.buffs
				return "TOPRIGHT", "TOPRIGHT", r[3] - now.screen / 2, r[4] - now.height
			end
			return "TOPRIGHT", "TOPRIGHT", -CORNER - now.map.width - K.BUFFS_GAP, -K.BUFFS_TOP - (now.topStack or 0)
		end,
	},
	-- The boss frames, under the buffs. The game puts them right under its minimap, where our map and quests are.
	{
		system = System.UnitFrame, index = Enum.EditModeUnitFrameSystemIndices.Boss,
		place = function(g, now)
			local x, y = L.BossRoom(g, now)
			return "TOPRIGHT", "TOPRIGHT", x, y
		end,
	},
	-- The rows under the minimap. The bag bar's size setting scales the whole frame, offsets included, so its offsets are
	-- divided by the scale. The micro menu's only scales its buttons.
	{
		system = System.MicroMenu, ours = true,
		place = function(g, now)
			local column = L.MenuRows(g, now)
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
		place = function(g, now)
			local column, s = L.MenuRows(g, now), now.column.bags.percent / 100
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
	-- Raid frames, and the game's party frames while you use those.
	{
		system = System.UnitFrame, index = Enum.EditModeUnitFrameSystemIndices.Raid, ours = true,
		place = function(g, now)
			local room = g.set and g.set.gameraid
			if not room then return GroupAt(g, now) end
			if room.foot == 1 then return "BOTTOMLEFT", "BOTTOMLEFT", room[1] + now.screen / 2, room[2] end
			return "TOPLEFT", "TOPLEFT", room[1] + now.screen / 2, room[4] - now.height
		end,
		settings = function(g, now)
			local U = Enum.EditModeUnitFrameSetting
			local room = g.set and g.set.gameraid
			if room then
				-- One block without group titles. Sorted by group, a row of five is a group.
				local w, h, across = ns.Places.GameCell(room)
				return {
					[U.RaidGroupDisplayType] = Enum.RaidGroupDisplayType.CombineGroupsHorizontal,
					[U.SortPlayersBy] = Enum.SortPlayersBy.Group,
					[U.RowSize] = Stored(System.UnitFrame, U.RowSize, across),
					[U.FrameWidth] = Stored(System.UnitFrame, U.FrameWidth, w),
					[U.FrameHeight] = Stored(System.UnitFrame, U.FrameHeight, h),
					[U.DisplayBorder] = 0,
				}
			end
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
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Player, "player"),
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Target, "target"),
	GameFrame(Enum.EditModeUnitFrameSystemIndices.Focus, "focus"),
	-- Cooldown manager
	Seated("display"),
	Seated("essential"),
	Seated("stances", Bar.StanceBar),
	Seated("stances", Bar.PossessActionBar),   -- replaces the stance bar while you control another unit
	{ system = System.TotemActionBar, plate = true, place = function(_, now) return SeatAt("totems", now) end },
	Seated("utility"),
	{ system = System.CastBar, ours = true, plate = true, when = NotLocked,
		place = function(_, now) return SeatAt("cast", now) end,
		-- Offsets are in the bar's scale, so keep it at 100%. Cockpit.lua sets the real size.
		-- The game's cast time is only switched on when you pick a layout, so a later update keeps your choice.
		settings = function(_, now)
			local S, set = Enum.EditModeCastBarSetting, {}
			if S.BarSize and Slider(System.CastBar, S.BarSize) then
				set[S.BarSize] = Stored(System.CastBar, S.BarSize, L.CAST_SIZE)
			end
			if now.fresh then set[S.ShowCastTime] = 1 end
			return set
		end },
	Seated("buffs"),
	Seated("bars"),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.MainHand, K.SWING),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.OffHand, K.SWING + K.SWING_STEP),
	Above(System.SwingTimer, Enum.EditModeSwingTimerSystemIndices.Ranged, K.SWING + 2 * K.SWING_STEP),
	-- Extras.lua moves and shrinks these two while you play.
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

-- Whether a piece can be in the cooldown manager. Only false for a cast bar that's locked to your player frame in Edit
-- Mode.
function L.WasSeated(key)
	if key ~= "cast" then return true end
	local bar = PlayerCastingBarFrame
	return not (bar and bar:IsAttachedToPlayerFrame())
end

-- Whether a system is still where setup put it. `was` is { point, x, y, relativeTo }. Older saves have no relativeTo.
local function StillOurs(info, was)
	local anchor = info.anchorInfo
	return was and anchor and anchor.point == was[1] and (anchor.relativeTo or "UIParent") == (was[4] or "UIParent")
		and abs(anchor.offsetX - was[2]) < Console.HAIR and abs(anchor.offsetY - was[3]) < Console.HAIR
end

-- Whether a system is exactly as setup left it: same place, and same value for every setting we saved.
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

-- Writes the plan into an Edit Mode layout.
--   again   the layout is ours from an earlier setup, so what that placed can be placed again
--   keep    skip anything you've changed since (L.Update)
--   plate   only the cooldown manager's pieces (L.PlateUp)
-- Returns where each system was placed and the settings it got, by Key.
local function Write(layout, g, now, again, keep, plate)
	local was = again and ns.char.placed or {}
	local placed, written = {}, {}
	local pad = L.Pad() and _G[L.PAD_BARS] ~= nil
	for _, def in ipairs(PLACES) do
		if not (plate and not def.plate) and not (def.pad and not pad) then
			local index = def.index
			if type(index) == "function" then
				index = index(now)
				if index == nil then index = false end   -- no bar on this side
			end
			local info = index ~= false and Find(layout, def.system, index) or nil
			local key = Key(def.system, index)
			-- now.fresh: you picked the layout, so what you had moved goes back too.
			local mine = info and (def.ours or now.fresh or info.isInDefaultPosition or StillOurs(info, was[key]))
			-- A piece added after this layout was saved has nothing to compare with, so place it.
			if keep then mine = info and (Untouched(info, key) or (def.since ~= nil and (ns.char.shape or 0) < def.since)) end
			if mine and def.when and not def.when(info, g, now) then mine = false end
			if mine and def.gameBar and L.OurBars() then mine = false end
			if mine then
				local point, relativePoint, x, y, relativeTo, foot
				if def.place then point, relativePoint, x, y, relativeTo, foot = def.place(g, now) end
				if point then
					info.anchorInfo = { point = point, relativeTo = relativeTo or "UIParent", relativePoint = relativePoint, offsetX = x, offsetY = y }
					info.anchorInfo2 = nil
					info.isInDefaultPosition = false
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

-- Gamepad mode has a separate Edit Mode layout (L.PAD_NAME): the game's gamepad layout with our cooldown manager on it.
-- The ns.char fields in L.SIDED are saved separately for keyboard and gamepad. L.Side swaps them when the mode changes,
-- and ns.char.away holds the other mode's.
-- `elsewhere` means you switched to a layout that isn't ours in that mode, so we don't switch back (Pad.lua).
L.PAD_NAME = L.NAME .. " Gamepad"
L.SIDED = { "plate", "placed", "written", "starter", "previous", "preset", "built", "loose", "barsAt", "drop", "settle",
	"shape", "skipped", "undo", "updated", "roleFrames", "elsewhere", "mapFit", "chatColumn" }
-- L.padAs: true or false makes L.Pad return that, while Switch.lua reads the layout of the mode you're leaving.
function L.Pad()
	if L.padAs ~= nil then return L.padAs end
	local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
	return style ~= nil and style() == Enum.InputDeviceInterfaceType.Gamepad
end
local function SideNow() return L.Pad() and "pad" or "keys" end
-- Swaps the L.SIDED fields if the input mode has changed.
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
-- The other input mode's fields.
function L.Away() return ns.char and type(ns.char.away) == "table" and ns.char.away or {} end

local function IsMine(layout)
	if not (layout and layout.layoutType == Character) then return false end
	if L.Pad() then return layout.layoutName == L.PAD_NAME end
	return layout.layoutName == L.NAME or layout.layoutName == L.WAS
end

-- Our layout's index in the saved list, or nil. The game's presets come before that list, so everywhere else an index is
-- this plus Presets().
local function Mine(saved)
	for i, layout in ipairs(saved) do
		if IsMine(layout) then return i end
	end
end

-- The index for a new character layout: after the character's last one, or else the account's, as MakeNewLayout does it.
-- nil if there's no room for another.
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

-- Every saved Edit Mode layout, for reading only. C_EditMode.GetLayouts makes a new copy on each call (hundreds of KB), so
-- this uses Shy.Layouts' shared copy, or a local copy until that's ready.
-- To change a layout, get a fresh copy from C_EditMode.GetLayouts and call Forget afterwards.
local Held = {}
local function Layouts()
	-- Everything that reads a layout also needs the right input mode's fields.
	local char, pad = ns.char, L.Pad()
	if char and (char.side or "keys") ~= (pad and "pad" or "keys") then
		L.Side()
		pad = L.Pad()
	end
	local shared = Shy.Layouts and Shy.Layouts.Store
	local info = shared and shared()
	-- A layout switched in combat counts from the end of combat, when all our pieces change together.
	local editor = Shy.HUD.Editor
	if info then return editor and editor.Shown and editor.Shown(info, pad) or info end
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

-- When you switch layouts, ns.char.kept remembers where your pieces were in the old one, so they're back in place when
-- you return to it (L.Recall). Picking a layout doesn't use this (see "Your own version of a layout"). Its keys are:
--   "console:<style>"      one of our layouts
--   "game:<index>"         one of the game's presets
--   "own:<name>/<type>"    a layout you made yourself

-- The key for an Edit Mode layout, by index. nil for ours.
function L.KeyAt(index)
	if type(index) ~= "number" then return nil end
	if index <= Presets() then return "game:" .. index end
	local layout = Layouts().layouts[index - Presets()]
	if not layout or IsMine(layout) then return nil end
	return "own:" .. tostring(layout.layoutName) .. "/" .. tostring(layout.layoutType)
end
-- The key of the layout you're using. With the plate alone, that's the layout it was added to.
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
-- Whether you're using one of the game's presets (Modern, Classic), with or without our cooldown manager on it.
function L.OnGame()
	-- Asked thousands of times while a layout changes, so it skips building the key when it can.
	if L.IsActive() then return false end
	local key = L.Key()
	return key ~= nil and key:find("^game:") ~= nil
end
-- Other things kept with each layout (ns.char.kept[key].meta): where ShyPanel's bars go, and whether the quest list and
-- minimap are folded.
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

-- Which pieces of our cooldown manager you've taken out, and where the tracked bars are, saved when you leave the layout
-- it's in. Moving the game's frames on another layout changes ns.char.loose too, so L.PutOut restores it when you're
-- back. With nothing saved (an older save), what's out stays out. Gamepad mode has separate fields (L.SIDED).
function L.KeepOut()
	if L.Pad() or not L.Plated() then return end
	local at = ns.char.barsAt
	ns.char.out = { loose = Shy.CopyTable(ns.char.loose), barsAt = at and Shy.CopyTable(at) or nil }
end
function L.PutOut()
	local out = ns.char.out
	if type(out) ~= "table" or type(out.loose) ~= "table" or L.Pad() or not L.Plated() then return end
	ns.char.loose, ns.char.barsAt, ns.char.out = out.loose, out.barsAt, nil
end

-- Saves where your pieces are, for the layout you're leaving.
function L.KeepPlaces(key)
	L.KeepOut()
	if not (key and T.db.arrange) then return end
	if type(ns.char.kept) ~= "table" then ns.char.kept = {} end
	-- Pieces you haven't moved get an empty entry, so Recall can tell them from pieces added later.
	local places = Shy.HUD.Places()
	Shy.HUD.Each(function(box)
		if box.id and not box.window and places[box.id] == nil then places[box.id] = {} end
	end)
	ns.char.kept[key] = { places = places, meta = L.Meta.Capture() }
end

-- Puts your pieces back where you had them in a layout. Pieces added since then stay where they are. Returns false if
-- there's nothing saved for it.
function L.Recall(key)
	local entry = key and T.db.arrange and type(ns.char.kept) == "table" and ns.char.kept[key]
	if type(entry) ~= "table" then return false end
	-- Older saves without `meta` can have positions from a preview in them, so drop them.
	if type(entry.meta) ~= "table" then
		ns.char.kept[key] = nil
		return false
	end
	L.PutKept(entry)
	return true
end
-- Puts back the places and the rest of `entry`, which L.KeepPlaces or L.KeepYours made.
function L.PutKept(entry)
	local kept = Shy.CopyTable(entry.places)
	for id, saved in pairs(Shy.HUD.Places()) do
		if kept[id] == nil then
			if type(saved) == "table" then saved.chrome = nil end   -- its opacity belongs to the other layout
			kept[id] = saved
		end
	end
	L.Meta.Restore(entry.meta)
	Shy.HUD.PutPlaces(kept)
end
-- Shows a layout you picked as it was designed, or as your own version of it (`yours`, from ns.char.yours).
function L.Arrive(yours)
	ns.Arrange.TakeIn()
	if yours and yours.gryphons ~= nil then ns.SetGryphons(yours.gryphons) end
	if yours and T.db.arrange then L.PutKept(yours) else Shy:Fire("SHY_HUD_PLACES") end
end

-- A slider's value in a saved layout, as Edit Mode shows it (the opposite of Stored). nil if the layout has none.
function L.SavedSize(layout, system, setting)
	local entry = Find(layout, system)
	local value = entry and Value(entry, setting)
	if type(value) ~= "number" then return nil end
	local slider = Slider(system, setting)
	if not slider.ConvertValue then return value end
	return slider.minValue + value * (slider.stepSize or 1)
end

-- The same from our layout. nil while you use another layout.
function L.Held(system, setting)
	if setting == nil then return nil end
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	return IsMine(layout) and L.SavedSize(layout, system, setting) or nil
end

-- Tells ShyCore when you use a tank or healer layout, so threat colors are right even without a group role.
local function TellRole()
	if not ns.char then return end
	local style = L.IsActive() and L.Style() or nil
	Shy.SetLayoutRole(Console.Plays(style))
end

-- Places everything right after a layout change, in the same frame, so you never see it half done.
-- Runs twice because some pieces (the XP bar, the drawers) place themselves by what the first round moved.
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
	C_Timer.After(0, TellRole)   -- the game may still be applying the layout
	Shy.Settings.Refresh()
end)
-- Saving in Edit Mode doesn't fire EDIT_MODE_LAYOUTS_UPDATED.
EventRegistry:RegisterCallback("EditMode.SavedLayouts", Forget, Held)
Shy:On("SHY_LOGIN", TellRole)

function L.Exists()
	return Mine(Layouts().layouts) ~= nil
end

-- Whether you're using the "starter": the game's default layout with just the side bars moved next to the bottom bars. It
-- doesn't count as one of our layouts (L.IsActive is false).
function L.Started()
	if not (ns.char and ns.char.starter) then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true
end

-- Whether you're using one of our layouts. The game saves Edit Mode layouts apart from our settings, so ours can still be
-- there after the settings are gone (L.Leftover). That's why this checks ns.char too.
function L.IsActive()
	local info = Layouts()
	local char = ns.char
	if not char or char.starter or char.plate then return false end
	if not IsMine(info.layouts[info.activeLayout - Presets()]) then return false end
	return char.built ~= nil or next(char.placed or {}) ~= nil
end

-- Whether our cooldown manager is in use, in one of our layouts or without one (L.PlateUp).
function L.Plated()
	if L.IsActive() then return true end
	local char = ns.char
	if not (char and char.plate) then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true
end

-- Whether our Edit Mode layout is in use but this character has no settings for it, because they were reset or lost.
function L.Leftover()
	local char = ns.char
	if not char or char.starter or char.plate then return false end
	local info = Layouts()
	return IsMine(info.layouts[info.activeLayout - Presets()]) == true and not L.IsActive()
end

-- Whether a system is still where our layout put it. False while you use another layout.
function L.InPlace(system, index)
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if not IsMine(layout) then return false end
	local entry = Find(layout, system, index)
	return entry ~= nil and StillOurs(entry, ns.char.placed[Key(system, index)]) == true
end

-- The point, x and y our layout gave a system, or nil if it's been moved.
function L.PlacedAt(system, index)
	if not L.InPlace(system, index) then return nil end
	local at = ns.char.placed[Key(system, index)]
	return at[1], at[2], at[3]
end

-- The gap between the action bars and the experience bar in your saved layout. Layouts saved before `drop` was added
-- have the older gap.
function L.Drop(g)
	if ns.char.drop then return ns.char.drop end
	return g.role and 2 * Console.SEAM + Console.PET.was or Console.SHELF
end

-- Compares two signatures. Numbers only have to match to a tenth, since measured ones differ slightly from login to login.
-- The words in WINGS are skipped: they're the size of the art around chat and the meter, which never needs a new layout.
-- Keep WINGS in step with the word order in Signature.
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
		return (table.concat(words, " "):gsub("%-?%d+%.?%d*", function(number) return ("%.1f"):format(tonumber(number)) end))
	end
	return Tenths(a) == Tenths(b)
end

-- Whether your saved layout is out of date: something it was made for has changed, or its main bar is under the others,
-- as older versions had it.
function L.IsStale()
	if ns.char.built == nil then return false end
	-- The places are written, so only another screen makes a layout out of date.
	if not ns.Places.old then return L.IsActive() and L.OtherScreen() end
	local now = Now()
	local placed = ns.char.placed
	local main = placed[Key(System.ActionBar, Bar.MainBar)]
	-- Some layouts have the main bar at the bottom on purpose.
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
	-- Saved next to `built`, to see what changed when someone reports a problem.
	ns.char.staleAs = signed
	return true
end

-- Whether you've moved, resized or taken out one of the game's pieces in our layout. Fitting the layout again would put
-- those back. layout: ours, as Edit Mode has it saved.
function L.Edited(layout)
	if next(ns.char.loose) or ns.char.barsAt then return true end
	local placed, written = ns.char.placed or {}, ns.char.written or {}
	for _, entry in ipairs(layout.systems) do
		local key = Key(entry.system, entry.systemIndex)
		if placed[key] and not StillOurs(entry, placed[key]) then return true end
		for setting, value in pairs(written[key] or {}) do
			local now = Value(entry, setting)
			if type(now) == "number" and type(value) == "number" and abs(now - value) > Console.HAIR then return true end
		end
	end
	return false
end

-- Whether setup would undo changes you've made. Returns:
--   "own", name   you're using an Edit Mode layout you made yourself
--   "changed"     you're using ours, and have moved, resized or taken out something since setup
--   false         neither
function L.Custom()
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if not layout then return false end
	if not IsMine(layout) then return "own", layout.layoutName end
	if not L.IsActive() then return false end
	if L.Edited(layout) or T.db.arrange and L.ByHand() then return "changed" end
	return false
end
-- Whether you've moved, resized or docked a piece of ours by hand in this layout.
function L.ByHand()
	local moved = false
	-- Setup keeps your minimap's size, so only its position counts.
	local map = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
	Shy.HUD.Each(function(box)
		if moved or box.window then return end
		if box == map then moved = ns.Placed(box) else
			-- `planned`: the layout docked it, not you.
			local saved = Shy.HUD.Entry(box)
			local plain = saved and saved.planned == true and saved.dockTo ~= nil and not saved.x and not saved.w
			moved = not plain and Shy.HUD.IsChanged(box)
		end
	end)
	return moved
end

-- Whether your layout was made for another screen size than the one you have now.
function L.OtherScreen()
	local built = ns.char and ns.char.built
	if type(built) ~= "string" then return false end
	local n, high, wide = 0, nil, nil
	for word in built:gmatch("%S+") do   -- the 4th and 12th words are the screen's height and width (Signature)
		n = n + 1
		if n == 4 then high = tonumber(word) elseif n == 12 then wide = tonumber(word) end
	end
	if not (high and wide) then return false end
	return abs(high - UIParent:GetHeight()) > 1 or abs(wide - UIParent:GetWidth()) > 1
end

-- Setup measures the screen before the reload that moves everything, so on the first login after it we measure again.
-- Without this the new layout would count as out of date, or as changed by you.
-- live: a layout you just picked in setup is on screen. Measure now, and again after the reload.
function L.Settle(live)
	if not ns.char.settle then return end
	if not live then ns.char.settle = nil end
	-- If the screen changed size meanwhile, the layout really is out of date. L.FitScreen fits it.
	if not L.IsActive() or L.OtherScreen() then return end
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

-- The signature saved at setup and the one for now, for bug reports.
function L.Signatures()
	return ns.char.built or "-", Signature(Now())
end

-- Bars that grow as you learn abilities

-- Which of bars 2 to 5 are on at each step. `right` is bar 4, on from the start for food, potions and the like.
-- SPARE: buttons to leave free when counting whether your abilities fit.
L.STEPS = {
	{ bar2 = false, bar3 = false, right = true, left = false, rows = 1, sides = 1 },
	{ bar2 = true, bar3 = false, right = true, left = false, rows = 2, sides = 1 },
	{ bar2 = true, bar3 = true, right = true, left = false, rows = 3, sides = 1 },
	{ bar2 = true, bar3 = true, right = true, left = true, rows = 3, sides = 2 },
}
L.SPARE = 2
L.LOGIN_LOOK = 2   -- seconds after login before checking the bars against the layout
-- Takes a step number, or a table of bars ({ bar2, bar3, right, left }), which is returned as is.
function L.StepOf(step)
	if type(step) == "table" then return step end
	return L.STEPS[step]
end
L.KEYED = 4   -- the step ShyKeys needs: every bar on
-- For bars 2 to 5: their position in GetActionBarToggles, and the game's constant for their action page.
local TOGGLED = {
	{ key = "bar2", toggle = 1, bar = 2, page = "BOTTOMLEFT_ACTIONBAR_PAGE" },
	{ key = "bar3", toggle = 2, bar = 3, page = "BOTTOMRIGHT_ACTIONBAR_PAGE" },
	{ key = "right", toggle = 3, bar = 4, page = "RIGHT_ACTIONBAR_PAGE" },
	{ key = "left", toggle = 4, bar = 5, page = "LEFT_ACTIONBAR_PAGE" },
}

-- How many abilities you know that could go on a bar. Ranks of a spell count once.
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

-- How many abilities fit in a step. The first side bar isn't counted.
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

-- Whether a bar has anything on it. Works while the bar is off.
local function Holding(def)
	local first = (_G[def.page] - 1) * Console.BUTTONS
	for slot = first + 1, first + Console.BUTTONS do
		local has = C_ActionBar.HasAction(slot)
		if not issecretvalue(has) and has then return true end
	end
	return false
end

-- The step that matches the bars you have on.
function L.StepNow()
	local toggles, on = L.Toggles(), {}
	for _, def in ipairs(TOGGLED) do on[def.key] = toggles[def.toggle] and true or false end
	return Holds(on)
end

-- Which of bars 2 to 5 have something on them: { bar2, bar3, right, left }. A bar that's off counts too.
function L.Used()
	local used = {}
	for _, def in ipairs(TOGGLED) do used[def.key] = Holding(def) end
	return used
end

-- The step your abilities need. Never turns off a bar with something on it.
function L.GrowStep()
	return max(L.StepFor(L.Abilities()), Holds(L.Used()))
end

function L.Grows()
	return ns.char.grow and true or false
end

-- Whether setup would turn on the damage meter: what you picked in the setup window, or else only the first time.
local function MeterComing()
	local picked = Shy.Setup.Picked("damageMeter")
	if picked ~= nil then return picked end
	return not ns.char.furnished
end

-- Returns the layout's plan and the `now` it was made from. With no arguments that's your screen now, from the cache.
-- With arguments it's a preview:
--   size, style   a size and layout (Console.SIZES, Console.STYLES)
--   whole         as setup would leave it, with the bars and meter it turns on
--   grow          with `whole`, which bars: "all", a step (L.StepOf), true for the step your abilities need. nil: every bar
--                 the first time, and after that the ones you have on
function L.Plan(size, whole, style, grow)
	if not (size or whole or style or grow) then
		Kept.asked = (Kept.asked or 0) + 1
		local look, seen = Now(false, Kept.spare), Kept.seen
		-- The meter keeps the height it was set up with, and the threat meter on it is placed by that. Only picking a layout
		-- changes it.
		look.meterStands = look.meter and L.Held(System.DamageMeter, Meter.FrameHeight) or nil
		local set = ns.Places.For(look)
		look.places = set and set.serial or 0   -- so another copy of the places makes a new plan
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
	now.shipped = true
	if size then now.size, now.raid = size, Console.Raid(size) end
	if Console.STYLES[style] then
		now.style, now.toPick = style, ns.Places.old and Designs.Fresh(style) or nil
		Mapped(now)
	end
	if size or style then now.alone, now.gameBars, now.gameFrames, now.gamePlayer, now.gamePad = nil, nil, nil, nil, nil end
	return Console.Build(now), now
end

-- For previewing many layouts at once: measures the screen one time and returns a function that plans any layout.
--   local plan = L.Planner(size)
--   local g, now = plan(style, bars)   bars: { bar2, bar3, right, left }, or nil for every bar
function L.Planner(size)
	local base = Now({ meter = MeterComing() or nil, bar2 = true, bar3 = true, right = true, left = true })
	base.shipped = true
	if size then base.size, base.raid = size, Console.Raid(size) end
	base.alone, base.gameBars, base.gameFrames, base.gamePad = nil, nil, nil, nil
	local real = base.low or base.map
	return function(style, bars)
		local now = {}
		for key, value in pairs(base) do now[key] = value end
		now.toPick = ns.Places.old and Designs.Fresh(style) or nil
		now.low, now.map = nil, real
		if bars then
			now.bar2, now.bar3 = bars.bar2 and true or false, bars.bar3 and true or false
			-- false, not nil, or RackBars would use the bars you have on.
			now.rackRight, now.rackLeft = RackBars({ right = bars.right and true or false, left = bars.left and true or false })
		end
		if Console.STYLES[style] then now.style = style end
		Mapped(now)
		return Console.Build(now), now
	end
end

-- Adds or removes the bag bar in a `now`, for previews and for a choice that needs a reload.
function L.WithBags(now, on)
	now.bagsGone = not on
	now.column.bags = on and now.bagsRow or nil
end

-- Hiding cooldown rows. This is an Edit Mode setting saved in our layout. Activate makes the game apply a change at once.

local function ViewerInfo(layout, key)
	return Find(layout, System.CooldownViewer, Enum.EditModeCooldownViewerSystemIndices[HIDES[key]])
end

-- Writes your cooldown row settings into `layout`: rows turned off, and "Cooldowns in combat only". Returns whether
-- anything changed.
-- What each row had before is kept in ns.char.off and ns.char.shown, and given back when you undo the setting.
-- fresh: `layout` is a new copy of the one you were using, so forget those.
local function Visibility(layout, fresh)
	local visible = Enum.CooldownViewerVisibleSetting
	if fresh then wipe(ns.char.shown) end
	ns.char.off = ns.char.off or {}
	if fresh then wipe(ns.char.off) end
	local was, off, changed = ns.char.shown, ns.char.off, false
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

-- Whether the layout you're using shows a row ("essential" or "utility") only in combat.
function L.CombatOnly(key)
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	local entry = layout and ViewerInfo(layout, key)
	return entry ~= nil and Value(entry, Viewer.VisibleSetting) == Enum.CooldownViewerVisibleSetting.InCombat
end

-- Whether any of these action bars or cooldown rows (global names) is set in Edit Mode to show or hide with combat. If
-- not, there's no need to place things again when a fight starts or ends.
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

-- Saves your cooldown row settings into our layout and applies it. In combat it waits until the fight ends. In gamepad
-- mode Shy.HUD.SaveLayouts asks for a reload.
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
	L.PutOn(mine)
	T:Apply()
	Shy.Settings.Refresh()
end

-- True when "Cooldowns in combat only" is on but your layout was saved without it. We don't change your layout without
-- asking, so a message tells you.
function L.CooldownsWaiting()
	if not (L.RowOn("essential") or L.RowOn("utility")) then return false end   -- no row to hide
	return T.db.cooldownsInCombat and not owedCooldowns and next(ns.char.shown) == nil and L.Plated() and not L.CombatOnly("essential")
end

-- First setup

-- Game features the first setup turns on, besides the action bars. Only once per character (ns.char.furnished), so what
-- you turn off later stays off.
local PIECES = {
	{ cvar = "damageMeterEnabled", name = "the damage meter" },
}
local left = false   -- L.Leave has run, so don't change any more game settings this session

-- Remembers which bars were on before we first changed them, so L.Leave can put them back.
local function KeepBars()
	if ns.char.barsWas == nil then ns.char.barsWas = L.Toggles() end
end

-- Turns the game's cooldown manager and personal resource display on or off to match our settings. The cooldown manager
-- is only touched with one of our layouts in use, or being saved now (`ours`).
function L.Switch(ours)
	if left then return end
	local mine = ours or L.IsActive()
	local want = { [K.DISPLAY_CVAR] = T.db.display and true or false }
	if mine then want[K.VIEWER_CVAR] = ViewerWanted() end
	for cvar, on in pairs(want) do
		if C_CVar.GetCVarBool(cvar) ~= on then C_CVar.SetCVar(cvar, on and "1" or "0") end
	end
end

-- Whether a system has its default position, and settings that match one of the game's presets.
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

-- Whether you've left all these systems as the game has them. systems: { { system, index }, ... }. nil with one of our
-- layouts, which places them itself.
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

-- "a", "a and b", "a, b and c".
local function Listed(items)
	if #items < L.AND_ONLY then return table.concat(items, " and ") end
	return table.concat(items, ", ", 1, #items - 1) .. " and " .. items[#items]
end

local function Bars(numbers)
	return (#numbers > 1 and "action bars " or "action bar ") .. Listed(numbers)
end

-- Turns on what a setup needs. The first setup turns on every bar, and the damage meter if `pieces` is true. With a step
-- (L.StepOf), every setup turns bars 2 to 5 on or off to match it.
-- Returns what changed, to pass to Now as `coming`, or false.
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

-- Text sizes for each layout size: chat's font size, and the damage meter's text size in percent.
L.WEAR = {
	compact = { chat = 11, meter = 90 },
	roomy = { chat = 12, meter = 100 },
	grand = { chat = 14, meter = 110 },
}

-- Sets and saves a chat window's text size. We don't call the game's FCF_ functions, because that would taint chat.
function L.ChatText(i, size)
	local frame = _G["ChatFrame" .. i]
	if frame and frame.GetFont and frame.SetFont then
		local file, _, flags = frame:GetFont()
		-- The game saves 0 for a window whose text size was never changed.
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

-- After the reload, tells you what setup turned on and which bars it hid.
local function Tell()
	local news, stowed = ns.char.news, ns.char.stowed
	ns.char.news, ns.char.stowed = nil, nil
	if news then
		T:Print("setup turned on " .. news
			.. ". Turn any of them off in the game's options. Setting up again won't turn them back on.")
	end
	if stowed then
		-- Only growing bars come back by themselves. A layout can also have fewer bars.
		T:Print("put away " .. stowed .. (L.Grows() and " until you learn more abilities" or "") .. ". You keep their buttons.")
	end
end
Shy:On("SHY_LOGIN", function() C_Timer.After(L.WAIT.tell, Tell) end)

-- Trying layouts live, in the setup window and on the Screen page
--
-- A layout you pick there is saved and applied at once, with no reload. Applying it from an addon taints Edit Mode until
-- the next reload, so setup reloads when you finish. If you close setup instead, L.Unpreview puts everything back and
-- asks for a reload. The Screen page keeps your pick (L.Keep) and only asks for a reload if the game blocks something.
local before   -- everything as it was before the first pick (Hold), nil when you aren't trying a layout
local owed     -- a layout was applied live since the last reload
local wearing  -- the pick that's waiting for its action bars to show (L.Wear)

local function Hold()
	if before then return end
	local chat = {}
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local _, size = GetChatWindowInfo(i)
		chat[i] = size
	end
	-- Your versions of layouts are kept either way (L.OUTLIVES), so don't copy them.
	local yours = ns.char.yours
	ns.char.yours = nil
	local char = Shy.CopyTable(ns.char)
	ns.char.yours = yours
	-- `places` is needed because a layout also moves our windows (Arrange.TakeIn).
	before = { info = C_EditMode.GetLayouts(), toggles = L.Toggles(), chat = chat, char = char,
		display = C_CVar.GetCVar(K.DISPLAY_CVAR), viewer = C_CVar.GetCVar(K.VIEWER_CVAR), places = Shy.HUD.Places(),
		meta = L.Meta.Capture(), key = L.Key(),
		db = { menuDrawer = T.db.menuDrawer, arrange = T.db.arrange, swing = T.db.swing, swingTaken = T.db.swingTaken or false,
			gryphons = ns.Gryphons() },
		bars = ns.Bars and ns.Bars.Hold() or nil,
		moved = {} }
	Shy:Fire("SHY_TRYING", true)
end
-- Remembers what you move or resize by hand while trying a layout, so L.Unpreview leaves it where you put it.
-- Docking done by the layout sends this event too (Docks.Laying). Counted as yours, it would stay after going back.
Shy:On("SHY_HUD_MOVED", function(box)
	if before and box and box.id and not Shy.HUD.Docks.Laying() then
		before.moved[box.id] = true
		if not box.window then before.touched = true end
	end
end)

-- Your own version of a layout
--
-- Picking a layout always shows it as designed. If you've changed the one you're on, L.KeepYours first saves it whole in
-- ns.char.yours, one version for each layout, and L.TryYours puts it back. ns.char.kept is something else: where your
-- pieces were when you left a layout, for going back to it without picking it (L.Return, L.GoBack).

-- The fields of ns.char that belong to a version. The rest of it is the places, the Edit Mode systems and which bars are on.
L.YOURS = { "plate", "preset", "placed", "written", "built", "drop", "shape", "dressed", "styled", "roleFrames", "loose",
	"barsAt", "mapFit", "chatColumn", "newPlaces" }
-- The key your version of a layout is saved under, from the layout's key (L.Key). nil for a layout you made in Edit
-- Mode, which has no separate version. The left and right ways of one of our layouts share a version.
function L.YoursKey(key)
	if type(key) ~= "string" then return nil end
	local style = key:match("^console:(.+)$")
	if style then return "console:" .. Console.Base(style) end
	return key:find("^game:") and key or nil
end

-- Whether you've changed the opacity of any single piece in this layout.
function L.Faded()
	local faded = false
	Shy.HUD.Each(function(box)
		local saved = not (faded or box.window) and Shy.HUD.Entry(box)
		if not (saved and type(saved.chrome) == "table" and next(saved.chrome)) then return end
		for _, part in ipairs(Shy.Chrome.PARTS) do faded = faded or Shy.Chrome.Changed(box, part) == true end
	end)
	return faded
end
-- Whether you've changed a system in the copy we made of one of the game's layouts.
local function GameEdited()
	if not L.Plated() then return false end
	local info = Layouts()
	local layout, shipped = info.layouts[info.activeLayout - Presets()], L.Shipped(ns.char.preset)
	if L.Edited(layout) then return true end
	for _, entry in ipairs(shipped and layout.systems or {}) do
		local was = not (ns.char.placed or {})[Key(entry.system, entry.systemIndex)] and Find(shipped, entry.system, entry.systemIndex)
		if was and was.isInDefaultPosition and not entry.isInDefaultPosition then return true end
	end
	return false
end
-- Whether the layout you're on is your own version of it, one of ours or one of the game's.
function L.Changed()
	if L.IsActive() then
		if L.Custom() == "changed" then return true end
	elseif not L.OnGame() then
		return false
	elseif GameEdited() or T.db.arrange and L.ByHand() then
		return true
	end
	return T.db.arrange and L.Faded() or false
end

-- Whether you moved a piece in `kept`, one of ns.char.kept or a version read from it. Older saves don't say who placed a
-- piece. Layouts wrote sizes themselves, so a size alone doesn't count. Neither does a place that's the same in another
-- layout: it was carried along, not picked for this one.
local function Moved(key, kept)
	local function Elsewhere(id, saved)
		for other, set in pairs(ns.char.kept) do
			local there = other ~= key and type(set) == "table" and type(set.places) == "table" and set.places[id]
			if type(there) == "table" and there.x == saved.x and there.y == saved.y and there.dock == saved.dock
				and there.dockTo == saved.dockTo then return true end
		end
		return false
	end
	for id, saved in pairs(kept.places) do
		local box = Shy.HUD.Find(id)
		if box and not box.window and type(saved) == "table" and not saved.planned and (saved.x ~= nil or saved.dockTo ~= nil)
			and not Elsewhere(id, saved) then return true end
	end
	return false
end

-- The versions you have, by key. The first time, they're read from what older saves kept for each layout you left.
-- It needs every piece to be there, so don't ask before you're logged in.
-- yoursRead: 2 once that's done. Before 2, it also took layouts you had never moved anything on.
function L.Yours()
	local char = ns.char
	local old = type(char.kept) == "table" and char.kept or {}
	if type(char.yours) == "table" then
		if char.yoursRead == 2 then return char.yours end
		char.yoursRead = 2
		for key, entry in pairs(char.yours) do
			-- Only versions saved by L.KeepYours have `toggles`. Those are right, so keep them.
			if type(old[key]) == "table" and not entry.toggles and not Moved(key, entry) then char.yours[key] = nil end
		end
		return char.yours
	end
	char.yours, char.yoursRead = {}, 2
	for key, kept in pairs(old) do
		local own = L.YoursKey(key)
		if own and type(kept) == "table" and type(kept.meta) == "table" and type(kept.places) == "table" then
			if Moved(key, kept) then
				local style = key:match("^console:(.+)$")
				char.yours[own] = { places = Shy.CopyTable(kept.places), meta = Shy.CopyTable(kept.meta), style = style,
					size = style and L.Size() or nil, design = style and Designs.Of(style) or nil }
			end
		end
	end
	return char.yours
end

-- Saves the layout you're on as your version of it, if you've changed it. Call it before anything changes on screen.
-- moved: true if the game has placed its frames for another layout already. The version then has no picture.
function L.KeepYours(moved)
	local key = not L.Pad() and L.YoursKey(L.Key())
	if not (key and T.db.arrange) then return end
	-- A layout you're trying and haven't moved anything on has nothing new to save.
	if before and before.picked and not before.touched then return end
	if not L.Changed() then return end
	local entry = { places = {}, meta = L.Meta.Capture(), toggles = L.Toggles(), gryphons = ns.Gryphons() }
	local windows = {}
	Shy.HUD.Each(function(box)
		if box.id and box.window then windows[box.id] = true elseif box.id then entry.places[box.id] = {} end
	end)
	for id, saved in pairs(Shy.HUD.Places()) do
		if not windows[id] then entry.places[id] = saved end
	end
	for _, field in ipairs(L.YOURS) do
		local value = ns.char[field]
		entry[field] = type(value) == "table" and Shy.CopyTable(value) or value
	end
	if L.IsActive() then
		entry.style, entry.size, entry.design, entry.grow = L.Style(), L.Size(), Designs.Of(L.Style()), L.Grows()
		-- nil on the old rules, and in versions saved before places were written. Places.Before uses the old rules for both.
		entry.set = not ns.Places.old and ns.Places.Own(L.Style(), L.Size()) or nil
	end
	local info = Layouts()
	local layout = info.layouts[info.activeLayout - Presets()]
	if IsMine(layout) then entry.systems = Shy.CopyTable(layout.systems) end
	local blocks = not moved and ns.Preview and ns.Preview.Blocks
	if blocks then
		local list, wide, tall = blocks.Live()
		entry.picture = { list = list, wide = wide, tall = tall }
	end
	L.Yours()[key] = entry
end
-- Puts your version's Edit Mode systems into `layout`, with the fields that go with them. False if it was saved without
-- them (an older save, or one of the game's layouts without our cooldown manager).
function L.WriteYours(layout, yours)
	if not (yours and yours.systems) then return false end
	for i, entry in ipairs(layout.systems) do
		local own = Find(yours, entry.system, entry.systemIndex)   -- nil for a system the game added since
		if own then layout.systems[i] = Shy.CopyTable(own) end
	end
	for _, field in ipairs(L.YOURS) do
		local value = yours[field]
		ns.char[field] = type(value) == "table" and Shy.CopyTable(value) or value
	end
	ns.char.placed, ns.char.loose = ns.char.placed or {}, ns.char.loose or {}
	return true
end
-- Removes your version of a layout and returns it. L.PutYours puts it back.
function L.DropYours(key)
	local yours = L.Yours()
	local entry = yours[key]
	yours[key] = nil
	return entry
end
function L.PutYours(key, entry) L.Yours()[key] = entry end

-- Shows your version of a layout live, like L.Wear and L.TryGame. key: from L.Yours. done() runs once it's on screen.
function L.TryYours(key, done)
	local yours = L.Yours()[key]
	if not yours then return false, "none" end
	local preset = tonumber(key:match("^game:(%d+)$"))
	if preset then
		local ok, why = L.TryGame(preset - 1, yours)
		if ok and done then done() end
		return ok, why
	end
	return L.Wear(yours.size or L.Size(), yours.style, { yours = yours, design = yours.design, grow = yours.grow }, done)
end

-- If you use the game's swing timer, turns on ours instead when you pick a layout, since the layout has a place for it.
-- Only once, so it stays off if you turn it off later.
function L.TakeSwing()
	if T.db.swingTaken or T.db.swing or not C_CVar.GetCVarBool("showSwingTimer") then return end
	T.db.swing, T.db.swingTaken = true, true
	-- Tick it in the open setup window too, or finishing setup would turn it off again.
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	if plan and plan.pieces then plan.pieces["Dock.swing"] = true end
	if ns.Swing then ns.Swing.Apply() end
	if Shy.Settings then Shy.Settings.Refresh() end
end

-- Call this before any switch made here. Switch.lua then leaves the pieces to the function that switches.
local switchedAt
function L.Switching() switchedAt = GetTime() end
function L.IsSwitching() return switchedAt == GetTime() end
local function SetActive(index)
	L.Switching()
	Shy.HUD.SetActiveLayout(index)
end
-- The ShyBars state from before the layout you're trying, once for each try. nil if you aren't trying one.
function L.TriedBars()
	if not before or before.barsRead then return nil end
	before.barsRead = true
	return before.bars and before.bars.snap or nil
end

-- Settings that a screen refit applies directly without C_EditMode.SetActiveLayout. Calling SetActiveLayout from addon
-- code runs Blizzard's Edit Mode update tainted and taints DamageMeter's session windows and scroll box, which causes
-- secret-value comparison errors in combat.
local Fit = {
	DIRECT = {
		[System.ChatFrame] = {
			[Chat.WidthHundreds] = true, [Chat.WidthTensAndOnes] = true,
			[Chat.HeightHundreds] = true, [Chat.HeightTensAndOnes] = true,
		},
		[System.DamageMeter] = {
			[Meter.FrameWidth] = true, [Meter.FrameHeight] = true,
			[Meter.BackgroundTransparency] = true,
		},
		[System.MicroMenu] = Enum.EditModeMicroMenuSetting and { [Enum.EditModeMicroMenuSetting.Size] = true } or nil,
		[System.Bags] = Enum.EditModeBagsSetting and { [Enum.EditModeBagsSetting.Size] = true } or nil,
	},
}
function Fit.NeedsActivate(was, now)
	for _, entry in ipairs(now) do
		local old
		for _, prev in ipairs(was) do
			if prev.system == entry.system and prev.systemIndex == entry.systemIndex then
				old = prev
				break
			end
		end
		if not old then return true end
		local direct = Fit.DIRECT[entry.system]
		for _, setting in ipairs(entry.settings) do
			if not (direct and direct[setting.setting]) then
				if Value(old, setting.setting) ~= setting.value then return true end
			end
		end
	end
	return false
end
function Fit.Place(layout, placed)
	local manager = _G.EditModeManagerFrame
	local frames = manager and manager.registeredSystemFrames
	if type(frames) ~= "table" then return end
	for _, frame in ipairs(frames) do
		local system = frame and frame.system
		local key = system ~= nil and Key(system, frame.systemIndex) or nil
		if key and placed[key] and not (InCombatLockdown() and frame:IsProtected()) then
			local entry = Find(layout, system, frame.systemIndex)
			local a = entry and entry.anchorInfo
			if a then
				local scale = frame:GetScale()
				if type(scale) ~= "number" or issecretvalue(scale) or scale <= 0 then scale = 1 end
				local to = type(a.relativeTo) == "string" and _G[a.relativeTo] or a.relativeTo or UIParent
				Shy.HUD.AnchorGame(frame, a.point, to, a.relativePoint, (a.offsetX or 0) / scale, (a.offsetY or 0) / scale)
			end
			local box = Shy.HUD.Adopted(frame)
			if not (box and Shy.HUD.HasSize(box)) then
				if system == System.ChatFrame and entry then
					local w = (Value(entry, Chat.WidthHundreds) or 0) * 100 + (Value(entry, Chat.WidthTensAndOnes) or 0)
					local h = (Value(entry, Chat.HeightHundreds) or 0) * 100 + (Value(entry, Chat.HeightTensAndOnes) or 0)
					if w > 0 and h > 0 then frame:SetSize(w, h) end
				elseif system == System.DamageMeter and entry then
					local w = L.SavedSize(layout, System.DamageMeter, Meter.FrameWidth)
					local h = L.SavedSize(layout, System.DamageMeter, Meter.FrameHeight)
					if w and h and w > 0 and h > 0 then frame:SetSize(w, h) end
				end
			end
		end
	end
	Shy.HUD.Relaid()
end

-- Switches to layout `index`, or runs `call`, which has to do that itself.
-- The game may ignore the switch if that layout is already in use. EDIT_MODE_LAYOUTS_UPDATED fires during the call when
-- it worked. If it didn't, we switch to another layout and back.
local applied = false
local applying = CreateFrame("Frame")
applying:SetScript("OnEvent", function() applied = true end)
local function Activate(index, call)
	Shy.HUD.WroteEditMode()   -- Edit Mode is tainted from here on, so opening it will reload first
	L.Switching()
	applied = false
	applying:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	if call then call() else Shy.HUD.SetActiveLayout(index) end
	if not applied then
		-- Hold stops our addons from following the switch to the other layout.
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

-- Makes the game apply our layout again after it was saved. mine: its index in the saved list.
function L.PutOn(mine) Activate(Presets() + mine) end

-- The game's action bars only show after the server confirms the change, so apply our settings again once they have. Our
-- own bars show at once.
local function ShowBars()
	if Shy.Bars.Provided() then return end
	for _, wait in ipairs(L.WAIT.bars) do
		C_Timer.After(wait, function()
			if InCombatLockdown() then return end
			T:Apply()
		end)
	end
end

-- True while you're trying a layout. The message SHY_TRYING(on, cancelled) is sent when that starts and ends; cancelled
-- means everything was put back.
function L.Previewing() return before ~= nil end
-- Keys of ns.char that L.Unpreview leaves alone: the damage meter's (Meter.lua), and your versions of layouts.
L.OUTLIVES = { "meterPlaced", "meterHad", "yours", "yoursRead" }
function L.Owed() return owed == true end
function L.Wearing() return wearing ~= nil end

-- Keeps the layout you're trying. now: no reload follows, so tell you right away which bars changed.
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

-- Cancels the layout you're trying and puts everything back (see Hold). In combat it waits until the fight ends.
-- places: false leaves our windows where they are, because Edit Mode's Revert and Undo move those themselves.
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
	L.Switching()
	Shy.HUD.SaveLayouts(was.info)
	if added then C_EditMode.OnLayoutDeleted(Presets() + added) end
	Activate(was.info.activeLayout)
	Shy.Bars.Want(Shy.Bars.FromSwitches(was.toggles), { by = "console" })
	for cvar, value in pairs({ [K.DISPLAY_CVAR] = was.display, [K.VIEWER_CVAR] = was.viewer }) do
		if C_CVar.GetCVar(cvar) ~= value then C_CVar.SetCVar(cvar, value) end
	end
	for i, size in pairs(was.chat) do
		local _, now = GetChatWindowInfo(i)
		if size and now ~= size then L.ChatText(i, size) end
	end
	local outlive = {}
	for _, key in ipairs(L.OUTLIVES) do outlive[key] = ns.char[key] end
	wipe(ns.char)
	for k, v in pairs(was.char) do ns.char[k] = v end
	for key, v in pairs(outlive) do ns.char[key] = v end
	Designs.Wear()   -- uses the designs saved in ns.char, just restored
	-- A character from before the written places is back on the old rules.
	ns.Places.Load()
	ns.Places.Forget()
	Shy.HUD.EdgeLaid(L.Laid)
	for k, v in pairs(was.db) do T.db[k] = v end
	if ns.Bars then ns.Bars.Back(was.bars) end
	L.Meta.Restore(was.meta, { fold = true })
	-- Put our windows back, except the ones you've moved or resized yourself since.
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
	-- Again, now that everything is back, because a window can be docked to one that was restored after it.
	Shy.HUD.Act.ApplyAll()
	Shy:Fire("SHY_TRYING", false, true)
	Shy:Fire("SHY_CONSOLE")
	TellRole()
	Shy.HUD.Settled()
end

-- Saves your layout and switches to it. Returns true, or false and a reason (a key of WHY).
-- size, style: keys of Console.SIZES and Console.STYLES. nil keeps the one you have.
-- opts:
--   grow     true shows only the bars your abilities need, false shows every bar. Saved for this character
--   step     use this step's bars (L.StepOf)
--   design   which of the layout's designs to use (Console.DESIGNS). nil keeps the one you have
--   pieces   false: don't turn on the damage meter on the first setup
--   bags     true or false: plan with or without the bag bar, when that setting only changes after the reload
--   drawer   the same for the micro menu's drawer
--   live     true: apply it now without a reload, and remember how things were for L.Unpreview
--   keep     true: don't reset the micro menu's drawer
--   fit      true: only fit the layout to the screen again. What you moved stays where it is
--   yours    your version of the layout (L.Yours), to show instead of the layout as designed
--   kept     true: the caller has already called L.KeepYours
--   words    text for the reload window
function L.SetUp(size, style, opts)
	opts = opts or {}
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() then return false, "gamepad" end   -- the gamepad screen uses different bars
	local leaving, yours = L.Key(), opts.yours
	-- Checked before anything is turned on below.
	local ok, why = L.CanSetUp()
	if not ok then return false, why end
	-- Both of these save the layout you're leaving, so they come before Before, which can change the rules it's on.
	if opts.live then Hold() end
	if not (opts.fit or opts.kept) then L.KeepYours() end
	if not opts.fit then ns.Places.Before(yours) end
	-- Our layouts use ShyBars, so turn it on first. The code below then switches ShyBars' bars on and off.
	if ns.Bars then ns.Bars.Take() end
	L.TakeSwing()
	Forget()
	local info = C_EditMode.GetLayouts()
	local saved, presets, active = info.layouts, Presets(), info.activeLayout
	local mine = Mine(saved)
	-- The starter layout is replaced with a new copy, since none of it was one of our full layouts.
	local starter = mine ~= nil and ns.char.starter == true
	-- With the plate alone we build on that layout, since it's a copy of your own.
	local plated = mine ~= nil and active == presets + mine and ns.char.plate == true
	-- An old layout of ours that this character has no record of (L.Leftover) is replaced with a copy of the game's
	-- default. That's also where "Go back" leads then.
	local leftover = mine ~= nil and active == presets + mine and not (starter or plated or L.IsActive())
	local again = mine ~= nil and active == presets + mine and not (starter or plated or leftover)

	local layout, index
	if again then
		layout = saved[mine]
		layout.layoutName = L.NAME
	else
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
		-- With the starter or the plate in use, `previous` already holds the layout you had before it.
		if not (plated or starter and active == presets + mine) then
			ns.char.previous = active <= presets and { preset = active }
				or { name = source.layoutName, type = source.layoutType }
		end
	end
	ns.char.starter, ns.char.plate, ns.char.preset = nil, nil, nil

	if Console.SIZES[size] then ns.char.size = size end
	if Console.STYLES[style] then ns.char.style = style end
	if not opts.fit then ns.char.newPlaces = true end   -- L.WriteYours puts back the one of a version you kept
	-- Has to come before planning, which reads the design.
	Designs.Take(Console.STYLES[ns.char.style] and ns.char.style or Console.STYLE, opts.design)
	ns.Places.Take(L.Style(), L.Size(), UIParent:GetWidth(), UIParent:GetHeight(), yours and yours.set, opts.fit)
	if opts.grow ~= nil then ns.char.grow = opts.grow and true or false end
	local coming = "console:" .. L.Style()
	-- Save where you've put things in the layout you're leaving. Not when it's one you were only trying.
	local saveLeaving = leaving and leaving ~= coming and (not before or leaving == before.key)
	-- This has to come before Now, which measures the minimap: L.Arrive can change its size.
	if not opts.fit and again then
		if saveLeaving then L.KeepPlaces(leaving) end
		if type(ns.char.kept) == "table" then ns.char.kept[coming] = nil end
		L.Arrive(yours)
	end
	local step = L.StepOf(opts.step) and opts.step or (ns.char.grow and L.GrowStep()) or (opts.grow == false and #L.STEPS) or nil
	-- Everything you'd taken out goes back in, and the tracked bars to their place in the layout.
	if not opts.fit then ns.char.loose, ns.char.barsAt = {}, nil end
	L.Switch(true)
	-- The plan needs the map at the size it has in this layout (LowMap in Arrange.lua). ShySkin sizes it here. Without
	-- ShySkin it's scaled later, so scale what was measured.
	local skin, shape = Shy.addons.Skin, Console.ROLE[L.Style()]
	local mapScale = shape and shape.mapScale or 1
	if not opts.fit then ns.char.chatColumn = true end   -- before Now, which reads it (L.ChatReach)
	ns.char.mapFit = nil   -- L.Fitted sets it again below
	-- Sizing the map would arrange the screen at once, in the places of the layout you're leaving. Arrange.lua waits a
	-- frame while this is set.
	L.planning = true
	C_Timer.After(0, function() L.planning = nil end)   -- in case an error stops us before it's cleared below
	if skin and skin.SizeMap then skin:SizeMap(mapScale) end
	-- The bars of your version are on already (L.Wear).
	local now = Now(not (yours and yours.toggles) and Furnish(step, opts.pieces ~= false))
	now.fresh = not opts.fit   -- also puts back the game's unit frames, wherever you moved them (GameFrame)
	local mapBox = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
	if mapBox and not (skin and skin.SizeMap) and not ns.Placed(mapBox) then
		local map, k = now.low or now.map, mapScale / (mapBox.givenScale or 1)
		map.width, map.height, map.pastRight, map.pastTop = map.width * k, map.height * k, map.pastRight * k, map.pastTop * k
	end
	-- `stands` is their size in the layout you're leaving. The new one sets it again.
	now.column.menu.stands, now.bagsRow.stands = nil, nil
	if opts.bags ~= nil then L.WithBags(now, opts.bags) end
	if opts.drawer ~= nil then
		now.drawer = opts.drawer and T.db.arrange and true or false
		now.tucked = now.drawer
	end
	-- Only for a new layout or size, so setting up again keeps text sizes you've changed.
	if not again or ns.char.dressed ~= now.size then
		now.wear = L.WEAR[now.size]
		Wear(now.wear)
		ns.char.dressed = now.size
	end
	-- When the damage meter and bars 2 and 3 show. Only set for a new layout, so setting up again keeps your Edit Mode
	-- choice. In a layout with `reveal` we fade the bars ourselves, so those must always be set to show.
	local role = Console.ROLE[now.style]
	if not again or (ns.char.styled or Console.STYLE) ~= now.style then
		local fights = role and role.combat
		now.shows = fights and Enum.DamageMeterVisibility.InCombat or Enum.DamageMeterVisibility.Always
		now.barsShow = Enum.ActionBarVisibleSetting.Always
		ns.char.styled = now.style
	end
	if role and role.reveal then now.barsShow = Enum.ActionBarVisibleSetting.Always end
	-- The threat meter's rows are as tall as the damage meter's bars, which each layout sets for itself.
	if rawget(_G, "DamageMeter") then
		now.threat = ns.Parts.ThreatPiece(L.SavedSize(layout, System.DamageMeter, Meter.BarHeight),
			Slider(System.DamageMeter, Meter.Padding).minValue)
	end
	local wasSystems = (opts.live and opts.fit and again) and Shy.CopyTable(layout.systems) or nil
	local g = L.Fitted(now)
	ns.char.placed, ns.char.written = Write(layout, g, now, again or plated)
	ns.char.drop = g.floor - ((g.xp or 0) + (now.under or 0))
	-- Remembers that this layout moved the game's unit frames, so the next one can put them back (GameFrame).
	ns.char.roleFrames = g.role ~= nil or nil
	ns.char.built = Signature(now)
	ns.char.settle = true
	ns.char.shape, ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil, nil
	if L.WriteYours(layout, yours) then
		ns.char.settle = nil   -- L.Settle would treat the sizes you changed as the layout's defaults
		if skin and skin.SizeMap then skin:SizeMap(L.MapShare()) end
	end
	Visibility(layout, not (again or plated))
	Shy.HUD.EdgeLaid(L.Laid)   -- the plan already leaves room for the windows docked at the screen's edges
	-- Coming from another Edit Mode layout: save its places before we switch, since each layout has a separate table.
	-- L.Arrive comes after the switch, below.
	if not opts.fit and not again and saveLeaving then L.KeepPlaces(leaving) end
	ns.char.out = nil   -- from before this layout was set up
	L.planning = nil
	-- The micro menu's drawer starts closed in a new layout.
	if Shy.Drawer and not (opts.live or opts.keep) then
		if ns.Drawers and ns.Drawers.Menu then ns.Drawers.Menu() end   -- makes the drawer if it isn't there yet
		Shy.Drawer.Reset("menu", "tucked")
	end

	if not opts.live then Shy.HUD.WroteEditMode() end   -- when live, Activate calls it
	if mine then
		saved[mine] = layout
		Shy.HUD.SaveLayouts(info)
		Forget()
		if opts.live then
			if wasSystems and not Fit.NeedsActivate(wasSystems, layout.systems) then
				Shy.HUD.WroteEditMode()
				Fit.Place(layout, ns.char.placed)
			else
				Activate(presets + mine)
			end
		elseif not again then
			SetActive(presets + mine)
		end
	else
		table.insert(saved, index - presets, layout)
		Shy.HUD.SaveLayouts(info)
		local function Add()
			L.Switching()
			C_EditMode.OnLayoutAdded(index, true, false)
		end
		if opts.live then Activate(index, Add) else Add() end
	end
	Forget()
	if not opts.fit and not again then
		if type(ns.char.kept) == "table" then ns.char.kept[coming] = nil end
		L.Arrive(yours)
	end
	if before and not opts.fit then before.picked, before.touched = true, nil end
	C_Timer.After(0, TellRole)   -- the game sends no layout event when only our role layout changed
	if opts.live then
		if not opts.fit then L.Meta.Unfold() end   -- open folded windows, so you see the whole layout
		ShowBars()
		L.LayNow("layout preview")
		C_Timer.After(L.WAIT.settle, function() L.Settle(true) end)
		return true
	end
	Shy.Reload(opts.words or "Your layout is saved. Reload to apply it.")
	return true
end

-- The plate goes on top of the action bars, wherever they are on screen. While L.PlateUp plans a game layout, those are
-- still where your last layout had them. This plans it again once the new layout is up, and saves it if the plate has to
-- move.
function L.PlateAgain()
	Forget()
	local info = C_EditMode.GetLayouts()
	local mine = Mine(info.layouts)
	if not mine then return end
	local layout, now, was = info.layouts[mine], Now(false), ns.char.placed
	local placed, written = Write(layout, Console.Build(now), now, true, nil, true)
	local moved = false
	for key, at in pairs(placed) do
		local had = was[key]
		moved = moved or not had or abs(at[2] - had[2]) > Console.HAIR or abs(at[3] - had[3]) > Console.HAIR
	end
	if not moved then return end
	ns.char.placed, ns.char.written = placed, written
	Shy.HUD.SaveLayouts(info)
	Forget()
	Activate(Presets() + mine)
	T:Apply()
end

-- Turns on the plate alone: only our cooldown manager under your character, with the rest of your screen left as it is.
-- Saves a copy of the layout you're using with just those pieces changed (`plate` in PLACES), and sets ns.char.plate.
-- Returns true, or false and a reason (a key of WHY).
-- opts:
--   live     true: apply it now without a reload, and remember how things were for L.Unpreview
--   preset   copy this game layout instead (Enum.EditModePresetLayouts). See L.UsePreset
--   yours    with preset: your version of it (L.Yours), to show instead of the layout as it ships
--   words    text for the reload window
function L.PlateUp(opts)
	opts = opts or {}
	if InCombatLockdown() then return false, "combat" end
	if L.IsActive() and not opts.preset then return true end   -- a full layout already has it
	if opts.live then
		local ok, why = L.CanSetUp()
		if not ok then return false, why end
		Hold()
	end
	if opts.preset then
		L.KeepYours()
		L.KeepPlaces(L.Key())
	end
	Forget()
	local info = C_EditMode.GetLayouts()
	local saved, presets, active = info.layouts, Presets(), info.activeLayout
	local mine = Mine(saved)
	local again = not opts.preset and mine ~= nil and active == presets + mine and ns.char.plate == true
	local layout, index
	if again then
		layout = saved[mine]
	else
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
		-- The game's Classic has a shorter chat than its Modern. We give both Modern's.
		if opts.preset == Enum.EditModePresetLayouts.Classic then
			local modern = EditModePresetLayoutManager:GetCopyOfPresetLayouts()[Enum.EditModePresetLayouts.Modern + 1]
			local chat, from = Find(layout, Enum.EditModeSystem.ChatFrame), modern and Find(modern, Enum.EditModeSystem.ChatFrame)
			if chat and from then chat.settings = Shy.CopyTable(from.settings) end
		end
		-- "Go back" leads to the layout we copied. For a game layout or the starter, `previous` is already right.
		if not (opts.preset or (ns.char.starter and mine and active == presets + mine)) then
			ns.char.previous = active <= presets and { preset = active } or { name = source.layoutName, type = source.layoutType }
		end
		ns.char.loose, ns.char.out = {}, nil
	end
	ns.char.plate, ns.char.starter = true, nil
	if not again then ns.char.preset = opts.preset end
	if opts.preset then ns.Places.TakeGame(opts.yours ~= nil) end
	L.Switch(true)
	local now = Now(false)
	local g = Console.Build(now)
	ns.char.placed, ns.char.written = Write(layout, g, now, again, nil, true)
	-- It's up to date, so don't offer an update.
	ns.char.shape, ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil, nil
	-- `plate`: a version of the game's layout from before you used our cooldown manager on it only has its places.
	if opts.yours and opts.yours.plate then L.WriteYours(layout, opts.yours) end
	Visibility(layout, not again)
	-- A game layout replaces ours at the same index, and the game ignores a switch to the index in use. So it needs
	-- Activate even when it isn't live.
	local apply = opts.live or opts.preset
	if not apply then Shy.HUD.WroteEditMode() end
	if mine then
		saved[mine] = layout
		Shy.HUD.SaveLayouts(info)
		Forget()
		if apply then Activate(presets + mine) elseif not again then SetActive(presets + mine) end
	else
		table.insert(saved, index - presets, layout)
		Shy.HUD.SaveLayouts(info)
		local function Add()
			L.Switching()
			C_EditMode.OnLayoutAdded(index, true, false)
		end
		if apply then Activate(index, Add) else Add() end
	end
	if opts.preset and not opts.live then owed = nil end   -- we ask for the reload ourselves, below
	Forget()
	if opts.preset then
		L.Arrive(opts.yours)
		if before then before.picked, before.touched = true, nil end
		if ns.Bars then ns.Bars.Game() end
	end
	T:Apply()
	if opts.preset and not (opts.yours and opts.yours.plate) then L.PlateAgain() end
	if opts.live then return true end
	Shy.Reload(opts.words or "Your cooldown manager is set. Reload to see it.")
	return true
end

-- Turns the plate alone off and goes back to the layout you had before it. opts.live: without a reload.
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
		SetActive(target)
	end
	Forget()
	T:Apply()
	if not opts.live then Shy.Reload("Your cooldown manager is the game's again. Reload to finish.") end
	return true
end

-- Which bars will be on after L.SetUp with these opts, in GetActionBarToggles order. Has to match Furnish.
local function Wanted(opts)
	if opts.yours and opts.yours.toggles then return Shy.CopyTable(opts.yours.toggles) end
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

-- Whether the bars are already on and off as in `want`.
local function BarsMatch(want)
	for _, def in ipairs(TOGGLED) do
		if Shy.Bars.On("bar" .. def.bar) ~= (want[def.toggle] and true or false) then return false end
	end
	return true
end

-- Tries a layout live: turns its bars on first, then calls L.SetUp once they show, because it measures them. With
-- ShyBars that's right away, while the game's bars wait for the server. A newer pick replaces one that's still waiting.
-- Takes L.SetUp's size, style and opts, and also:
--   opts.settle   wait a moment even if no bar changes, for something else you just turned on
--   opts.picked   you picked a different layout, so turn off the gryphons for it
--   opts.yours    show your version of the layout (L.TryYours)
-- done() runs once the layout is on screen.
local WEAR_WAIT = 0.1
function L.Wear(size, style, opts, done)
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() then return false, "gamepad" end
	local ok, why = L.CanSetUp()
	if not ok then return false, why end
	local trying = before ~= nil
	Hold()
	if not opts.fit then L.KeepYours() end
	if opts.picked then ns.GryphonsOff(style) end
	L.TakeSwing()
	local token = {}
	wearing = token
	local want, settle = Wanted(opts), opts.settle
	if not BarsMatch(want) then
		KeepBars()
		settle = true
	end
	local function Go()
		if wearing ~= token then return end
		wearing = nil
		if InCombatLockdown() then
			-- A fight started while the bars were switching. Put them back, unless you were already trying a layout.
			if not trying then L.Unpreview() end
			return
		end
		L.SetUp(size, style, { grow = opts.grow, step = opts.step, pieces = false, live = true, fit = opts.fit, design = opts.design,
			yours = opts.yours, kept = true })
		if done then done() end
	end
	local set = {}
	for _, def in ipairs(TOGGLED) do set["bar" .. def.bar] = want[def.toggle] and true or false end
	Shy.Bars.Want(set, { by = "console", done = function()
		if settle and not Shy.Bars.Provided() then C_Timer.After(WEAR_WAIT, Go) else Go() end
	end })
	return true
end

-- The index of the layout you had before ours, or of the game's default if you've deleted it.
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

-- Switches back to the layout you had before. Ours stays in Edit Mode's list.
function L.GoBack()
	if InCombatLockdown() then return false, "combat" end
	if not (L.IsActive() or L.Started()) then return false, "elsewhere" end
	local target = Previous()
	local leaving, coming = L.Key(), L.KeyAt(target)
	L.KeepYours()
	-- Before the switch, because there is one table of places per Edit Mode layout.
	L.KeepPlaces(leaving)
	Shy.HUD.WroteEditMode()
	SetActive(target)
	Forget()
	ns.Places.TakeGame(true)
	L.Recall(coming)
	Shy.Reload("You're back on your old layout. Reload to finish.")
	return true
end

-- Switches back to our saved layout after another one was put on. The game does that itself when gamepad mode turns off.
-- opts.live: without a reload.
function L.Return(opts)
	local live = opts and opts.live
	if InCombatLockdown() then return false, "combat" end
	if L.Pad() and not live then return false, "gamepad" end
	local info = C_EditMode.GetLayouts()
	local mine = Mine(info.layouts)
	if not mine then return false, "none" end
	local leaving = L.Key()
	-- After gamepad mode our pieces never left our layout (Switch.lua), so there is nothing to save or put back.
	local still = ns.Switch ~= nil and ns.Switch.Still()
	if not still then
		L.KeepYours()
		L.KeepPlaces(leaving)
	end
	if live then Activate(Presets() + mine) else
		Shy.HUD.WroteEditMode()
		SetActive(Presets() + mine)
	end
	Forget()
	if not still then L.PutOut() end
	if not still and L.Key() ~= leaving then L.Recall(L.Key()) end
	T:Apply()
	if not live then Shy.Reload("Your layout is back. Reload to finish.") end
	return true
end

-- Whether you have a layout of ours for mouse and keyboard, even while you're in gamepad mode.
function L.KeysOurs()
	local char = ns.char
	if not char then return false end
	local keys = (char.side or "keys") == "keys" and char or L.Away()
	return keys.plate == true or keys.built ~= nil
end

-- Switches to the game's Modern or Classic layout (`preset`: Enum.EditModePresetLayouts). If you use our cooldown
-- manager you keep it, in a copy of that layout.
local GAME_WORDS = "Your layout changed. Reload to finish."
function L.UsePreset(preset)
	if InCombatLockdown() then return false, "combat" end
	if L.Plated() then return L.PlateUp({ preset = preset, words = GAME_WORDS }) end
	L.KeepYours()
	L.KeepPlaces(L.Key())
	Shy.HUD.WroteEditMode()
	SetActive(preset + 1)
	Forget()
	ns.Places.TakeGame()
	L.Arrive()
	if ns.Bars then ns.Bars.Game() end
	Shy.Reload(GAME_WORDS)
	return true
end
-- L.UsePreset without a reload, so you can try it: L.Keep keeps it and L.Unpreview puts everything back. nil tries the
-- layout you had before ours, as you left it. yours: your version of the game's layout (L.TryYours).
-- Returns true, or false and a reason.
function L.TryGame(preset, yours)
	if InCombatLockdown() then return false, "combat" end
	local target = not preset and Previous() or nil
	if L.Previewing() then
		L.KeepYours()
		L.Unpreview()
	end
	if preset and L.Plated() then return L.PlateUp({ preset = preset, live = true, yours = yours }) end
	Hold()
	L.KeepYours()
	L.KeepPlaces(L.Key())
	Activate(target or preset + 1)
	Forget()
	ns.Places.TakeGame(not preset or yours ~= nil)
	if preset then L.Arrive(yours) else L.Recall(L.KeyAt(target)) end
	before.picked, before.touched = true, nil
	-- Puts ShyBars where this layout has the game's bars, so it comes after Activate.
	if ns.Bars then ns.Bars.Game() end
	T:Apply()
	return true
end

-- Whether you're on this game layout, or on a copy of it with our cooldown manager.
function L.OnPreset(preset)
	local info = Layouts()
	if info == nil then return false end
	if info.activeLayout == preset + 1 then return true end
	return ns.char ~= nil and ns.char.preset == preset and L.Plated()
end


-- Reads a game layout, for its picture (Preview.lua):
--   L.Shipped(preset) -> layout                       nil if the game's layouts can't be read yet
--   L.ShippedAt(layout, frame) -> anchorInfo, entry   where a game frame goes. nil if the layout doesn't place it
--   L.ShippedSize(entry) -> width, height             for action bars, chat, the menu, the bags and the experience bar.
--                                                     nil for anything else
function L.Shipped(preset)
	for _, layout in ipairs(Kept.ShippedPresets() or Kept.NONE) do
		if layout.layoutIndex == preset then return layout end
	end
	return nil
end
-- The Edit Mode layout you had before ours, or nil if it's gone.
function L.Before()
	local was = ns.char and ns.char.previous
	if not was then return nil end
	if was.preset then return L.Shipped(was.preset - 1) end
	for _, layout in ipairs(Layouts().layouts) do
		if layout.layoutName == was.name and layout.layoutType == was.type then return layout end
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
-- A Size setting as a share of the natural size. 1 if the layout doesn't say.
local function SizeShare(entry, setting)
	local size = Value(entry, setting)
	local slider = size and Slider(entry.system, setting)
	if not slider then return 1 end
	return (slider.ConvertValue and slider:ConvertValue(size, true) or size) / 100
end
function L.ShippedSize(entry)
	-- These frames can be shrunk or hidden now, so their size comes from what's in them.
	if entry.system == System.MicroMenu or entry.system == System.Bags then
		local menu = entry.system == System.MicroMenu
		local natural = menu and Into.Natural(_G.MicroMenu, K.MENU_NATURAL) or Into.Natural(BagsBar, K.BAGS_NATURAL)
		local k = SizeShare(entry, menu and Enum.EditModeMicroMenuSetting.Size or Enum.EditModeBagsSetting.Size)
		return natural.w * k, natural.h * k
	elseif entry.system == System.StatusTrackingBar then
		local bar = MainStatusTrackingBarContainer
		return bar:GetExpectedWidth() * SizeShare(entry, Enum.EditModeStatusTrackingBarSetting.Size), bar:GetHeight()
	end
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

-- Whether you've hidden the game's gryphons in Edit Mode. given: a layout to ask about instead of the one in use.
function L.CapsHidden(given)
	local info = Layouts()
	local presets = Presets()
	local layout = given
		or info and info.activeLayout and info.activeLayout > presets and info.layouts[info.activeLayout - presets]
	if not layout then return false end
	local cap = Find(layout, Enum.EditModeSystem.MainActionBarEndCap, Enum.EditModeMainActionBarEndCapSystemIndices.EndCapLeft)
	return cap ~= nil and Value(cap, Enum.EditModeMainActionBarEndCapSetting.Hidden) == 1
end

-- Whether a layout hides the art around the main bar, gryphons included.
function L.BarArtHidden(layout)
	local main = Find(layout, Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.MainBar)
	return main ~= nil and Value(main, Enum.EditModeActionBarSetting.HideBarArt) == 1
end

-- Undoes everything for Shy.Leave: deletes our layout, goes back to the one you had before, and puts the bars and game
-- settings back. Your layout and size picks are kept in case you set up again.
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
		L.Switching()
		Shy.HUD.SaveLayouts(info)
		C_EditMode.OnLayoutDeleted(presets + mine)
		Activate(target)
	end
	local bars = ns.char.barsWas
	if bars then Shy.Bars.Want(Shy.Bars.FromSwitches(bars), { by = "console" }) end
	ns.char.barsWas, ns.char.furnished, ns.char.previous = nil, nil, nil
	ns.char.plate, ns.char.preset, ns.char.starter, ns.char.placed, ns.char.written = nil, nil, nil, {}, nil
	if ns.Bars then ns.Bars.Give() end
	for _, cvar in ipairs({ K.VIEWER_CVAR, K.DISPLAY_CVAR }) do
		local ships = C_CVar.GetCVarDefault(cvar)
		if ships ~= nil and C_CVar.GetCVar(cvar) ~= ships then C_CVar.SetCVar(cvar, ships) end
	end
	return true
end

-- Layout updates
--
-- Raise L.SHAPE when a release changes where our layouts put things in Edit Mode. Players who set up before then get
-- offered the new places (Update.lua). Anything they've moved or changed themselves stays as it is (Untouched), and
-- L.UndoUpdate puts the old layout back. The gamepad screen updates by itself, without asking (L.PadCurrent).
L.SHAPE = 7

-- Whether an update would switch this layout from the game's action bars to ShyBars.
function L.BarsWaiting()
	return ns.Bars ~= nil and not ns.char.plate and (ns.char.shape or 0) < L.SINCE.bars and not L.OurBars()
		and C_AddOns.DoesAddOnExist(ns.Bars.NAME)
end

-- Returns the game's layout info and the index of our layout in it, or nil if you aren't using ours.
-- fresh: get a new copy that's safe to change. Without it you get the shared one, for reading only.
local function InUse(fresh)
	local info = fresh and C_EditMode.GetLayouts() or Layouts()
	local mine = Mine(info.layouts)
	if not (mine and info.activeLayout == Presets() + mine and not ns.char.starter) then return nil end
	return info, mine
end

-- How many systems differ in position or settings between two copies of a layout.
local function CountMoved(a, b)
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

-- Works out an update without saving it. Returns how many systems it would change and what Commit needs, or nil if you
-- aren't using a layout of ours.
local function Updated(fresh)
	local info, mine = InUse(fresh)
	if not info then return nil end
	local layout = info.layouts[mine]
	local now = Now()
	now.column.menu.stands, now.bagsRow.stands = nil, nil
	local g = Console.Build(now)
	local copy = Shy.CopyTable(layout)
	local placed, written = Write(copy, g, now, true, true, ns.char.plate == true)
	return CountMoved(layout, copy), info, mine, copy, placed, written, g.floor - ((g.xp or 0) + (now.under or 0))
end

-- Saves an update. Systems it didn't change keep their old entries in ns.char.placed and written, so L.Custom still
-- knows which ones you've moved.
local function Commit(info, mine, copy, placed, written)
	local kept, set = Shy.CopyTable(ns.char.placed or {}), Shy.CopyTable(ns.char.written or {})
	for key, at in pairs(placed) do kept[key] = at end
	for key, values in pairs(written) do set[key] = values end
	ns.char.placed, ns.char.written = kept, set
	info.layouts[mine] = copy
	Shy.HUD.SaveLayouts(info)
	Forget()
end

-- How many things a waiting update would change. 0: up to date, or you skipped it. nil: updates don't apply here.
function L.UpdateWaiting()
	if L.Pad() then return nil end
	if not ((ns.char.built and L.IsActive()) or L.Plated()) then return nil end
	if L.OnGame() then return nil end
	if (ns.char.shape or 0) >= L.SHAPE or (ns.char.skipped or 0) >= L.SHAPE then return 0 end
	local moved = Updated()
	if moved and L.BarsWaiting() then moved = moved + 1 end
	if moved == 0 then ns.char.shape = L.SHAPE end
	return moved
end

-- Applies the update and asks for a reload if anything changed.
function L.Update()
	if InCombatLockdown() then return false, "combat" end
	if not ns.char or L.UpdateWaiting() == nil then return false, "elsewhere" end
	Forget()
	-- Switch to ShyBars first. With those on, the update leaves the game's bars alone.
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
		-- Settle after the reload, as setup does, but not if the layout already didn't fit your screen.
		if not ns.char.plate and not L.IsStale() then ns.char.settle = true end
		Commit(info, mine, copy, placed, written)
		ns.char.drop = drop
		ns.char.updated = true
	end
	ns.char.shape, ns.char.skipped = L.SHAPE, nil
	if moved > 0 then Shy.Reload("Your layout is updated. Reload to finish.") end
	return true, moved
end

-- Applies any update to the gamepad screen as it comes up, live and without asking. Returns how many things changed.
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

-- Stops asking about this update. A later one still asks.
function L.SkipUpdate()
	ns.char.skipped = L.SHAPE
end

-- Puts the layout back as it was before the update, and doesn't offer that update again.
function L.UndoUpdate()
	if InCombatLockdown() then return false, "combat" end
	local undo = ns.char.undo
	if not undo then return false, "undone" end
	Forget()
	local info, mine = InUse(true)
	if not info then return false, "elsewhere" end
	info.layouts[mine].systems = undo.systems
	ns.char.placed, ns.char.written, ns.char.shape, ns.char.settle = undo.placed, undo.written, undo.shape, undo.settle
	ns.char.drop = undo.drop
	ns.char.skipped, ns.char.undo, ns.char.updated = L.SHAPE, nil, nil
	Shy.HUD.SaveLayouts(info)
	Forget()
	if undo.bars and ns.Bars then ns.Bars.Give() end
	Shy.Reload("Your layout is back as it was. Reload to finish.")
	return true
end

-- What we tell you for each reason these functions return. They start lower case because chat puts our name in front.
local WHY = {
	combat = "you're in combat. Try again after combat.",
	full = "this character has no free Edit Mode layout slots. Delete a layout in Edit Mode, then set up again.",
	none = "couldn't read your current layout. Open and close Edit Mode once, then try again.",
	elsewhere = "you aren't using one of our layouts.",
	undone = "there's no layout update to put back.",
	gamepad = "our layouts are for keys and mouse. On a gamepad, pick where your frames go in /shy screen.",
	keys = "that's for Gamepad UI. Turn it on in the game's options first.",
}

-- For slash commands and buttons: passes `ok` through, and prints the reason if it's false.
function L.Report(ok, why)
	if not ok then T:Print(WHY[why]) end
	return ok
end

-- Whether L.SetUp would work right now. Returns true, or false and a reason.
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

-- A reason as a full sentence, for windows.
function L.Words(why)
	return (WHY[why]:gsub("^%l", string.upper))
end

-- Fitting the layout again when something around it changes
--
-- This happens live when a side bar is turned on that the layout has no place for, and when the screen changes size. It
-- waits until combat ends, and does nothing while setup is open.

local barsOwed   -- bars changed in combat, so fit the layout afterwards
-- Which bars to fit the layout for, as an L.StepOf step: all of them if ShyKeys needs them, or the ones you have on.
function L.BarsNow()
	if Shy.Keys and Shy.Keys.Wanted and Shy.Keys.Wanted() then return L.KEYED end
	local on = L.Toggles()
	return { bar2 = on[1] and true or false, bar3 = on[2] and true or false, right = on[3] and true or false,
		left = on[4] and true or false }
end
-- The side bars ("right", "left") that are on but have no place in your layout.
local function Unplaced()
	local right, left = RackBars()
	local out = {}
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
-- Runs when something other than a layout turned bars on or off, like ShyKeys.
local function BarsSwitched()
	if not L.IsActive() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return end
	if InCombatLockdown() then
		barsOwed = true
		return
	end
	barsOwed = nil
	-- A layout you just picked is still waiting for its bars and will fit them. L.Wear here would cancel that pick.
	if wearing then return end
	local unplaced = Unplaced()
	-- On the old rules a layout's places depend on which bars are on.
	if #unplaced == 0 and not (ns.Places.old and L.IsStale()) then return end
	-- Pin a new side bar open, so it doesn't end up hidden in a drawer.
	for _, key in ipairs(unplaced) do Shy.Settings.Change("Dock", "side." .. key, true) end
	local trying = L.Previewing()
	L.Wear(L.Size(), L.Style(), { step = L.BarsNow(), fit = true }, function()
		if not trying then L.Keep() end
	end)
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
		if barsFight.under then
			L.FitScreen()
			L.FitAround()
		end
		if barsFight.pet then L.FitPet() end
		if barsFight.column then L.FitColumn() end
		return
	end
	-- Wait until the game has loaded its bars and layouts.
	C_Timer.After(L.LOGIN_LOOK, function()
		if Shy.Keys and Shy.Keys.Wanted and Shy.Keys.Wanted() and L.IsActive() and #Unplaced() > 0 then BarsSwitched() end
		L.FitScreen()   -- the screen can change size while you're logged out
		L.FitMap()
		L.FitPet()
	end)
end)

-- Applies the layout's places for the screen you have now. While you're dragging something it waits until you let go.
local function Refit()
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
	if wearing or not L.IsStale() then return end   -- a layout still waiting for its bars gets fitted anyway
	local trying = L.Previewing()
	L.Wear(L.Size(), L.Style(), { step = L.BarsNow(), fit = true }, function()
		if not trying then L.Keep() end
	end)
end

-- Looks the layout's places up again after the screen changed size, live. Windows you moved stay where you put them. If
-- you've edited the game's pieces it does nothing, and the Screen page offers a refit instead.
function L.FitScreen()
	if wearing or not L.IsActive() or not L.OtherScreen() then return end
	local info = Layouts()
	if L.Edited(info.layouts[info.activeLayout - Presets()]) then return end
	Refit()
end
-- Dragging the edge of the game's window sends many of these, so only the last one counts.
Shy:On("SHY_SCREEN", function()
	local token = {}
	barsFight.screen = token
	C_Timer.After(L.WAIT.settle, function()
		if barsFight.screen == token then L.FitScreen() end
	end)
end)

-- How much room the saved layout already leaves at the "top" or "foot" of the screen for windows docked there. ShyCore
-- only moves the game's frames by what's missing (Shy.HUD.EdgeLaid).
function L.Laid(edge)
	local built = ns.char and ns.char.built
	if type(built) ~= "string" or not L.IsActive() then return 0 end
	if not ns.Places.old then return math.huge end   -- our layouts' places are written, so nothing is missing
	return tonumber(built:match(" " .. edge .. "(%d+)")) or 0
end

-- For characters on the old rules (Before.lua). Their layout's places depend on what's around them: the experience bar,
-- ShyPanel's info bars, the chat's button column, and the borders of the look. ShyBars' bars follow the plan at once, but
-- the pet bar, chat and the damage meter are where Edit Mode has them, so the layout is saved again when one of those
-- changes. On the written places these do nothing.

-- Fits the whole layout, if it's out of date.
function L.FitAround()
	if ns.Places.old then Refit() end
end
-- Fits the bars to the minimap in a layout that has it between them. If you've moved the minimap away, it does nothing.
function L.FitMap()
	if not (ns.Places.old and L.IsActive()) then return end
	local role = Console.ROLE[L.Style()]
	local map = MinimapCluster and Shy.HUD.Adopted(MinimapCluster)
	if role and role.map == "mid" and map and not ns.Placed(map) then Refit() end
end
-- Saves the pet bar's planned position in Edit Mode if it differs from the one there. Does nothing if you moved the bar.
-- Returns whether it was moved.
function L.FitPet()
	barsFight.pet = nil
	if not (ns.Places.old and L.IsActive() and L.OurBars()) or L.Pad() then return false end
	-- Setup, a layout you're trying and Edit Mode all save the layout themselves. Afterwards this runs again.
	if wearing or L.Previewing() or Shy.HUD.IsUnlocked() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return false end
	if InCombatLockdown() or Shy.HUD.InHand() then
		barsFight.pet = true
		return false
	end
	local key = Key(System.ActionBar, Bar.PetActionBar)
	local was = L.InPlace(System.ActionBar, Bar.PetActionBar) and ns.char.placed[key]
	local row = was and L.Plan().petRow
	if not row or abs(was[3] - row) < Console.HAIR then return false end
	local info, mine = InUse(true)
	if not info then return false end
	local at = Find(info.layouts[mine], System.ActionBar, Bar.PetActionBar).anchorInfo
	at.offsetY = row
	-- A new table, because L.UndoUpdate may still use the old one.
	ns.char.placed[key] = { was[1], was[2], row, was[4] }
	Shy.HUD.WroteEditMode()
	Shy.HUD.SaveLayouts(info)
	Forget()
	-- Saving moves nothing. Switching to the layout again would place every piece in it, and only this one has moved.
	Shy.HUD.AnchorGame(PetActionBar, at.point, _G[at.relativeTo] or UIParent, at.relativePoint, at.offsetX, row)
	Shy.Housings.Groups.Soon(true)
	return true
end
-- Written places only: gives the chat its planned width after the game's button column was turned on or off, so the panel
-- with the column keeps the same outline. Does nothing if you moved or resized the chat. Returns whether it changed.
function L.FitColumn()
	barsFight.column = nil
	-- A copy of the places saved by an older version keeps the chat's saved width too.
	if ns.Places.old or not ns.Places.Holds() or not L.IsActive() or L.Pad() then return false end
	-- Setup, a layout you're trying and Edit Mode all save the layout themselves.
	if wearing or L.Previewing() or Shy.HUD.IsUnlocked() or (Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen()) then return false end
	if InCombatLockdown() or Shy.HUD.InHand() then
		barsFight.column = true
		return false
	end
	local info, mine = InUse(true)
	if not info then return false end
	local frame, key = _G.ChatFrame1, Key(System.ChatFrame)
	local entry, written = Find(info.layouts[mine], System.ChatFrame), ns.char.written and ns.char.written[key]
	local box = frame and Shy.HUD.Adopted(frame)
	if not (frame and entry and written and Untouched(entry, key)) or (box and Shy.HUD.HasSize(box)) then return false end
	local chat = L.Plan().chat
	local hundreds, rest = floor(chat.width / 100), chat.width % 100
	if Value(entry, Chat.WidthHundreds) == hundreds and Value(entry, Chat.WidthTensAndOnes) == rest then return false end
	Set(entry, Chat.WidthHundreds, hundreds)
	Set(entry, Chat.WidthTensAndOnes, rest)
	written[Chat.WidthHundreds], written[Chat.WidthTensAndOnes] = hundreds, rest
	Shy.HUD.WroteEditMode()
	Shy.HUD.SaveLayouts(info)
	Forget()
	frame:SetSize(chat.width, chat.height)
	return true
end
do
	local function Around() C_Timer.After(0, L.FitAround) end
	local function Pet() C_Timer.After(L.WAIT.settle, L.FitPet) end
	Shy:On("SHY_XP_PLACE", Around)
	Shy:On("SHY_PANEL_PLACE", Around)
	Shy:On("SHY_HUD_STACK", function(host) if host and host.edge then Around() end end)
	Shy:On("SHY_CHAT_COLUMN", function()
		if not (ns.char and ns.char.chatColumn) then return end
		if ns.Places.old then Around() else C_Timer.After(0, L.FitColumn) end
	end)
	-- "Docked backgrounds": joined and separate housings need different room.
	Shy:On("SHY_SETTING", function(_, key) if key == "groupStyle" then Pet() end end)
	Shy:On("SHY_SETUP_SAVED", Pet)
	Shy:On("SHY_TRYING", function(on) if not on then Pet() end end)
	Shy:On("SHY_HUD_LAYOUT", function(on) if not on then Pet() end end)
	-- A new look can change the borders around the minimap and the bars. SHY_THEME also fires for a new color, which can't.
	local worn, made
	Shy:On("SHY_THEME", function()
		local look, stamp = Shy.Theme.Look(), Shy.Theme.LookStamp()
		if worn == look and made == stamp then return end
		worn, made = look, stamp
		C_Timer.After(L.WAIT.settle, function()
			L.FitMap()
			L.FitPet()
		end)
	end)
end

-- The timers wait a frame, because the new place is only saved after this message.
Shy:On("SHY_HUD_MOVED", function(box)
	if box and MinimapCluster and box == Shy.HUD.Adopted(MinimapCluster) then C_Timer.After(0, L.FitMap) end
	if barsFight.hand and not Shy.HUD.InHand() then C_Timer.After(0, ns.Places.old and L.FitAround or L.FitScreen) end
	if barsFight.pet and not Shy.HUD.InHand() then C_Timer.After(0, L.FitPet) end
	if barsFight.column and not Shy.HUD.InHand() then C_Timer.After(0, L.FitColumn) end
end)
-- Lays out the housings now instead of next frame, and places what depends on them: the pet bar on the old rules, and the
-- leave button above the bars. Does nothing in combat. The game's bars have no group housings.
function L.Rehouse()
	if InCombatLockdown() then return end
	if ns.Bars and ns.Bars.Ours() then
		Shy.Housings.Groups.Lay()
		if L.FitPet() then Shy.Housings.Groups.Lay() end
	end
	if ns.Extras then ns.Extras.Now() end
end

-- For other addons

-- Whether you're using one of our layouts. The message SHY_CONSOLE is sent when it changes.
function T:ConsoleActive()
	return L.IsActive()
end

-- The layout you picked, or nil if you aren't using one of ours. design: its number in Console.DESIGNS.
function T:Layout()
	if not L.IsActive() then return nil end
	local style = L.Style()
	return { style = style, size = L.Size(), grow = L.Grows(), design = Console.Rev(style) }
end

-- Where ShyPanel's info bars go: "split" (one under chat, one under the damage meter), "under" (under your action bars),
-- or nil for under the map. Then true if there's only room for one bar: the game's layouts on a shorter screen.
function T:PanelPlace()
	if L.IsActive() then
		-- Only the cached plan is read, because ShyPanel asks often and making a plan asks ShyPanel.
		local g = Console.kept.g
		return Console.Panel(L.Style(), g and g.set)
	end
	if L.Pad() and L.Plated() then return "split" end
	-- The written places of the game's layouts have room for one bar, under the damage meter.
	if ns.Places.Game() then return "split", true end
	local tall = UIParent:GetHeight()
	if tall >= K.PANELS_TALL.two or not L.OnGame() then return nil end
	return tall < K.PANELS_TALL.one and "split" or nil, true
end

-- Whether a layout fits your screen. Returns true, or false and a sentence saying why ("unknown" if there's no such
-- layout).
function T:LayoutFits(style)
	style = Console.Known(style)
	if not Console.STYLES[style] then return false, "unknown" end
	return Console.Fits(style, UIParent:GetWidth(), UIParent:GetHeight(), nil, Designs.Ruled(style))
end

function T:LayoutName(style)
	return ns.Preview and ns.Preview.STYLES[Console.Known(style)] or nil
end

-- Sets up a layout and asks for a reload. words: text for the reload window. Returns the same as L.SetUp.
function T:SetLayout(style, size, grow, words)
	style = Console.Known(style)
	if not Console.STYLES[style] then return false, "unknown" end
	return L.SetUp(Console.SIZES[size] and size or L.Size(), style, { grow = grow and true or false, words = words })
end

-- Goes back to the layout you had before ours.
function T:LayoutBack()
	return L.GoBack()
end
