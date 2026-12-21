-- The game's own pieces in our Edit Mode: where they are kept.
--
-- Every frame Edit Mode places is a piece here too (Frames.lua adopts them), moved like ours. While you arrange,
-- a place you give one is kept with ours. On Save it goes into the game's active layout, the store the game reads
-- as it logs in, and ours lets go of it: the game's Edit Mode and ours then agree, and the place stays with the
-- family switched off.
--
-- The game takes a layout written from here but lays nothing out by it, and its own Edit Mode keeps the copy it
-- had. Going to another layout and straight back makes it read the layouts again and lay its frames out itself.
-- Never in a fight: a place given then stays kept with ours until the next Save.
--
-- A preset can't be written, by the game's rule. On one, the places stay kept with ours.
--
-- In gamepad mode the places stay kept with ours too, on any layout. A layout written from here there costs a
-- reload (HUD.lua's Shy.HUD.SaveLayouts), and a place needs none: ours holds the piece where you put it, kept by
-- layout like our own. A setting of theirs you change is still written, since only the game can lay that out.
--
-- Not every piece follows a written place: the game leaves some where they were. So a write is checked as it
-- is made: a piece the game left where it was, or laid somewhere else, keeps its place with ours after all, and
-- stays where you put it. A piece an addon of ours seats is never written: its place is that addon's.
--
-- Their settings are the game's own too: the list its Edit Mode shows for a piece, read from the table that list
-- is drawn from, so a piece the game adds has its settings here with nothing written for it. What the game decides
-- in a piece's own code and not in that table is said again in RULES, a system at a time. A setting you change
-- waits like a place: it is kept here, by layout, and goes into the layout with the places in the one write.
-- Nothing of the game's is laid out before that, so the piece shows it once you save (measured: a size written
-- this way holds, and the game's piece takes it as it reads the layout again). Revert and Undo take it back like
-- a move. Closed before a Save, what waits is there the next time, still unsaved.
--
-- A moment later it is checked once more: the game is on your layout again, each piece written stands where you
-- put it, the layout holds each setting written and the game's piece took it. Those are two things: a piece of ours
-- drawn or sized over the game's says nothing of either. What doesn't hold goes to the error bag, said plainly,
-- and nothing is shown.
--
--   Shy.HUD.Theirs.Waiting() -> { box, ... }   the game's pieces with a place of ours still to write (none in
--                                              gamepad mode: there a place is kept with ours)
--   Shy.HUD.Theirs.Write() -> n, why, sets     writes them; n places written. why none: "preset", "fight",
--                                              "gamepad", or nil. sets: how many settings went with them
--   Shy.HUD.Theirs.Preset() -> bool            the active layout is one of the game's presets
--   Shy.HUD.Theirs.Anchor(frame) -> anchor     where a frame stands now, as the game's layouts say it
--   Shy.HUD.Theirs.Rows(box) -> { row, ... }   a game piece's settings, as its Edit Mode lists them now. A row:
--       key, label, kind ("toggle", "slider", "choice"), get(), set(value), changed() (not the game's default),
--       reset() (the default again), unsaved(); a slider's min, max, step, format(value) and ends = { low, high }
--       (words for its ends where the game shows no number); a choice's items = { { value, text }, ... }
--   Shy.HUD.Theirs.Fixed() -> why              "preset" while nothing of theirs can be changed, else nil
--   Shy.HUD.Theirs.Layout() -> name, preset    the layout a Save writes to
--   Shy.HUD.Theirs.Unsaved(box) -> n           how many of its settings wait (nil: of every piece's)
--   Shy.HUD.Theirs.Revert(box)                 its settings and its place as the layout has them
--   Shy.HUD.Theirs.ResetPlace(box)             back to the game's default place, on Save
--   Shy.HUD.Theirs.PlaceWaits(box) -> bool     that waits.   AtHome(box): it is, or will be, at its default place
-- Bus: "SHY_HUD_THEIRS" as a setting of theirs changes, here or in the layout.

local HUD = Shy.HUD
local core = Shy.core

local T = {}
HUD.Theirs = T

local function Known(v) return type(v) == "number" and not issecretvalue(v) end
local function Round(v) return math.floor(v * 100 + 0.5) / 100 end

-- From the corner of the screen the frame is nearest, in the frame's own units (as the game sets a point). A frame
-- by the right edge keeps its distance from that edge on any screen. A frame lifted from its foot for a moment
-- (the chat while you type) is read where it stands unlifted: its place hasn't changed.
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

-- The layouts as the game keeps them, the active one of yours (nil on a preset), and its place in the game's list.
-- (The game hands out a whole copy at every asking: a reader takes the one Shy.Layouts keeps, a write its own.)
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

-- A piece stuck to another keeps to it: that is ours to hold, not a place the game's layout can say. So is one an
-- addon of ours seats, and one the game would not move the last time (until you move it again).
local ours = {}   -- [box] = { x, y }: its place as the game last refused it
function T.Waiting()
	local list = {}
	-- (Gamepad mode: every place is kept with ours, so none waits to be written.)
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
-- Their settings: what the layout holds, and what waits
---------------------------------------------------------------------------

-- want: what you set and the layout didn't hold when you first touched it, by layout, piece and setting.
-- first: what the layout held then. left: what waited as Edit Mode closed, for the next time.
-- PLACE: a piece's place among its settings, "default" or "own".
local S = { want = {}, first = {}, left = nil, pieces = {}, PLACE = "place", KEEPER = "game.settings" }
T.S = S

-- The layout read once and kept until it may have changed. now.systems: the active layout's pieces, a preset's too.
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

-- What the layout holds for a piece's setting; nil for one it doesn't keep.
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

-- (A table left with nothing in it would read as a change: it goes.)
local function Clear(root, a, b, key)
	local inner = root[a] and root[a][b]
	if not inner then return end
	inner[key] = nil
	if next(inner) == nil then root[a][b] = nil end
	if next(root[a]) == nil then root[a] = nil end
end

-- What the setting is as you have it now: what you set, else what the layout held when you first touched it (a
-- step taken back after a Save), else what the layout holds.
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
-- The game's table, and what its own code decides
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

-- The game's default layout, as its own Edit Mode asks for it: { settings = { [setting] = value }, anchorInfo }.
local function Default(system, index)
	local presets = EditModePresetLayoutManager
	if not (presets and presets.GetPresetLayoutMapByIndex) then return nil end
	local map = presets:GetPresetLayoutMapByIndex(C_EditMode.GetEditModeDefaultLayout())
	local of = map and map[system]
	if of and index ~= nil then of = of[index] end
	return type(of) == "table" and of.settings ~= nil and of or nil
end

-- The piece asked about, for a rule: p.index, p.Raw(setting), p.Is(setting, value), p.On(setting), p.Has(setting),
-- p.home (it stands at its default place).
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

-- By system, what the game's Edit Mode decides in each piece's own code and its table doesn't say:
--   show(p, setting)    false: the setting is left out now
--   alt(p, setting)     true: it goes by its other name
--   texts(p, setting)   a choice's words now, in the order of its values
--   after(p, setting, set)   a change that carries others with it: set(setting, value)
--   moved(p, set)       the piece given a place, or sent back to its default one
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
	-- A party in the game's own style has none of these: they are the raid style's.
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

-- (A cast bar locked under your frame takes no place: the game lets go of the lock as you move it.)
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
		-- (Turned, the icons keep about where they were: which way they wrap and which way they run change places.)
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

-- (This client leaves the one about your own frame out.)
function MAKE.PersonalResourceDisplay()
	local P = Enum.EditModePersonalResourceDisplaySetting
	return {
		show = function(_, setting) return setting ~= P.HideClassInfoOnPlayerFrame end,
	}
end

-- A system's rule, made the first time one of its pieces is asked about. (One with no settings on this client
-- has none.)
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

-- The settings that size a whole piece, by their names in the game's lists. On a piece ours gives its size they
-- change nothing you'd see (HUD.Decides).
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
-- A piece's settings, as rows
---------------------------------------------------------------------------

local function Told()
	Shy:Fire("SHY_HUD_THEIRS")
end

-- A change is a step you can take back, and something to save. The step is told by the setting's name.
local function Changed(name)
	local undo, editor = HUD.Undo, HUD.Editor
	if undo and undo.keepers[S.KEEPER] then
		undo.keepers[S.KEEPER].title = name or "a setting"
		undo.Note({ id = S.KEEPER }, "set")
	end
	if editor and editor.Light then editor.Light() end
	Told()
end

-- One of the game's settings set, with what the game sets along with it: a setting it keeps the same on another
-- piece, and what the piece's own rule carries.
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
	-- As the layout keeps it. A number in two halves (a chat window's width) is kept as its hundreds and the rest.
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

-- Whether a piece keeps a setting: a number in two halves needs both.
local function Keeps(key, info)
	if info.isCompositeNumberSetting then
		return Stored(key, info.compositeNumberHundredsSetting) ~= nil and Stored(key, info.compositeNumberTensAndOnesSetting) ~= nil
	end
	return Stored(key, info.setting) ~= nil
end

-- left: filled with the settings a rule leaves out now (for whoever checks the list against the game's).
function T.Rows(box, left)
	local system, index, key = PieceOf(box)
	local rows = {}
	if not system then return rows end
	local rule = Rule(system)
	for _, info in ipairs(Infos(system) or {}) do
		if Keeps(key, info) then
			if rule and rule.show and not rule.show(Ask(box, index, key), info.setting) then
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

-- The piece as the layout has it: what waits of its settings is let go, and so is a place of ours.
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

function T.PlaceWaits(box)
	local _, _, key = PieceOf(box)
	return key ~= nil and Value(key, S.PLACE) == "default" and Stored(key, S.PLACE) ~= "default"
end

function T.AtHome(box)
	local _, _, key = PieceOf(box)
	local saved = box and core.db.hud[box.id]
	return key ~= nil and Value(key, S.PLACE) == "default" and not (saved and saved.x)
end

-- The game's "Reset To Default Position". A place of ours is let go now; the default one is the game's to lay
-- out, so the piece goes there as you save.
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

-- A piece of theirs given a place: a default one that waited is no longer asked for.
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

-- Undo and Revert hold what waits as one thing: every setting you set, by layout.
if HUD.Undo then
	HUD.Undo.Keeper({ id = S.KEEPER, title = "a setting",
		take = function() return S.want end,
		put = function(kept)
			S.want = type(kept) == "table" and kept or {}
			-- (A step put back may name a setting not touched since Edit Mode opened: what the layout holds is what it was.)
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

-- What waits as Edit Mode closes is kept for the next time: it comes back unsaved, with Save lit.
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

-- The layouts changed. (A layout only passed through on the way back to yours is not one to read: Editor.Hold.)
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

-- The settings that wait for the active layout, written into `layout` (the copy to save): each
-- { key, system, setting, value }. moved: the pieces whose place is written now, which no default place undoes.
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

-- Each setting written, read again from the game: the layout holds it, and the game's frame, which keeps what it
-- was last laid out by, took it. Returns what doesn't hold, in words.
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

-- The game reads its layouts again and lays its frames out by them. The layout passed through is not one you went
-- to: nothing of ours follows the way out (Editor.Hold), and the way back is heard as ever. Then every frame of the
-- game's that ours places or seats goes back, in the same frame.
local function Refresh(index, info)
	local editor = HUD.Editor
	if editor and editor.Hold then editor.Hold(true, info) end
	Shy.HUD.SetActiveLayout(HUD.Through(index))
	if editor and editor.Hold then editor.Hold(false) end
	Shy.HUD.SetActiveLayout(index)
	if Shy.Layouts then Shy.Layouts.Stale() end
	HUD.Relaid()
end

-- Each piece written, where it stood as it was last written (UIParent units), against where the game laid it.
-- One check, a moment after the last write.
local CHECK = { after = 0.5, off = 1.5 }
local stood, asked = {}, nil

-- The corner named by an anchor point, from a rect (left, bottom, width, height). Frames that resize with content
-- (raid frames) only keep their anchored corner, so placement checks compare that corner.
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
		-- (Moved again since: it is ours to hold, and says nothing of the game.)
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
	-- (The settings that wait go in the same write: the game reads the layout again once for both.)
	local set = WriteSettings(layout, moved)
	if #wrote == 0 and #set == 0 then return 0 end
	-- What this Save wrote, for whoever says it: places, and settings by name (a number kept in two halves is one).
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
		-- (It stands free where you put it: no dock plan takes it back from the place the game holds now.)
		saved = core.db.hud[box.id]
		if saved then
			saved.dock = false
			HUD.Apply(box)
		end
	end
	Refresh(index, info)
	Stale()
	if #set > 0 then Told() end
	-- What the game left where it was, or laid somewhere else, is ours to hold after all: where you put it.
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
