-- Shy.Layouts: lists, switches, adds, renames, deletes, imports and exports the game's Edit Mode layouts.
--
-- A layout holds the positions of the game's frames, for one character or the account. Presets are the layouts that
-- come with the game and can't be changed. Editor.lua keeps the positions of our pieces for each layout. Everything here
-- goes through C_EditMode, never through the game's Edit Mode frames.
--
-- Saving layouts doesn't move any frame: the game only applies them when a layout is set active. So every write ends by
-- setting the wanted layout active, even if it already is. It never goes through another one, which would be visible.
--
-- Nothing is written in combat, while the game's Edit Mode is open, or while there are unsaved changes. The game allows
-- five layouts of each kind, and each name only once.
--
-- The functions return ok, or nil/false and why, a text for the player.
--   Shy.Layouts.List() -> { row, ... }     this character's layouts, the account's, then the presets
--        row = { index, name, kind = "character" | "account" | "preset", key, active, usable }
--        key: see Editor.lua. usable: false for a layout made for the other input, gamepad or mouse and keyboard
--   Shy.Layouts.Active() -> row            Shy.Layouts.Find(key) -> row
--   Shy.Layouts.Switch(index [, who]) -> ok, why       who: passed on with "active" below. "hand" if left out
--   Shy.Layouts.Wear(index) -> ok, why                 Switch, but in our Edit Mode it's pending until Save
--   Shy.Layouts.New(name, kind [, from]) -> ok, why, key       copies a layout and switches to the copy
--        from: the index of the layout to copy, the active one if left out
--   Shy.Layouts.Rename(index, name) -> ok, why
--   Shy.Layouts.Delete(index [, land]) -> ok, why      land: the key of the layout to switch to
--   Shy.Layouts.Export(index) -> text, why             the game's code for sharing a layout
--   Shy.Layouts.Read(text) -> layout, why              reads and checks such a code
--   Shy.Layouts.Import(text, name, kind [, who]) -> ok, why, key     text: a code, or a layout from Read
--   Shy.Layouts.Check(layout) -> layout                a cleaned copy, or nil if the layout isn't valid
--   Shy.Layouts.NameOk(name) -> ok, why    Shy.Layouts.Room(kind) -> ok, why
--   Shy.Layouts.NameFree(base) -> name     base, with a number added if the name is taken
--   Shy.Layouts.Able() -> ok, why          whether layouts can be changed now
--   Shy.Layouts.Theirs() -> bool           whether the game's Edit Mode is open
--   Shy.Layouts.Store() -> info            C_EditMode.GetLayouts, cached: don't change it. nil until it's loaded
--   Shy.Layouts.Stale()                    drops that cache
--
-- Bus: "SHY_LAYOUTS" (what, a, b), after a change. what: "renamed" (old key, new key), "deleted" (key), "active"
-- (key, who) for another active layout, or "list" for anything else.
-- "SHY_LAYOUT_PICK" (key, before) twice when Wear switches in our Edit Mode: true before it, false after it.

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core

local L = {}
Shy.Layouts = L

-- text and name are how many letters the game's text boxes take. The rest is well above what a real layout has.
local LIMIT = { text = 3000, name = 30, systems = 200, settings = 80, offset = 20000, value = 1000000, frame = 64 }
L.LIMIT = LIMIT
local POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
	BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local SAY = {
	fight = "Not in a fight.",
	open = "Close the game's Edit Mode first.",
	early = "Layouts aren't loaded yet.",
	gone = "That layout is gone.",
	preset = "That one is the game's. Make a new layout from it.",
	style = "That layout is for another way to play.",
	bad = "That isn't a layout code.",
	long = "That name is too long.",
	cant = "The game couldn't make a code for it.",
}
L.SAY = SAY

---------------------------------------------------------------------------
-- Reading layouts
---------------------------------------------------------------------------

-- C_EditMode.GetLayouts copies everything on each call, so its result is cached until the layouts change. The cache is
-- never written to: use Store(true) for a copy you can change.
-- info: the cached layouts. row: the active layout's row, made from info for layout index `at` and input `style`.
local kept = { info = nil, row = nil, at = nil, style = nil }
local function Stale()
	kept.info, kept.row = nil, nil
end
L.Stale = Stale

-- -> the layouts, the number of presets. info.layouts has no presets, but layout indexes count them first.
local function Store(fresh)
	local info = not fresh and kept.info or nil
	if not info then
		info = C_EditMode.GetLayouts()
		if not (info and info.layouts and info.activeLayout) then return nil end
		if fresh then Stale() else kept.info = info end
	end
	return info, Enum.EditModePresetLayoutsMeta.NumValues
end
function L.Store() return (Store()) end

-- The game doesn't always fire EDIT_MODE_LAYOUTS_UPDATED for a write, so these clear the cache themselves.
local function Go(index)
	Shy.HUD.SetActiveLayout(index)
	Stale()
end
local function Save(info)
	Shy.HUD.SaveLayouts(info)
	Stale()
end

local function TypeOf(kind)
	return kind == "character" and Enum.EditModeLayoutType.Character or Enum.EditModeLayoutType.Account
end
local function KindOf(layoutType)
	if layoutType == Enum.EditModeLayoutType.Character then return "character" end
	if layoutType == Enum.EditModeLayoutType.Account then return "account" end
	return nil
end

local KeyOf = HUD.Editor.KeyOf

local presetLayouts
local function PresetLayouts()
	if not presetLayouts then presetLayouts = EditModePresetLayoutManager:GetCopyOfPresetLayouts() end
	return presetLayouts
end

local presets
local function Presets()
	if presets then return presets end
	presets = {}
	for _, preset in ipairs(PresetLayouts()) do
		presets[#presets + 1] = { index = preset.layoutIndex + 1, name = preset.layoutName, style = preset.interfaceStyle }
	end
	return presets
end

-- Whether a layout is for the input you use now. No style means mouse and keyboard.
local function Fits(style)
	local now = InputUtil.GetCurrentInterfaceStyle()
	if style == nil then return now == Enum.InputDeviceInterfaceType.Mkb end
	return style == now
end

local function PresetRow(preset, active)
	return { index = preset.index, name = preset.name, kind = "preset", key = "preset:" .. preset.index,
		active = preset.index == active, usable = Fits(preset.style) }
end
local function OwnRow(layout, index, active)
	local kind = KindOf(layout.layoutType)
	if not kind then return nil end
	return { index = index, name = layout.layoutName, kind = kind, key = KeyOf(layout), active = index == active,
		usable = Fits(layout.interfaceStyle) }
end

local function RowAt(info, count, index)
	if type(index) ~= "number" then return nil end
	if index <= count then
		for _, preset in ipairs(Presets()) do
			if preset.index == index then return PresetRow(preset, info.activeLayout) end
		end
		return nil
	end
	local layout = info.layouts[index - count]
	return layout and OwnRow(layout, index, info.activeLayout) or nil
end

function L.List()
	local info, count = Store()
	local rows = {}
	if not info then return rows end
	for _, layoutType in ipairs({ Enum.EditModeLayoutType.Character, Enum.EditModeLayoutType.Account }) do
		for i, layout in ipairs(info.layouts) do
			if layout.layoutType == layoutType then rows[#rows + 1] = OwnRow(layout, i + count, info.activeLayout) end
		end
	end
	for _, preset in ipairs(Presets()) do
		local row = PresetRow(preset, info.activeLayout)
		if row.usable or row.active then rows[#rows + 1] = row end
	end
	return rows
end

-- A change makes a new row, so callers can keep the one they got.
function L.Active()
	local info, count = Store()
	if not info then return nil end
	local style = InputUtil.GetCurrentInterfaceStyle()
	if not (kept.row and kept.info == info and kept.at == info.activeLayout and kept.style == style) then
		kept.row, kept.at, kept.style = RowAt(info, count, info.activeLayout), info.activeLayout, style
	end
	return kept.row
end

function L.Find(key)
	if not key then return nil end
	for _, row in ipairs(L.List()) do
		if row.key == key then return row end
	end
	return nil
end

-- The layout's table as the game has it, from a cache: copy it before changing it.
local function LayoutAt(info, count, index)
	if index > count then return info.layouts[index - count] end
	for _, preset in ipairs(PresetLayouts()) do
		if preset.layoutIndex + 1 == index then return preset end
	end
	return nil
end

---------------------------------------------------------------------------
-- Finding out what changed
---------------------------------------------------------------------------

local known      -- the keys of your layouts when Seen last ran, in the game's order
local on         -- the key of the active layout then
local by         -- `who` of the switch we're making
local heard = 0  -- how many times EDIT_MODE_LAYOUTS_UPDATED fired
local theirs = false
-- The layouts you picked with L.Wear since our Edit Mode opened. Each has a number, which Undo.Keeper saves and reverts.
-- n: the current number. kept: the one last saved. top: the highest so far. stood: [number] = layout key.
-- asked: set while Unsaved runs, so that a pick doesn't count as unsaved.
local worn = { n = 0, kept = 0, top = 0, stood = {} }

-- Editor.lua changes a key when the realm's name becomes known. That isn't a layout the player renamed or switched to,
-- so Seen mustn't find a difference.
Shy:On("SHY_LAYOUTS", function(what, old, new)
	if what ~= "renamed" then return end
	kept.row = nil
	for i, key in ipairs(known or {}) do
		if key == old then known[i] = new end
	end
	if on == old then on = new end
	for count, key in pairs(worn.stood) do
		if key == old then worn.stood[count] = new end
	end
end)

-- Compares the layouts with the last time and fires SHY_LAYOUTS.
local function Seen()
	local info, count = Store()
	if not info then return end
	local now, has = {}, {}
	for i, layout in ipairs(info.layouts) do
		local key = KeyOf(layout)
		if not key then return end   -- the realm's name isn't known yet
		now[i], has[key] = key, true
	end
	local row = RowAt(info, count, info.activeLayout)
	local active = row and row.key or nil
	local was, wasOn = known, on
	known, on = now, active
	if active then worn.stood[worn.n] = active end
	if not was then return end
	local said = false
	if #now == #was then
		-- If exactly one name is different, that layout was renamed.
		local at, many
		for i = 1, #now do
			if now[i] ~= was[i] then
				many = at ~= nil
				at = i
			end
		end
		if at and not many and not has[was[at]] then
			if wasOn == was[at] then wasOn = now[at] end
			for count, key in pairs(worn.stood) do
				if key == was[at] then worn.stood[count] = now[at] end
			end
			said = true
			Shy:Fire("SHY_LAYOUTS", "renamed", was[at], now[at])
		end
	elseif #now < #was then
		for _, key in ipairs(was) do
			if not has[key] then
				said = true
				Shy:Fire("SHY_LAYOUTS", "deleted", key)
			end
		end
	end
	if active ~= wasOn then
		Shy:Fire("SHY_LAYOUTS", "active", active, by)
	elseif not said and table.concat(now, "\n") ~= table.concat(was, "\n") then
		Shy:Fire("SHY_LAYOUTS", "list")
	end
end

-- EDIT_MODE_LAYOUTS_UPDATED fires in the middle of a write, maybe for a layout that is only active for a moment. So Seen
-- runs a frame later.
local due = false
local Later = Shy.Clocked("Layouts", function()
	due = false
	Seen()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- the realm's name may not be known before
events:SetScript("OnEvent", function(_, event)
	Stale()
	if event == "EDIT_MODE_LAYOUTS_UPDATED" then heard = heard + 1 end
	if Shy.Bare() or due then return end
	due = true
	C_Timer.After(0, Later)
end)

-- A specialization has a separate active layout. The game puts it on at PLAYER_SPECIALIZATION_CHANGED, maybe without
-- EDIT_MODE_LAYOUTS_UPDATED. It runs a frame later because the game's frames have to be placed first.
local Respec = Shy.Clocked("Layouts: specialization", function()
	Stale()
	local editor = HUD.Editor
	if editor and editor.Follow and not editor.Passing() then editor.Follow() end
	if HUD.Relaid and not InCombatLockdown() then HUD.Relaid() end
	Seen()
end)
local spec = CreateFrame("Frame")
spec:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
spec:SetScript("OnEvent", function()
	if not Shy.Bare() then C_Timer.After(0, Respec) end
end)

EventRegistry:RegisterCallback("EditMode.Enter", function()
	Stale()
	theirs = true
	worn.kept = worn.n
end, L)
EventRegistry:RegisterCallback("EditMode.Exit", function()
	Stale()
	theirs = false
end, L)
function L.Theirs() return theirs end

---------------------------------------------------------------------------
-- What the game allows
---------------------------------------------------------------------------

-- Whether anything except a picked layout is unsaved.
local function Unsaved()
	local editor = HUD.Editor
	if not (editor and editor.Pending) then return false end
	worn.asked = true
	local pending = editor.Pending()
	worn.asked = nil
	return pending
end

function L.Able()
	if InCombatLockdown() then return false, SAY.fight end
	if theirs then return false, SAY.open end
	if Unsaved() then return false, HUD_EDIT_MODE_UNSAVED_CHANGES end
	if not Store() then return false, SAY.early end
	return true
end

local function Names(info)
	local taken = {}
	for _, preset in ipairs(Presets()) do taken[preset.name] = true end
	for _, layout in ipairs(info.layouts) do taken[layout.layoutName] = true end
	return taken
end

function L.NameOk(name)
	local info = Store()
	if not info then return false, SAY.early end
	if type(name) ~= "string" or strtrim(name) == "" then return false, HUD_EDIT_MODE_ERROR_ENTER_NAME end
	if strlenutf8(name) > LIMIT.name then return false, SAY.long end
	if not C_EditMode.IsValidLayoutName(name) then return false, HUD_EDIT_MODE_ERROR_ENTER_NAME end
	if Names(info)[name] then return false, HUD_EDIT_MODE_ERROR_DUPLICATE_NAME end
	return true
end

function L.Room(kind)
	local info = Store()
	if not info then return false, SAY.early end
	local most, layoutType, has = Constants.EditModeConsts.EditModeMaxLayoutsPerType, TypeOf(kind), 0
	for _, layout in ipairs(info.layouts) do
		if layout.layoutType == layoutType then has = has + 1 end
	end
	if has >= most then return false, HUD_EDIT_MODE_ERROR_MAX_LAYOUTS:format(most, most) end
	return true
end

-- Cuts UTF-8 text to a number of letters. Bytes 128 to 191 continue a letter.
local function Cut(text, letters)
	while strlenutf8(text) > letters do
		local last = #text
		while last > 1 and text:byte(last) >= 128 and text:byte(last) < 192 do last = last - 1 end
		text = text:sub(1, last - 1)
	end
	return strtrim(text)
end

function L.NameFree(base)
	local info = Store()
	base = Cut(strtrim(type(base) == "string" and base or ""), LIMIT.name)
	if base == "" or not C_EditMode.IsValidLayoutName(base) then base = "Layout" end
	local taken = info and Names(info) or {}
	if not taken[base] then return base end
	for n = 2, 99 do
		local tail = " " .. n
		local name = Cut(base, LIMIT.name - #tail) .. tail
		if not taken[name] then return name end
	end
	return nil
end

---------------------------------------------------------------------------
-- Checking a layout from a code
--
-- A code can come from anyone, so the layout is rebuilt field by field from values that make sense. Frames the code
-- doesn't have yet are filled in from a preset.
---------------------------------------------------------------------------

-- What the presets have. systems: [system][systemIndex][setting] = true. frames: [name] = true for the frames they're
-- anchored to. base: the list of systems for a gamepad ("gamepad") and for mouse and keyboard ("plain").
local shape
local function Shape()
	if shape then return shape end
	shape = { systems = {}, frames = { UIParent = true }, base = {} }
	for _, preset in ipairs(PresetLayouts()) do
		local slot = preset.interfaceStyle == Enum.InputDeviceInterfaceType.Gamepad and "gamepad" or "plain"
		shape.base[slot] = shape.base[slot] or preset.systems
		for _, entry in ipairs(preset.systems) do
			local bySystem = shape.systems[entry.system] or {}
			shape.systems[entry.system] = bySystem
			local settings = bySystem[entry.systemIndex or 0] or {}
			bySystem[entry.systemIndex or 0] = settings
			for _, pair in ipairs(entry.settings or {}) do settings[pair.setting] = true end
			local to = entry.anchorInfo and entry.anchorInfo.relativeTo
			if type(to) == "string" then shape.frames[to] = true end
		end
	end
	return shape
end

local function Num(v, most)
	return type(v) == "number" and v == v and v >= -most and v <= most
end

-- Whether a frame can be anchored to this name: a frame the presets use, or any Edit Mode frame.
local function Hangs(name, s)
	if type(name) ~= "string" or #name > LIMIT.frame or not name:find("^[%a_][%w_]*$") then return false end
	if s.frames[name] then return true end
	local frame = _G[name]
	return type(frame) == "table" and type(rawget(frame, "system")) == "number"
end

local function Anchor(a, s)
	if type(a) ~= "table" then return nil end
	if not (POINTS[a.point] and POINTS[a.relativePoint]) then return nil end
	if not (Num(a.offsetX, LIMIT.offset) and Num(a.offsetY, LIMIT.offset)) then return nil end
	if not Hangs(a.relativeTo, s) then return nil end
	return { point = a.point, relativeTo = a.relativeTo, relativePoint = a.relativePoint, offsetX = a.offsetX, offsetY = a.offsetY }
end

local function Slot(system, index) return system .. ":" .. (index or 0) end

-- Whether frames are anchored to each other in a circle, which SetPoint would refuse.
local function Ringed(systems)
	local at, state = {}, {}
	for _, entry in ipairs(systems) do at[Slot(entry.system, entry.systemIndex)] = entry end
	local function Walk(entry)
		if state[entry] == 2 then return false end
		if state[entry] == 1 then return true end
		state[entry] = 1
		for _, anchor in ipairs({ entry.anchorInfo, entry.anchorInfo2 }) do
			local frame = anchor.relativeTo ~= "UIParent" and _G[anchor.relativeTo] or nil
			local system = type(frame) == "table" and rawget(frame, "system") or nil
			local to = type(system) == "number" and at[Slot(system, rawget(frame, "systemIndex"))] or nil
			if to and Walk(to) then return true end
		end
		state[entry] = 2
		return false
	end
	for _, entry in ipairs(systems) do
		if Walk(entry) then return true end
	end
	return false
end

function L.Check(layout)
	if type(layout) ~= "table" or type(layout.systems) ~= "table" then return nil end
	local s = Shape()
	local count = #layout.systems
	if count == 0 or count > LIMIT.systems then return nil end
	local gamepad = layout.interfaceStyle == Enum.InputDeviceInterfaceType.Gamepad and s.base.gamepad ~= nil
	local clean, seen = {}, {}
	for i = 1, count do
		local entry = layout.systems[i]
		if type(entry) ~= "table" or not Num(entry.system, 100000) then return nil end
		if entry.systemIndex ~= nil and not Num(entry.systemIndex, 100000) then return nil end
		local settings = s.systems[entry.system] and s.systems[entry.system][entry.systemIndex or 0]
		-- Frames this version of the game doesn't have are skipped.
		if settings then
			local slot = Slot(entry.system, entry.systemIndex)
			if seen[slot] then return nil end
			local anchor = Anchor(entry.anchorInfo, s)
			if not anchor then return nil end
			local second
			if entry.anchorInfo2 ~= nil then
				second = Anchor(entry.anchorInfo2, s)
				if not second then return nil end
			end
			if type(entry.settings) ~= "table" or #entry.settings > LIMIT.settings then return nil end
			local kept, has = {}, {}
			for _, pair in ipairs(entry.settings) do
				if type(pair) ~= "table" or not Num(pair.setting, 100000) or not Num(pair.value, LIMIT.value) then return nil end
				if settings[pair.setting] and not has[pair.setting] then
					has[pair.setting] = true
					kept[#kept + 1] = { setting = pair.setting, value = pair.value }
				end
			end
			seen[slot] = { system = entry.system, systemIndex = entry.systemIndex, anchorInfo = anchor, anchorInfo2 = second,
				settings = kept, isInDefaultPosition = entry.isInDefaultPosition == true, has = has }
			clean[#clean + 1] = seen[slot]
		end
	end
	for _, entry in ipairs(gamepad and s.base.gamepad or s.base.plain) do
		local mine = seen[Slot(entry.system, entry.systemIndex)]
		if not mine then
			clean[#clean + 1] = Shy.CopyTable(entry)
		else
			for _, pair in ipairs(entry.settings or {}) do
				if not mine.has[pair.setting] then mine.settings[#mine.settings + 1] = { setting = pair.setting, value = pair.value } end
			end
		end
	end
	for _, entry in ipairs(clean) do entry.has = nil end
	if Ringed(clean) then return nil end
	return { layoutName = "", layoutType = Enum.EditModeLayoutType.Account, systems = clean,
		interfaceStyle = gamepad and Enum.InputDeviceInterfaceType.Gamepad or nil }
end

function L.Read(text)
	if type(text) ~= "string" then return nil, SAY.bad end
	text = strtrim(text)
	if text == "" or #text > LIMIT.text or text:find("[^\32-\126]") then return nil, SAY.bad end
	local ok, layout = pcall(C_EditMode.ConvertStringToLayoutInfo, text)
	if not ok then return nil, SAY.bad end
	layout = L.Check(layout)
	if not layout then return nil, SAY.bad end
	return layout
end

function L.Export(index)
	local info, count = Store()
	local layout = info and type(index) == "number" and LayoutAt(info, count, index) or nil
	if not layout then return nil, SAY.gone end
	local ok, text = pcall(C_EditMode.ConvertLayoutInfoToString, layout)
	if not ok or type(text) ~= "string" or text == "" then return nil, SAY.cant end
	return text
end

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------

local function IndexOf(info, count, key)
	if not key then return nil end
	local preset = tonumber(key:match("^preset:(%d+)$"))
	if preset then return preset <= count and preset or nil end
	for i, layout in ipairs(info.layouts) do
		if KeyOf(layout) == key then return i + count end
	end
	return nil
end

-- Call it after every write. Makes the layout `key` active and updates everything that depends on it. Without a key the
-- game chooses. told: what `heard` was before the write. If the event hasn't fired since, the game still has its old
-- layouts, and setting one active makes it read them again.
local function Land(key, told, who)
	local info, count = Store()
	local index = IndexOf(info, count, key)
	if not index then
		index = info.activeLayout
		if not RowAt(info, count, index) then index = C_EditMode.GetEditModeDefaultLayout() + 1 end
	end
	if heard == told or info.activeLayout ~= index then Go(index) end
	if heard == told then geterrorhandler()("Edit Mode layouts: no event after a change. The game shows the old list until you change layout.") end
	local editor = HUD.Editor
	if editor and editor.Follow and core.db and core.db.layouts then editor.Follow() end
	-- The game has moved its frames. This puts back the ones we place, before anything is drawn.
	if HUD.Relaid then HUD.Relaid() end
	by = who
	Seen()
	by = nil
end

function L.Switch(index, who)
	local ok, why = L.Able()
	if not ok then return false, why end
	local info, count = Store()
	local row = RowAt(info, count, index)
	if not row then return false, SAY.gone end
	if not row.usable then return false, SAY.style end
	if row.active then return true end
	local told = heard
	Go(index)
	Land(row.key, told, who or "hand")
	return true
end

---------------------------------------------------------------------------
-- Picking a layout in our Edit Mode
---------------------------------------------------------------------------

-- The switch happens at once, but it's pending: Save keeps it, and Revert goes back to the layout you were on. It fails
-- if anything else is unsaved, like in the game's Edit Mode.
function L.Wear(index)
	local editor, undo = HUD.Editor, HUD.Undo
	if not (editor and editor.Own and editor.Own() and undo) then return L.Switch(index) end
	local ok, why = L.Able()
	if not ok then return false, why end
	local info, count = Store()
	local row = RowAt(info, count, index)
	if not row then return false, SAY.gone end
	if not row.usable then return false, SAY.style end
	if row.active then return true end
	local was = RowAt(info, count, info.activeLayout)
	if was and was.key then worn.stood[worn.n] = was.key end
	-- A layout you were on before gets its old number, so nothing is pending when you're back on the saved one. After a
	-- delete two numbers can have the same layout. Then the saved one counts.
	local n
	for at, key in pairs(worn.stood) do
		if key == row.key and (n == nil or at == worn.kept) then n = at end
	end
	if not n then
		worn.top = worn.top + 1
		n = worn.top
	end
	worn.n = n
	Shy:Fire("SHY_LAYOUT_PICK", row.key, true)
	local told = heard
	Go(index)
	Land(row.key, told, "hand")
	Shy:Fire("SHY_LAYOUT_PICK", row.key, false)
	-- The undo steps so far are for the other layout's positions.
	undo.Restart()
	editor.Light()
	return true
end

if HUD.Undo then
	HUD.Undo.Keeper({ id = "layout", title = "your layout",
		take = function()
			if worn.asked then return worn.kept end
			return worn.n
		end,
		put = function(n)
			n = type(n) == "number" and n or 0
			if n == worn.n then return end
			worn.n = n
			local key = worn.stood[n]
			local info, count = Store()
			local index = info and IndexOf(info, count, key) or nil
			-- If the layout was deleted or can't be switched to now, you stay where you are.
			if not index or index == info.activeLayout or InCombatLockdown() or theirs then return end
			local told = heard
			Go(index)
			Land(key, told, "hand")
		end })
end
Shy:On("SHY_HUD_PENDING", function(pending)
	if not pending then worn.kept = worn.n end
end)
-- Our Edit Mode opened or closed.
Shy:On("SHY_HUD_LAYOUT", function()
	worn.n, worn.kept, worn.top = 0, 0, 0
	wipe(worn.stood)
end)

-- Adds a layout and switches to it. source: the layout's table, which is changed.
-- from: the key of the layout to copy our pieces' positions from. nil uses the positions on screen.
local function Make(name, kind, source, from, imported, who)
	local info, count = Store(true)
	local layoutType = TypeOf(kind)
	source.layoutName, source.layoutType, source.layoutIndex = name, layoutType, nil
	if source.interfaceStyle == Enum.InputDeviceInterfaceType.Mkb then source.interfaceStyle = nil end
	-- The game keeps the account's layouts first, then the character's. The new one goes last of its kind.
	local at
	for i, layout in ipairs(info.layouts) do
		if layout.layoutType == layoutType then at = i end
	end
	if not at and layoutType == Enum.EditModeLayoutType.Character then
		for i, layout in ipairs(info.layouts) do
			if layout.layoutType == Enum.EditModeLayoutType.Account then at = i end
		end
	end
	at = (at or 0) + 1
	table.insert(info.layouts, at, source)
	local key = KeyOf(source)
	local sets = core.db and core.db.layouts
	if sets and key then
		sets[key] = nil
		if from and from ~= core.db.layoutKey and sets[from] then sets[key] = Shy.CopyTable(sets[from]) end
	end
	local told = heard
	Save(info)
	C_EditMode.OnLayoutAdded(count + at, true, imported and true or false)
	Stale()
	Land(key, told, who or "hand")
	return key
end

local function MayMake(name, kind)
	local ok, why = L.Able()
	if not ok then return false, why end
	ok, why = L.Room(kind)
	if not ok then return false, why end
	return L.NameOk(name)
end

function L.New(name, kind, from)
	name = type(name) == "string" and strtrim(name) or name
	local ok, why = MayMake(name, kind)
	if not ok then return false, why end
	local info, count = Store()
	local row = RowAt(info, count, from or info.activeLayout)
	local source = row and LayoutAt(info, count, row.index)
	if not source then return false, SAY.gone end
	return true, nil, Make(name, kind, Shy.CopyTable(source), row.key)
end

function L.Import(text, name, kind, who)
	name = type(name) == "string" and strtrim(name) or name
	local ok, why = MayMake(name, kind)
	if not ok then return false, why end
	local layout = text
	if type(text) ~= "table" then
		layout, why = L.Read(text)
		if not layout then return false, why end
	else
		layout = L.Check(text)
		if not layout then return false, SAY.bad end
	end
	return true, nil, Make(name, kind, layout, nil, true, who)
end

function L.Rename(index, name)
	name = type(name) == "string" and strtrim(name) or name
	local ok, why = L.Able()
	if not ok then return false, why end
	local info, count = Store(true)
	local row = RowAt(info, count, index)
	if not row then return false, SAY.gone end
	if row.kind == "preset" then return false, SAY.preset end
	if name == row.name then return true end
	ok, why = L.NameOk(name)
	if not ok then return false, why end
	local on = RowAt(info, count, info.activeLayout)
	local layout = info.layouts[index - count]
	layout.layoutName = name
	local told = heard
	Save(info)
	Land(on and (on.index == index and KeyOf(layout) or on.key) or nil, told)
	return true
end

function L.Delete(index, land)
	local ok, why = L.Able()
	if not ok then return false, why end
	local info, count = Store(true)
	local row = RowAt(info, count, index)
	if not row then return false, SAY.gone end
	if row.kind == "preset" then return false, SAY.preset end
	local on = RowAt(info, count, info.activeLayout)
	table.remove(info.layouts, index - count)
	local told = heard
	Save(info)
	C_EditMode.OnLayoutDeleted(index)
	Stale()
	Land(land or (on and on.index ~= index and on.key) or nil, told)
	return true
end
