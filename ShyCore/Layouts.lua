-- The game's Edit Mode layouts, through its own store.
--
-- A layout is the game's: where its pieces stand, kept by the game for this character or for the account, beside
-- the ones it ships, which can't be changed. Ours follow it: each layout has its own set of our pieces
-- (Editor.lua). Everything here goes through the store's functions. The game's Edit Mode itself is never touched.
--
-- The game takes what is written and lays nothing out by it. It reads its layouts again as it is sent to one. So
-- every write ends in one call that sends it to the layout meant, the one it is on too, and never through another:
-- a layout passed through is laid out and seen.
--
-- Nothing is written in a fight, with the game's Edit Mode open, or with changes still unsaved. The limits are
-- the game's and so are the words: five layouts of each kind, a name no other layout has.
--
-- A layout that comes as text (the game's own, to share) is read by the game and then rebuilt here field by
-- field: only pieces the game has, hung on frames it knows, at places on the screen. What the game added since is
-- filled in from its own layout. Anything else is refused whole.
--
--   Shy.Layouts.List() -> { row, ... }     this character's, the account's, the game's: the game's own order
--        row = { index, name, kind = "character" | "account" | "preset", key, active, usable }
--   Shy.Layouts.Active() -> row            Shy.Layouts.Find(key) -> row
--   Shy.Layouts.Switch(index [, who]) -> ok, why
--   Shy.Layouts.Wear(index) -> ok, why     a layout you picked while arranging: worn at once, and it waits for Save
--   Shy.Layouts.New(name, kind [, from]) -> ok, why    a copy of a layout (the one you're on), and you're on it
--   Shy.Layouts.Rename(index, name) -> ok, why
--   Shy.Layouts.Delete(index [, land]) -> ok, why      land: the key of the layout to be on after
--   Shy.Layouts.Export(index) -> text, why             the game's own text for a layout
--   Shy.Layouts.Read(text) -> layout, why              that text read and checked
--   Shy.Layouts.Import(text, name, kind) -> ok, why
--   Shy.Layouts.Check(layout) -> layout                rebuilt as the game would take it; nil when it can't be
--   Shy.Layouts.NameOk(name) -> ok, why    Shy.Layouts.Room(kind) -> ok, why    Shy.Layouts.NameFree(base) -> name
--   Shy.Layouts.Able() -> ok, why          whether anything may be written now
--   Shy.Layouts.Theirs() -> bool           the game's Edit Mode is open
--
-- Bus: "SHY_LAYOUTS" (what, a, b), once the game's list has settled. "renamed" (old key, new key); "deleted" (key);
-- "active" (key, who): you are on another layout, and who asked when it was asked here; "list": anything else.

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core

local L = {}
Shy.Layouts = L

-- text: the game's own field takes this many letters. name: its name field's. The rest: more than any layout of the
-- game's holds, and a screen's width many times over.
local LIMIT = { text = 3000, name = 30, systems = 200, settings = 80, offset = 20000, value = 1000000, frame = 64 }
L.LIMIT = LIMIT
local POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
	BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local SAY = {
	fight = "Not in a fight.",
	open = "Close the game's Edit Mode first.",
	early = "The game's layouts aren't in yet.",
	gone = "That layout is gone.",
	preset = "That one is the game's. Make a new layout from it.",
	style = "That layout is for another way to play.",
	bad = "That isn't a layout code.",
	long = "That name is too long.",
	cant = "The game couldn't write that layout out.",
}
L.SAY = SAY

---------------------------------------------------------------------------
-- The store, read
---------------------------------------------------------------------------

-- The game hands out a whole copy of its store at every asking: it is read once and kept until the game says it
-- changed, or one of ours writes. What is kept is only read. A write asks for a fresh copy of its own (`fresh`).
local kept = { info = nil, row = nil, at = nil, style = nil }
local function Stale()
	kept.info, kept.row = nil, nil
end
L.Stale = Stale

local function Store(fresh)
	local info = not fresh and kept.info or nil
	if not info then
		info = C_EditMode.GetLayouts()
		if not (info and info.layouts and info.activeLayout) then return nil end
		if fresh then Stale() else kept.info = info end
	end
	return info, Enum.EditModePresetLayoutsMeta.NumValues
end
-- The store as last read, for whoever only reads it (Editor.lua). nil before the game has it.
function L.Store() return (Store()) end

-- Each write tells the cache. (The game says so too, inside the call, but not always.)
local function Go(index)
	C_EditMode.SetActiveLayout(index)
	Stale()
end
local function Save(info)
	C_EditMode.SaveLayouts(info)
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

-- A layout's key, as our sets are kept by it (Editor.lua): its kind and name, which last. Its place in the list shifts.
local function KeyOf(layout)
	local editor = HUD.Editor
	if editor and editor.KeyOf then return editor.KeyOf(layout) end
	if layout.layoutType == Enum.EditModeLayoutType.Character then
		local realm = Shy.Realm(true)
		if not realm then return nil end
		return "character:" .. UnitName("player") .. "-" .. realm .. ":" .. layout.layoutName
	end
	return "account:" .. layout.layoutName
end

-- Cached copy of Blizzard's preset layouts (shared by Presets, LayoutAt, and Shape).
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

-- The game offers a layout made for the way you play now: one with nothing said is for mouse and keys.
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

-- (The row is kept with the store, made again when the store, the layout or the way you play changes. A row handed
-- out is never written to: whoever holds it keeps what it said.)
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

-- A layout whole, a copy: one of yours from the store, or one of the game's.
local function LayoutAt(info, count, index)
	if index > count then return info.layouts[index - count] end
	for _, preset in ipairs(PresetLayouts()) do
		if preset.layoutIndex + 1 == index then return preset end
	end
	return nil
end

---------------------------------------------------------------------------
-- What changed, said once it has settled
---------------------------------------------------------------------------

local known      -- your layouts' keys as last seen, in the game's order
local on         -- the key of the layout you were last seen on
local by         -- who asked for the change being settled, when it was asked here
local heard = 0  -- how often the game said its layouts changed
local theirs = false
-- The layouts you picked this visit (L.Wear). Each pick is a count, and the count is what Save and Revert keep.
-- n: the count now. kept: the count as last saved. top: the highest given. stood: the layout each count is on.
local worn = { n = 0, kept = 0, top = 0, stood = {} }

local function Seen()
	local info, count = Store()
	if not info then return end
	local now, has = {}, {}
	for i, layout in ipairs(info.layouts) do
		local key = KeyOf(layout)
		if not key then return end   -- (the realm isn't known yet)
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
		-- One name gone and one new at the same place: renamed.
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

-- The game's news comes in the middle of a write, and a layout may only be passed through: looked at a frame later.
local due = false
local Later = Shy.Clocked("Layouts", function()
	due = false
	Seen()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- (the realm's name may come only now)
events:SetScript("OnEvent", function(_, event)
	Stale()
	if event == "EDIT_MODE_LAYOUTS_UPDATED" then heard = heard + 1 end
	if Shy.Bare() or due then return end
	due = true
	C_Timer.After(0, Later)
end)

EventRegistry:RegisterCallback("EditMode.Enter", function()
	Stale()
	theirs = true
	worn.kept = worn.n   -- (a visit begins: what stands is what is kept)
end, L)
EventRegistry:RegisterCallback("EditMode.Exit", function()
	Stale()
	theirs = false
end, L)
function L.Theirs() return theirs end

---------------------------------------------------------------------------
-- The game's rules
---------------------------------------------------------------------------

-- Whether anything waits for Save but a layout you picked: the pick is left out of the asking.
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

-- A name as the game takes one: something, no longer than its field holds, in letters it allows, and no layout's
-- already (the game's own layouts' names too).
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

-- Cut to so many letters, never through one.
local function Cut(text, letters)
	while strlenutf8(text) > letters do
		local last = #text
		while last > 1 and text:byte(last) >= 128 and text:byte(last) < 192 do last = last - 1 end
		text = text:sub(1, last - 1)
	end
	return strtrim(text)
end

-- A name no layout has: the one asked for, or it with a number after.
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
-- A layout that came as text, checked
---------------------------------------------------------------------------

-- What the game's own layouts hold: every piece with its settings, the frames they hang on, and a whole list of
-- pieces for each way to play.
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

-- A frame a piece may hang on: the screen, one the game's own layouts name, or a piece of Edit Mode's.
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

-- Pieces hung on each other round in a ring could never be placed.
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
		-- (A piece the game no longer has is left out, as the game leaves it out.)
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
	-- What the game has and the layout doesn't, from the game's own.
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

-- After a write: the game has read it and stands on the layout meant (`key`; nil: wherever it went), ours follow,
-- and it is said. told: how often the game had spoken before the write. The game reads its layouts as it is sent
-- to one, the one it is on too: one call, to the layout meant and no other. A layout passed through on the way
-- would be laid out and seen. Silence after that is told to the error bag: the game still lists what it had.
local function Land(key, told, who)
	local info, count = Store()
	local index = IndexOf(info, count, key)	if not index then
		index = info.activeLayout
		if not RowAt(info, count, index) then index = C_EditMode.GetEditModeDefaultLayout() + 1 end
	end
	if heard == told or info.activeLayout ~= index then Go(index) end
	if heard == told then geterrorhandler()("Edit Mode layouts: the game took a change and said nothing. It lists them as they were until you change layout.") end
	local editor = HUD.Editor
	if editor and editor.Follow and core.db and core.db.layouts then editor.Follow() end
	-- (The game laid its frames out by the layout: what ours places or seats goes back in the same frame.)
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
-- A layout picked while arranging
---------------------------------------------------------------------------

-- In our own Edit Mode a layout you pick waits like a move. The game goes to it at once, so you see it. Save keeps
-- it, and Revert takes you back to the one you were on as last saved. With anything else unsaved it is refused, as
-- the game refuses it. Anywhere else it is a switch and nothing waits.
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
	-- A layout you stood on already is that count again: back on the one last saved, nothing waits.
	local n
	for at, key in pairs(worn.stood) do
		if key == row.key then n = at end
	end
	if not n then
		worn.top = worn.top + 1
		n = worn.top
	end
	worn.n = n
	local told = heard
	Go(index)
	Land(row.key, told, "hand")
	-- (Another layout's screen: a step from before would put pieces back into one that is no longer there.)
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
			-- (Gone since, or no time for it: you stay, and this is where that count stands now.)
			if not index or index == info.activeLayout or InCombatLockdown() or theirs then return end
			local told = heard
			Go(index)
			Land(key, told, "hand")
		end })
end
Shy:On("SHY_HUD_PENDING", function(pending)
	if not pending then worn.kept = worn.n end
end)
-- A visit begins and ends with nothing picked.
Shy:On("SHY_HUD_LAYOUT", function()
	worn.n, worn.kept, worn.top = 0, 0, 0
	wipe(worn.stood)
end)

-- A layout into the store under a name, and you on it. source: the layout's table. from: the key of the layout whose
-- set of our pieces it starts with (nil: the screen as it stands).
local function Make(name, kind, source, from, imported, who)
	local info, count = Store(true)
	local layoutType = TypeOf(kind)
	source.layoutName, source.layoutType, source.layoutIndex = name, layoutType, nil
	if source.interfaceStyle == Enum.InputDeviceInterfaceType.Mkb then source.interfaceStyle = nil end
	-- After the last of its kind; a character's first one after the account's; else the first of yours.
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

-- text: the game's own text, or a layout already read (Shy.Layouts.Read). who: as Switch's.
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
