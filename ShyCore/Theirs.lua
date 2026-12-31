-- Shy.HUD.Theirs: saves the positions and settings of the game's frames from our Edit Mode.
--
-- Our Edit Mode can move every frame the game's Edit Mode can (Frames.lua makes a box for each). While you arrange, a
-- frame's new position is saved in our settings (core.db.hud). On Save, Write copies it into the game's active layout
-- and removes ours. So both Edit Modes agree, and the position stays if the addons are turned off.
--
-- The game accepts a changed layout, but doesn't move anything until it loads the layouts again. Switching to another
-- layout and back makes it do that (Refresh).
--
-- Positions stay in our settings instead when:
--   you're in combat         until the next Save
--   a preset is active       the game doesn't let anyone change presets
--   gamepad mode is on       saving a layout then needs a reload (Shy.HUD.SaveLayouts). Frame settings are still saved,
--                            because only the game can apply those
--   an addon places it       HUD.Seated
--   the game ignores it      some frames don't move to the saved position. Write checks that for each one
--
-- A frame's settings come from the table the game's Edit Mode uses for its settings list, so new frames work without changes
-- here. RULES has what the game decides in code instead. Changed settings wait here until Save too, and then the frame
-- shows them. If Edit Mode closes without Save, they're still there the next time.
--
-- Half a second after a Save, Check compares everything again. If something doesn't match, it raises an error for the
-- error list and the player sees nothing.
--
--   Shy.HUD.Theirs.Waiting() -> { box, ... }   the frames with a position to save. Empty in gamepad mode
--   Shy.HUD.Theirs.Write() -> n, why, sets     saves everything. n: positions saved. why, if none: "preset", "fight",
--                                              "gamepad" or nil. sets: how many settings were saved
--   Shy.HUD.Theirs.Preset() -> bool            whether the active layout is a preset
--   Shy.HUD.Theirs.Anchor(frame) -> anchor     a frame's current position, in the format of the game's layouts
--   Shy.HUD.Theirs.Rows(box) -> { row, ... }   a frame's settings, as the game's Edit Mode would list them now. A row:
--       key, label, kind ("toggle", "slider" or "choice"), get(), set(value), unsaved(),
--       changed(), reset()              compares with the game's default / sets it
--       min, max, step, format(value)   for a slider. ends = { low, high }: texts for its ends, if the game shows no
--                                       number
--       items = { { value, text }, ... }   for a choice
--       A setting for which box.hidesRow(setting) returns true is left out
--   Shy.HUD.Theirs.DropHidden(box)             undoes the unsaved values of the settings box.hidesRow leaves out
--   Shy.HUD.Theirs.Fixed() -> why              "preset" if settings can't be changed, else nil
--   Shy.HUD.Theirs.Layout() -> name, preset    the layout that Save writes to
--   Shy.HUD.Theirs.Unsaved(box) -> n           how many settings are unsaved. box nil: of all frames
--   Shy.HUD.Theirs.Revert(box)                 undoes its unsaved settings and position
--   Shy.HUD.Theirs.ResetPlace(box)             the game's default position, applied on Save
--   Shy.HUD.Theirs.PlaceWaits(box) -> bool     whether ResetPlace is waiting for Save
--   Shy.HUD.Theirs.AtHome(box) -> bool         whether it's at its default position, or will be after Save
-- Fires "SHY_HUD_THEIRS" when a setting changed, here or in the game's layout.

local HUD = Shy.HUD
local core = Shy.core

local T = {}
HUD.Theirs = T

local function Known(v) return type(v) == "number" and not issecretvalue(v) end
local function Round(v) return math.floor(v * 100 + 0.5) / 100 end

-- Measured from the nearest corner of the screen, so it's right on any screen size, and in the frame's scale. If
-- the frame is raised for a moment (HUD.Lifted, like the chat while you type), uses the position it goes back to.
function T.Anchor(frame)
	local left, bottom, width, height = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (Known(left) and Known(bottom) and Known(width) and Known(height)) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local across, up = UIParent:GetWidth() / s, UIParent:GetHeight() / s
	local right, top = left + width, bottom + height
	bottom = bottom - HUD.Lifted(frame) / s
	local side = (left + right) / 2 > across / 2 and "RIGHT" or "LEFT"
	local end_ = (bottom + top) / 2 > up / 2 and "TOP" or "BOTTOM"
	local point = end_ .. side
	return { point = point, relativeTo = "UIParent", relativePoint = point,
		offsetX = Round(side == "LEFT" and left or right - across),
		offsetY = Round(end_ == "BOTTOM" and bottom or top - up) }
end

-- Returns the game's layouts, the active one (nil if it's a preset), and its index. GetLayouts copies everything each
-- time, so this uses the copy Shy.Layouts has. fresh: get a new copy, to change it.
local function Active(fresh)
	local kept = not fresh and Shy.Layouts
	local info
	if kept then info = kept.Store() else info = C_EditMode.GetLayouts() end
	local index = info and info.activeLayout
	if not index then return nil end
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	if index <= presets then return info, nil, index end
	return info, info.layouts[index - presets], index
end

function T.Preset()
	local info, layout = Active()
	return info ~= nil and layout == nil
end

local function System(layout, system, index)
	for _, entry in ipairs(layout.systems or {}) do
		if entry.system == system and entry.systemIndex == index then return entry end
	end
end

-- Leaves out docked frames, because the game's layouts can't hold that, frames an addon places, and frames the game
-- didn't move the last time, until you move them again.
local ours = {}   -- [box] = { x, y }: the position the game ignored
function T.Waiting()
	local list = {}
	if HUD.PadHolds() then return list end
	HUD.Each(function(box)
		local frame, saved = box.foreign, core.db.hud[box.id]
		local refused = ours[box]
		if frame and box.editMode and not box.retired and frame.system and saved and saved.x and not saved.dockTo
			and not HUD.Seated(box) and not (refused and refused[1] == saved.x and refused[2] == saved.y) then
			list[#list + 1] = box
		end
	end)
	return list
end

---------------------------------------------------------------------------
-- Saved and unsaved settings
---------------------------------------------------------------------------

-- want     the values you set, if different from `first`: [layout][frame key][setting]
-- first    the layout's values when you first changed them, in the same form
-- left     the unsaved values from when Edit Mode was last closed
-- pieces   [frame key] = box
-- PLACE    an extra setting for the frame's position: "default" or "own"
-- KEEPER   the id under which HUD.Undo saves `want`
-- placing  true while ResetPlace runs. wrote: what the last Save wrote: { places, settings }
local S = { want = {}, first = {}, left = nil, pieces = {}, PLACE = "place", KEEPER = "game.settings" }
T.S = S

-- The active layout, read once and kept until Stale. key: its type and name, for S.want and S.first (nil for a preset).
-- systems: its frames. byKey: the same by frame key. maps: [frame key][setting] = value.
local now = { read = false, byKey = {}, maps = {} }

local function Stale()
	now.read = false
end

local function KeyOf(system, index) return system .. ":" .. (index or 0) end

local function Read()
	if now.read then return now end
	now.read = true
	local info, layout, index = Active()
	now.index, now.layout, now.key, now.systems, now.preset, now.name = index, layout, nil, nil, false, nil
	if layout then
		now.key = (layout.layoutType or 0) .. ":" .. (layout.layoutName or "")
		now.systems, now.name = layout.systems, layout.layoutName
	elseif info then
		now.preset = true
		local presets = EditModePresetLayoutManager and EditModePresetLayoutManager.presetLayoutInfo
		local preset = presets and presets[index]
		if preset then now.systems, now.name = preset.systems, preset.layoutName end
	end
	wipe(now.byKey)
	wipe(now.maps)
	for _, entry in ipairs(now.systems or {}) do
		now.byKey[KeyOf(entry.system, entry.systemIndex)] = entry
	end
	return now
end

function T.Layout()
	local state = Read()
	return state.name, state.preset
end

function T.Fixed()
	return Read().preset and "preset" or nil
end

-- A setting's value in the layout, or nil if it isn't in there.
local function Stored(key, setting)
	local entry = Read().byKey[key]
	if not entry then return nil end
	if setting == S.PLACE then return entry.isInDefaultPosition and "default" or "own" end
	local map = now.maps[key]
	if not map then
		map = {}
		for _, kept in ipairs(entry.settings or {}) do map[kept.setting] = kept.value end
		now.maps[key] = map
	end
	return map[setting]
end

local function Deep(root, a, b)
	root[a] = root[a] or {}
	root[a][b] = root[a][b] or {}
	return root[a][b]
end

-- Removes a value, and the tables it leaves empty. Undo would see an empty table as a change.
local function Clear(root, a, b, key)
	local inner = root[a] and root[a][b]
	if not inner then return end
	inner[key] = nil
	if next(inner) == nil then root[a][b] = nil end
	if next(root[a]) == nil then root[a] = nil end
end

-- A setting's current value, saved or not. `first` counts before the layout, for an undo after a Save: the layout then
-- has the new value, and the old one is the current one.
local function Value(key, setting)
	local layout = Read().key
	if layout then
		local want = S.want[layout] and S.want[layout][key]
		if want and want[setting] ~= nil then return want[setting] end
		local first = S.first[layout] and S.first[layout][key]
		if first and first[setting] ~= nil then return first[setting] end
	end
	return Stored(key, setting)
end

local function Put(key, setting, value)
	local layout = Read().key
	if not layout or value == nil then return false end
	local stored = Stored(key, setting)
	if stored == nil then return false end
	local first = Deep(S.first, layout, key)
	if first[setting] == nil then first[setting] = stored end
	if Value(key, setting) == value then return false end
	if value == first[setting] then
		Clear(S.want, layout, key, setting)
	else
		Deep(S.want, layout, key)[setting] = value
	end
	return true
end

local function PieceOf(box)
	local frame = box and box.foreign
	if not (frame and box.editMode and not box.retired and frame.system) then return nil end
	local key = KeyOf(frame.system, frame.systemIndex)
	S.pieces[key] = box
	return frame.system, frame.systemIndex, key
end

---------------------------------------------------------------------------
-- The game's settings table, and RULES
---------------------------------------------------------------------------

local function Infos(system)
	local manager = EditModeSettingDisplayInfoManager
	local all = manager and manager.systemSettingDisplayInfo
	return all and all[system] or nil
end

local function InfoOf(system, setting)
	local manager = EditModeSettingDisplayInfoManager
	local map = manager and manager.displayInfoMap and manager.displayInfoMap[system]
	return map and map[setting] or nil
end

-- A frame in the game's default layout: { settings = { [setting] = value }, anchorInfo }, or nil.
local function Default(system, index)
	local presets = EditModePresetLayoutManager
	if not (presets and presets.GetPresetLayoutMapByIndex) then return nil end
	local map = presets:GetPresetLayoutMapByIndex(C_EditMode.GetEditModeDefaultLayout())
	local of = map and map[system]
	if of and index ~= nil then of = of[index] end
	return type(of) == "table" and of.settings ~= nil and of or nil
end

-- What a rule gets as `piece`: the frame it's about (Ask sets it).
--   index                its systemIndex
--   home                 true if it's at its default position
--   Raw(setting), Is(setting, value), On(setting), Has(setting)   its settings
local p = {}
local about
function p.Raw(setting) return Value(about, setting) end
function p.Has(setting) return Stored(about, setting) ~= nil end
function p.Is(setting, value) return Value(about, setting) == value end
function p.On(setting) return Value(about, setting) == 1 end

local function Ask(box, index, key)
	about, p.index, p.box = key, index, box
	local saved = box and core.db.hud[box.id]
	p.home = Value(key, S.PLACE) == "default" and not (saved and saved.x)
	return p
end

local function Words(...)
	local list = {}
	for i = 1, select("#", ...) do list[i] = rawget(_G, (select(i, ...))) end
	return list
end

-- What the game's Edit Mode decides in code instead of its table. By Enum.EditModeSystem. MAKE has a function for each,
-- by the name in that enum.
--   show(piece, setting)         false hides the setting
--   alt(piece, setting)          true: use the setting's other name (altName)
--   texts(piece, setting)        returns a choice's texts, if they differ from the table's
--   after(piece, setting, set)   changes other settings along with this one: set(setting, value)
--   moved(piece, set)            called when the frame gets another position
local RULES = {}
T.RULES = RULES
local MAKE = {}

function MAKE.ActionBar()
	local A, Way = Enum.EditModeActionBarSetting, Enum.ActionBarOrientation
	return {
		alt = function(piece, setting) return setting == A.NumRows and piece.Is(A.Orientation, Way.Vertical) end,
	}
end

function MAKE.UnitFrame()
	local U, I, G = Enum.EditModeUnitFrameSetting, Enum.EditModeUnitFrameSystemIndices, Enum.RaidGroupDisplayType
	-- The party frames only have these when they use the raid style.
	local RAID_STYLE = { [U.FrameHeight] = true, [U.FrameWidth] = true, [U.AuraOrganizationType] = true,
		[U.DebuffIconSize] = true, [U.BigDefensiveIconSize] = true, [U.BuffIconSize] = true, [U.Opacity] = true,
		[U.DisplayBorder] = true, [U.SortPlayersBy] = true }
	local function Combined(piece)
		return piece.index == I.Raid and (piece.Is(U.RaidGroupDisplayType, G.CombineGroupsVertical)
			or piece.Is(U.RaidGroupDisplayType, G.CombineGroupsHorizontal))
	end
	return {
		show = function(piece, setting)
			local raidStyle = piece.On(U.UseRaidStylePartyFrames)
			if setting == U.ShowPartyFrameBackground then return not raidStyle end
			if setting == U.UseHorizontalGroups then return raidStyle end
			if setting == U.Opacity and piece.index == I.Arena then return false end
			if piece.index == I.Party and RAID_STYLE[setting] then return raidStyle end
			if setting == U.DisplayBorder then return not Combined(piece) end
			if setting == U.SortPlayersBy or setting == U.RowSize then return Combined(piece) end
			if setting == U.BuffsOnTop and piece.index == I.Focus then return piece.On(U.UseLargerFrame) end
			if setting == U.FrameSize then return not (piece.Has(U.UseLargerFrame) and not piece.On(U.UseLargerFrame)) end
			return true
		end,
		alt = function(piece, setting)
			return setting == U.RowSize and piece.Is(U.RaidGroupDisplayType, G.CombineGroupsVertical)
		end,
	}
end

-- Moving the cast bar unlocks it from the player frame, as in the game's Edit Mode.
function MAKE.CastBar()
	local C = Enum.EditModeCastBarSetting
	return {
		moved = function(_, set) set(C.LockToPlayerFrame, 0) end,
	}
end

function MAKE.AuraFrame()
	local A, Way = Enum.EditModeAuraFrameSetting, Enum.AuraFrameOrientation
	local WRAP, DIRECTION = "HUD_EDIT_MODE_SETTING_AURA_FRAME_ICON_WRAP_", "HUD_EDIT_MODE_SETTING_AURA_FRAME_ICON_DIRECTION_"
	return {
		texts = function(piece, setting)
			local flat = piece.Is(A.Orientation, Way.Horizontal)
			if setting == A.IconWrap then
				return flat and Words(WRAP .. "DOWN", WRAP .. "UP") or Words(WRAP .. "LEFT", WRAP .. "RIGHT")
			elseif setting == A.IconDirection then
				return flat and Words(DIRECTION .. "LEFT", DIRECTION .. "RIGHT") or Words(DIRECTION .. "DOWN", DIRECTION .. "UP")
			end
		end,
		-- When the orientation changes, swap wrap and direction, so the icons stay in about the same place.
		after = function(piece, setting, set)
			if setting ~= A.Orientation then return end
			local wrap, direction = piece.Raw(A.IconWrap), piece.Raw(A.IconDirection)
			if wrap ~= nil and direction ~= nil then
				set(A.IconDirection, wrap)
				set(A.IconWrap, direction)
			end
		end,
	}
end

function MAKE.Bags()
	local B, Way, Go = Enum.EditModeBagsSetting, Enum.BagsOrientation, Enum.BagsDirection
	local D = "HUD_EDIT_MODE_SETTING_BAGS_DIRECTION_"
	return {
		texts = function(piece, setting)
			if setting ~= B.Direction then return end
			return piece.Is(B.Orientation, Way.Horizontal) and Words(D .. "LEFT", D .. "RIGHT") or Words(D .. "UP", D .. "DOWN")
		end,
		after = function(piece, setting, set)
			if setting == B.Orientation then set(B.Direction, piece.Is(B.Orientation, Way.Horizontal) and Go.Left or Go.Up) end
		end,
	}
end

function MAKE.ObjectiveTracker()
	local O = Enum.EditModeObjectiveTrackerSetting
	return {
		show = function(piece, setting) return setting ~= O.Height or not piece.home end,
	}
end

function MAKE.CooldownViewer()
	local V, I, Way = Enum.EditModeCooldownViewerSetting, Enum.EditModeCooldownViewerSystemIndices, Enum.CooldownViewerOrientation
	local D = "HUD_EDIT_MODE_SETTING_COOLDOWN_VIEWER_ICON_DIRECTION_"
	local LEFT_OUT = {
		[I.Essential] = { [V.BarContent] = true, [V.HideWhenInactive] = true },
		[I.Utility] = { [V.BarContent] = true, [V.HideWhenInactive] = true },
		[I.BuffIcon] = { [V.IconLimit] = true, [V.BarContent] = true },
		[I.BuffBar] = { [V.Orientation] = true, [V.IconLimit] = true, [V.IconDirection] = true },
	}
	return {
		show = function(piece, setting)
			local out = LEFT_OUT[piece.index]
			return not (out and out[setting])
		end,
		alt = function(piece, setting) return setting == V.IconLimit and not piece.Is(V.Orientation, Way.Vertical) end,
		texts = function(piece, setting)
			if setting ~= V.IconDirection then return end
			return piece.Is(V.Orientation, Way.Horizontal) and Words(D .. "LEFT", D .. "RIGHT") or Words(D .. "DOWN", D .. "UP")
		end,
	}
end

function MAKE.EncounterEvents()
	local E, I = Enum.EditModeEncounterEventsSetting, Enum.EditModeEncounterEventsSystemIndices
	local View, Way = Enum.EncounterEventsViewType, Enum.EncounterEventsOrientation
	local D = "HUD_EDIT_MODE_SETTING_ENCOUNTER_EVENTS_ICON_DIRECTION_"
	local VIEW = { [E.BarWidth] = View.Bars, [E.Padding] = View.Bars, [E.IconDirection] = View.Timeline,
		[E.Orientation] = View.Timeline, [E.ShowSpellName] = View.Timeline }
	return {
		show = function(piece, setting)
			if piece.index ~= I.Timeline then return true end
			local view = VIEW[setting]
			if view ~= nil and not piece.Is(E.ViewType, view) then return false end
			if setting == E.FlipHorizontally and piece.Is(E.ViewType, View.Timeline) then return piece.Is(E.Orientation, Way.Vertical) end
			if setting == E.ShowSpellName then return piece.Is(E.Orientation, Way.Vertical) end
			return true
		end,
		texts = function(piece, setting)
			if setting ~= E.IconDirection then return end
			return piece.Is(E.Orientation, Way.Vertical) and Words(D .. "TOP", D .. "BOTTOM") or Words(D .. "LEFT", D .. "RIGHT")
		end,
	}
end

-- The game hides this setting in this client.
function MAKE.PersonalResourceDisplay()
	local P = Enum.EditModePersonalResourceDisplaySetting
	return {
		show = function(_, setting) return setting ~= P.HideClassInfoOnPlayerFrame end,
	}
end

-- Returns a system's rule, made on first use, or nil.
local function Rule(system)
	local rule = RULES[system]
	if rule == nil then
		rule = false
		for name, make in pairs(MAKE) do
			if Enum.EditModeSystem[name] == system and Infos(system) then rule = make() end
		end
		RULES[system] = rule
	end
	return rule or nil
end
T.Rule = Rule

-- The names of the settings for a frame's size. They do nothing on a frame whose size an addon sets (HUD.Decides).
-- T.Sizes(system) returns { [setting] = true }.
local SIZES = { "Size", "IconSize", "BarSize", "OverallSize", "FrameSize", "Scale", "Width", "Height", "FrameWidth",
	"FrameHeight", "WidthHundreds", "HeightHundreds", "BarWidthScale" }
local sizes = {}
function T.Sizes(system)
	local set = sizes[system]
	if not set then
		set = {}
		for name, value in pairs(Enum.EditModeSystem) do
			local list = value == system and Enum["EditMode" .. name .. "Setting"]
			if list then
				for _, each in ipairs(SIZES) do
					if list[each] ~= nil then set[list[each]] = true end
				end
			end
		end
		sizes[system] = set
	end
	return set
end

---------------------------------------------------------------------------
-- The rows for a frame's settings
---------------------------------------------------------------------------

local function Told()
	Shy:Fire("SHY_HUD_THEIRS")
end

-- Adds an undo step with the setting's name, and updates the Save button.
local function Changed(name)
	local undo, editor = HUD.Undo, HUD.Editor
	if undo and undo.keepers[S.KEEPER] then
		undo.keepers[S.KEEPER].title = name or "a setting"
		undo.Note({ id = S.KEEPER }, "set")
	end
	if editor and editor.Light then editor.Light() end
	Told()
end

-- Changes a setting, and the ones the game changes with it: the same setting on another frame (GetMirroredSettings),
-- and whatever the rule's `after` does.
local function Set(box, setting, value)
	local system, index, key = PieceOf(box)
	if not system or not Put(key, setting, value) then return false end
	local manager = EditModeSettingDisplayInfoManager
	local mirrors = manager and manager.GetMirroredSettings and manager:GetMirroredSettings(system, index, setting)
	for _, mirror in ipairs(mirrors or {}) do
		Put(KeyOf(mirror.system, mirror.systemIndex), mirror.setting, value)
	end
	local rule = Rule(system)
	if rule and rule.after then
		rule.after(Ask(box, index, key), setting, function(other, to) Put(key, other, to) end)
	end
	return true
end

local function Row(box, system, index, key, info, rule)
	local setting = info.setting
	local row = { key = setting, info = info }
	row.label = (rule and rule.alt and info.altName and rule.alt(Ask(box, index, key), setting)) and info.altName or info.name or ""
	local hundreds, ones = info.compositeNumberHundredsSetting, info.compositeNumberTensAndOnesSetting
	local whole = info.isCompositeNumberSetting and hundreds ~= nil and ones ~= nil
	-- The value as the layout has it. of: Value or Stored. Some numbers, like the chat's width, are saved as two settings:
	-- the hundreds, and the rest.
	local function Raw(of)
		if whole then return math.floor((of(key, hundreds) or 0) * 100 + (of(key, ones) or 0)) end
		return of(key, setting)
	end
	local function Give(raw)
		local did
		if whole then
			did = Set(box, hundreds, math.floor(raw / 100))
			did = Set(box, ones, math.floor(raw % 100)) or did
		else
			did = Set(box, setting, raw)
		end
		if did then Changed(row.label) end
	end
	local function Base()
		local default = Default(system, index)
		local kept = default and default.settings
		if not kept then return nil end
		if whole then
			if kept[hundreds] == nil or kept[ones] == nil then return nil end
			return math.floor(kept[hundreds] * 100 + kept[ones])
		end
		return kept[setting]
	end
	function row.unsaved() return Raw(Value) ~= Raw(Stored) end
	function row.changed()
		local base = Base()
		return base ~= nil and Raw(Value) ~= base
	end
	function row.reset()
		local base = Base()
		if base ~= nil then Give(base) end
	end
	local TYPE = Enum.EditModeSettingDisplayType
	if info.type == TYPE.Checkbox then
		row.kind = "toggle"
		function row.get() return Raw(Value) == 1 end
		function row.set(on) Give(on and 1 or 0) end
	elseif info.type == TYPE.Slider then
		row.kind = "slider"
		row.min, row.max, row.step = info.minValue, info.maxValue, info.stepSize or 1
		if info.hideValue then
			row.ends = { info.minText, info.maxText }
			row.format = function() return "" end
		elseif info.formatter then
			row.format = info.formatter
		end
		function row.get()
			local raw = Raw(Value)
			if raw == nil then return row.min end
			if whole then return info:ClampValue(raw) end
			return info:ConvertValue(raw, true)
		end
		function row.set(shown)
			if whole then return Give(shown) end
			Give(info:ConvertValue(shown, false))
		end
	else
		row.kind = "choice"
		local texts = rule and rule.texts and rule.texts(Ask(box, index, key), setting)
		row.items = {}
		for i, option in ipairs(info.options or {}) do
			row.items[i] = { value = option.value, text = texts and texts[i] or option.text or "" }
		end
		function row.get() return Raw(Value) end
		function row.set(value) Give(value) end
	end
	return row
end

-- Whether the layout has this setting for the frame.
local function Keeps(key, info)
	if info.isCompositeNumberSetting then
		return Stored(key, info.compositeNumberHundredsSetting) ~= nil and Stored(key, info.compositeNumberTensAndOnesSetting) ~= nil
	end
	return Stored(key, info.setting) ~= nil
end

-- left: an optional table that gets the settings a rule hides: { [setting] = true }.
function T.Rows(box, left)
	local system, index, key = PieceOf(box)
	local rows = {}
	if not system then return rows end
	local rule = Rule(system)
	for _, info in ipairs(Infos(system) or {}) do
		if Keeps(key, info) then
			-- A number saved as two settings goes by the one with its hundreds.
			local setting = info.isCompositeNumberSetting and info.compositeNumberHundredsSetting or info.setting
			if (box.hidesRow and box.hidesRow(setting)) or (rule and rule.show and not rule.show(Ask(box, index, key), info.setting)) then
				if left then left[info.setting] = true end
			else
				rows[#rows + 1] = Row(box, system, index, key, info, rule)
			end
		end
	end
	return rows
end

function T.Unsaved(box)
	local layout = Read().key
	local touched = layout and S.first[layout]
	if not touched then return 0 end
	local only
	if box then
		local _, _, key = PieceOf(box)
		if not key then return 0 end
		only = key
	end
	local n = 0
	for key, settings in pairs(touched) do
		if not only or key == only then
			for setting in pairs(settings) do
				if Value(key, setting) ~= Stored(key, setting) then n = n + 1 end
			end
		end
	end
	return n
end

function T.Revert(box)
	local _, _, key = PieceOf(box)
	if not key then return end
	local layout = Read().key
	local any = false
	for setting in pairs(layout and S.first[layout] and S.first[layout][key] or {}) do
		any = Put(key, setting, Stored(key, setting)) or any
	end
	local saved = core.db.hud[box.id]
	if saved and saved.x then HUD.Act.ResetPosition(box) end
	if any then Changed(box.title) end
end

function T.DropHidden(box)
	local system, _, key = PieceOf(box)
	local layout = system and Read().key
	local first = layout and S.first[layout] and S.first[layout][key]
	if not (first and box.hidesRow) then return end
	local any = false
	for _, info in ipairs(Infos(system) or {}) do
		local hundreds, ones = info.compositeNumberHundredsSetting, info.compositeNumberTensAndOnesSetting
		local whole = info.isCompositeNumberSetting and hundreds ~= nil and ones ~= nil
		if box.hidesRow(whole and hundreds or info.setting) then
			if whole then
				if first[hundreds] ~= nil then any = Put(key, hundreds, Stored(key, hundreds)) or any end
				if first[ones] ~= nil then any = Put(key, ones, Stored(key, ones)) or any end
			elseif first[info.setting] ~= nil then
				any = Put(key, info.setting, Stored(key, info.setting)) or any
			end
		end
	end
	if any then Changed(box.title) end
end

function T.PlaceWaits(box)
	local _, _, key = PieceOf(box)
	return key ~= nil and Value(key, S.PLACE) == "default" and Stored(key, S.PLACE) ~= "default"
end

function T.AtHome(box)
	local _, _, key = PieceOf(box)
	local saved = box and core.db.hud[box.id]
	return key ~= nil and Value(key, S.PLACE) == "default" and not (saved and saved.x)
end

-- Like "Reset To Default Position" in the game's Edit Mode. Our position is removed now, but the game only moves the
-- frame on Save.
function T.ResetPlace(box)
	local system, index, key = PieceOf(box)
	if not system or T.Fixed() then return false end
	S.placing = true
	local saved = core.db.hud[box.id]
	if saved and saved.x then HUD.Act.ResetPosition(box) end
	S.placing = false
	local did = Put(key, S.PLACE, "default")
	local rule = Rule(system)
	if rule and rule.moved then
		rule.moved(Ask(box, index, key), function(setting, value) did = Set(box, setting, value) or did end)
	end
	if did then Changed(box.title) end
	return true
end

-- A frame got a new position: cancel a waiting ResetPlace.
Shy:On("SHY_HUD_MOVED", function(box)
	if S.placing or type(box) ~= "table" or not box.foreign then return end
	local saved = core.db.hud[box.id]
	if not (saved and saved.x) then return end
	local system, index, key = PieceOf(box)
	if not system or not Read().key then return end
	local did = false
	if Value(key, S.PLACE) == "default" and Stored(key, S.PLACE) ~= "default" then did = Put(key, S.PLACE, "own") end
	local rule = Rule(system)
	if rule and rule.moved then
		rule.moved(Ask(box, index, key), function(setting, value) did = Set(box, setting, value) or did end)
	end
	if did then
		local editor = HUD.Editor
		if editor and editor.Light then editor.Light() end
		Told()
	end
end)

-- Lets Undo and Revert save and restore all unsaved settings at once.
if HUD.Undo then
	HUD.Undo.Keeper({ id = S.KEEPER, title = "a setting",
		take = function() return S.want end,
		put = function(kept)
			S.want = type(kept) == "table" and kept or {}
			-- An undo step can have settings that weren't changed since Edit Mode opened. Fill in `first` for them.
			local layout = Read().key
			for key, settings in pairs(layout and S.want[layout] or {}) do
				local first = Deep(S.first, layout, key)
				for setting in pairs(settings) do
					if first[setting] == nil then first[setting] = Stored(key, setting) end
				end
			end
			Told()
		end })
end

-- Keeps unsaved settings when Edit Mode closes, and brings them back the next time it opens.
Shy:On("SHY_HUD_LAYOUT", function(on)
	Stale()
	if on then
		if not HUD.Ours() or HUD.IsAlongside() or not S.left then return end
		local left, layout = S.left, Read().key
		if not (layout and left[layout]) then return end
		for key, settings in pairs(left[layout]) do
			for setting, value in pairs(settings) do Put(key, setting, value) end
		end
		left[layout] = nil
		if next(left) == nil then S.left = nil end
		if HUD.Undo then HUD.Undo.Restart() end
		if HUD.Editor and HUD.Editor.Light then HUD.Editor.Light() end
		return
	end
	if next(S.first) == nil then return end
	local layout = Read().key
	local left = S.left or {}
	for key, settings in pairs(layout and S.first[layout] or {}) do
		for setting in pairs(settings) do
			local value = Value(key, setting)
			if value ~= Stored(key, setting) then Deep(left, layout, key)[setting] = value end
		end
	end
	S.left = next(left) ~= nil and left or nil
	S.want, S.first = {}, {}
end)

-- The layouts changed. Ignore it during Refresh, which only passes through another layout.
local heard = CreateFrame("Frame")
heard:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
heard:SetScript("OnEvent", function()
	local editor = HUD.Editor
	if editor and editor.Passing and editor.Passing() then return end
	Stale()
	Told()
end)
EventRegistry:RegisterCallback("EditMode.SavedLayouts", Stale, T)
EventRegistry:RegisterCallback("EditMode.Exit", Stale, T)

-- Writes the unsaved settings into `layout`, the copy to save. moved: the frames whose position is being saved, so they
-- don't go to the default one. Returns what was written: { { key, system, setting, value }, ... }.
local function WriteSettings(layout, moved)
	local list = {}
	for piece, settings in pairs(now.key and S.first[now.key] or {}) do
		local entry = now.byKey[piece]
		local written = entry and System(layout, entry.system, entry.systemIndex)
		for setting in pairs(written and settings or {}) do
			local value = Value(piece, setting)
			if value ~= Stored(piece, setting) then
				local did = false
				if setting == S.PLACE then
					local default = value == "default" and not moved[piece] and Default(entry.system, entry.systemIndex)
					if default and default.anchorInfo then
						written.anchorInfo, written.anchorInfo2, written.isInDefaultPosition = Shy.CopyTable(default.anchorInfo), nil, true
						did = true
					end
				else
					for _, kept in ipairs(written.settings or {}) do
						if kept.setting == setting then
							kept.value = value
							did = true
						end
					end
				end
				if did then list[#list + 1] = { key = piece, system = entry.system, setting = setting, value = value } end
			end
		end
	end
	return list
end

local function NameOf(system, setting)
	if setting == S.PLACE then return "its default place" end
	local info = InfoOf(system, setting)
	return info and info.name or ("setting " .. tostring(setting))
end

-- Checks the settings that were written: whether the layout has them, and whether the frame uses them (settingMap).
-- Adds a sentence to `wrong` for each that doesn't match.
local function Held(sets, wrong)
	Stale()
	for _, one in ipairs(sets) do
		local box = S.pieces[one.key]
		local title = box and (box.title or box.id) or one.key
		local name = NameOf(one.system, one.setting)
		local holds = Stored(one.key, one.setting)
		if holds ~= one.value then
			wrong[#wrong + 1] = ("%s: %s was saved as %s and the layout holds %s"):format(title, name, tostring(one.value), tostring(holds))
		elseif one.setting ~= S.PLACE then
			local map = box and box.foreign and box.foreign.settingMap
			local took = type(map) == "table" and map[one.setting] or nil
			took = type(took) == "table" and took.value or nil
			if took ~= nil and not issecretvalue(took) and took ~= one.value then
				wrong[#wrong + 1] = ("%s: the layout holds %s as %s and the game's piece still has %s"):format(title, name, tostring(one.value), tostring(took))
			end
		end
	end
	return wrong
end

-- Makes the game load its layouts again, by switching to another layout and back. Editor.Hold makes our code ignore the
-- other one. The game moves all its frames, so HUD.Relaid puts back the ones we place.
local function Refresh(index, info)
	local editor = HUD.Editor
	if editor and editor.Hold then editor.Hold(true, info) end
	Shy.HUD.SetActiveLayout(HUD.Through(index))
	if editor and editor.Hold then editor.Hold(false) end
	Shy.HUD.SetActiveLayout(index)
	if Shy.Layouts then Shy.Layouts.Stale() end
	HUD.Relaid()
end

-- after: seconds from a Save to the check. off: how far a frame may be from its saved position, in UIParent units.
local CHECK = { after = 0.5, off = 1.5 }
-- stood: [box] = { x, y, point }, the saved positions to check. asked: the last Save, so only that one runs Check.
local stood, asked = {}, nil

-- Returns the position of a frame's anchored corner. The checks compare only that one, because frames like the raid
-- frames change size with their content.
local function Corner(point, left, bottom, width, height)
	if not left then return nil end
	local x = point:find("RIGHT", 1, true) and left + width or left
	local y = point:find("TOP", 1, true) and bottom + height or bottom
	return x, y
end
local sets = {}   -- the settings written since the last check
local function Check(index)
	if InCombatLockdown() then
		wipe(stood)
		wipe(sets)
		return
	end
	local wrong = {}
	local info = C_EditMode.GetLayouts()
	if not info or info.activeLayout ~= index then wrong[#wrong + 1] = "the game is on another layout than yours" end
	for box, at in pairs(stood) do
		local x, y = Corner(at.point, HUD.Act.Rect(box))
		local saved = core.db.hud[box.id]
		-- Skip a frame that was moved again since.
		if x and not (saved and saved.x) and (math.abs(x - at[1]) > CHECK.off or math.abs(y - at[2]) > CHECK.off) then
			wrong[#wrong + 1] = ("%s was saved at %.0f, %.0f and stands at %.0f, %.0f a moment later"):format(box.title or box.id, at[1], at[2], x, y)
		end
	end
	wipe(stood)
	Held(sets, wrong)
	wipe(sets)
	if #wrong > 0 then geterrorhandler()("Edit Mode, after Save: " .. table.concat(wrong, "; ")) end
end

function T.Write()
	local waiting = T.Waiting()
	Stale()
	if #waiting == 0 and T.Unsaved() == 0 then return 0, HUD.PadHolds() and "gamepad" or nil end
	if InCombatLockdown() then return 0, "fight" end
	local info, layout, index = Active(true)
	if not info then return 0 end
	if not layout then return 0, "preset" end
	local wrote, was, moved = {}, {}, {}
	for _, box in ipairs(waiting) do
		local frame = box.foreign
		local anchor = T.Anchor(frame)
		local entry = anchor and System(layout, frame.system, frame.systemIndex)
		if entry then
			entry.anchorInfo, entry.isInDefaultPosition = anchor, false
			wrote[#wrote + 1] = box
			moved[KeyOf(frame.system, frame.systemIndex)] = true
			local x, y = Corner(anchor.point, HUD.Act.Rect(box))
			was[box] = { x = x, y = y, point = anchor.point, laid = HUD.Laid(box), entry = Shy.CopyTable(core.db.hud[box.id]) }
		end
	end
	local set = WriteSettings(layout, moved)
	if #wrote == 0 and #set == 0 then return 0 end
	-- Count what was saved, for the message (S.wrote). A number saved as two settings counts once.
	local said = { places = #wrote, settings = 0 }
	for _, one in ipairs(set) do
		sets[#sets + 1] = one
		local info = one.setting ~= S.PLACE and InfoOf(one.system, one.setting)
		local name = one.key .. "/" .. (info and info.name or "")
		if one.setting == S.PLACE then
			said.places = said.places + 1
		elseif not said[name] then
			said[name] = true
			said.settings = said.settings + 1
		end
	end
	S.wrote = said
	Shy.HUD.SaveLayouts(info)
	if Shy.Layouts then Shy.Layouts.Stale() end
	Stale()
	for _, box in ipairs(wrote) do
		local saved = core.db.hud[box.id]
		if saved then saved.top = nil end
		HUD.Forget(box)
		-- Without this, a layout's docking could move it away again.
		saved = core.db.hud[box.id]
		if saved then
			saved.dock = false
			HUD.Apply(box)
		end
	end
	Refresh(index, info)
	Stale()
	if #set > 0 then Told() end
	-- Keep our position for the frames the game didn't move, or moved somewhere else.
	local wrong = {}
	for _, box in ipairs(wrote) do
		local w = was[box]
		local x, y = Corner(w.point, HUD.Act.Rect(box))
		local still = HUD.Laid(box) == w.laid
		local off = w.x and x and (math.abs(x - w.x) > CHECK.off or math.abs(y - w.y) > CHECK.off)
		if still or off then
			core.db.hud[box.id] = w.entry
			ours[box] = { w.entry.x, w.entry.y }
			HUD.Apply(box)
			if still then
				wrong[#wrong + 1] = ("the game left %s where it was"):format(box.title or box.id)
			else
				wrong[#wrong + 1] = ("%s was saved at %d, %d and the game laid it at %d, %d"):format(box.title or box.id, w.x, w.y, x, y)
			end
		elseif w.x then
			ours[box] = nil
			stood[box] = { w.x, w.y, point = w.point }
		end
	end
	if #wrong > 0 then
		geterrorhandler()("Edit Mode, after Save: " .. table.concat(wrong, "; ") .. ". Each keeps its place with yours instead.")
	end
	local mine = {}
	asked = mine
	C_Timer.After(CHECK.after, function()
		if asked == mine then Check(index) end
	end)
	return #wrote, nil, #set
end
