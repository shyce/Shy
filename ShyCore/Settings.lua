-- Shy.Settings: the Settings room of the /shy window, one list with the settings of every addon. The window's search
-- field searches this list from any room. It also finds slash commands, the window's other rooms ("doors") and addons
-- to turn on.
--
-- An addon describes its settings once, in its Options.lua:
--
--   T:Settings({
--       { section = "Beside the minimap" },                       a caption for the entries after it
--       { key = "debuffs", label = "Debuffs", desc = "..." },     a switch: T.db.debuffs, true or false
--       { key = "size", label = "Size", min = 20, max = 44, step = 2 },                         a slider
--       { key = "look", label = "Buffs", items = { { value = "run", text = "Icons" }, ... } },  a choice
--       { key = "tint", label = "Color", color = true },          a color: T.db.tint = { r, g, b }
--       { key = "name", label = "Name", text = true },            a text field
--       { label = "Moved windows", button = "Reset", run = function() end },   a button
--       { note = "..." },                                         a line of text
--       { build = function(parent, width, step) return frame end, height = 120 },   your own frame. If it has many
--                                                                 parts, call step() between them. It may yield
--                                                                 until the next frame, so call it from build
--                                                                 itself, not from a callback.
--   })
--
-- Fields of an entry:
--   key        where the value is saved: a name in T.db, or a path ("card.shown"). The default comes from T.defaults.
--   get, set   for a value that isn't read or saved like that. A color's get returns r, g, b, and set receives them.
--   default    the default, if T.defaults doesn't have it. Can be a function.
--   preset     { all = ..., default = ..., game = ... }: another default for each start preset
--   id         its name for Shy.Settings.Entry when it has no key
--   label      one to four words
--   desc       one sentence about what changes on the screen. A function is called again on every redraw.
--   words      more words to find it by
--   shown()    false hides the entry            needs = "Frames": hides it without that addon
--   enabled()  false disables it. A second return value is the reason, shown on mouseover.
--   apply(v)   called after a change, instead of the list's `apply`
--   format(v)  the text for a slider's value. The row is measured with the texts at both ends.
--   widest     the slider value with the widest text, when it's not at one of the ends
--   settle     true: a slider only sets its value when you release it
--   says()     a short text after the label, such as the current state
--   run(button)   what a button does            button: its text, or a function that returns it ("Go")
--   secure     for a button that opens a game window: the game button to click before run, by name, or a function that
--              returns the name or nil (Shy.GameClick)       open: GameClick's opts.open
--   confirm    true: a button needs a second click ("Sure?")
--   alert      true: a note in the warning color
--   placeholder, maxLetters   for a text field
--   height     of your own frame: a number, or function(width), which is called again after every change
--   sub        true: indented, for a setting that belongs to the one above
--   shows(v)   for a choice with a value that means "follow the theme" or similar: returns the choice that value
--              currently results in. That one is marked. Picking it saves the following value again.
--   dropdown   true: always a dropdown, even with few short choices
--   kind       only if it can't be told from the other fields: "toggle", "slider", "choice", "color", "text", "action",
--              "note" or "custom"
-- Fields of the list itself:
--   apply()    called after a change. Default: T:Apply()
--   reset()    what the Defaults button does. Default: T:ResetDB(), then apply
--
--   Shy.Settings.Open()            opens the room
--   Shy.Settings.Show(addon)       opens it at an addon
--   Shy.Settings.Ask(addon)        the next time the list is drawn, it starts at this addon
--   Shy.Settings.Find(words)       opens it with a search, as if typed into the window's field
--   Shy.Settings.Query(text)       filters the list. Called by the search field. "" shows everything.
--   Shy.Settings.Undo()            undoes the player's last change in the list. false if there is none.
--   Shy.Settings.Undoes()          what that would undo: addon title, setting label, old value as text. nil if nothing.
--   Shy.Settings.Hand(on) / HandBack(addons) / HandNow() / HandMoved()   the player's changes since Hand(true), for
--                                  setup, which can still be canceled (see below)
--   Shy.Settings.Refresh()         call it after changing a setting outside the list (a command, a menu, Edit Mode).
--                                  Redraws on the next frame if the room is open. Not needed for the game's CVars.
--   Shy.Settings.Groups()          the list by addon: { key, addon, title, entries }
--   Shy.Settings.Get(m) / Set(m, value) / Default(m) / Changed(m) / Reset(m) / Shown(m)   m: an item of `entries`
--   Shy.Settings.Defaults(group)   resets all settings of an addon
--   Shy.Settings.Entry(suffix, key)    one entry by addon suffix ("Bags") and key or id, or nil. The game's settings
--                                  have the suffix "Game" and the keys from Shy.Setup.GAME.
--   Shy.Settings.Value(suffix, key)    its value
--   Shy.Settings.Change(suffix, key, value)   changes it from code, with everything a click would do except Undo. Does
--                                  nothing if it already has the value. false if there is no such setting.
--   Shy.Settings.ByCode()          true while Change runs, so a callback can tell a click from code
--   Shy.Settings.Batch(fn)         runs fn, and each addon's `apply` once after it instead of after every change
--   Shy.Settings.Count()           how many settings are shown
--   Shy.Settings.List()            the room's UI.List. nil until the room was opened.
--   Shy.Settings.ReadAhead()       starts building the search index over several frames
-- Bus: SHY_SETTING (addon, key or id, value) after a change made here. For one addon only:
-- Shy:OnFor("SHY_SETTING", T, function(_, key, value) end).
local Shy = Shy
local UI, Theme, Hub, Search, B = Shy.UI, Shy.Theme, Shy.Hub, Shy.Search, Shy.Brand
local Settings = Shy.Settings
local C = UI.colors
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

-- Sizes in units:
--   TOP the strip above the list, with FIELD the height of its content. COUNT: from its right end to Undo.
--   NAV the addon column's width, LINE and CAP its lines and captions, MARK the width of its marker, GAP its distance to
--   the list. A room narrower than NARROW has a menu button instead of the column, JUMP wide.
--   HEAD, SECTION, ROW: heights of an addon's heading, a caption and a setting. SAYS: per line of its description. TAIL:
--   space after an addon's last row. NOTE: space above and below a note. PAD: a row's margin. SUB: the indent of `sub`.
--   ROOM: least space between a row's text and its control. BAR: the scroll bar's width, of which BACK is its track. The
--   reset button is in the rest.
--   SWITCH, SWATCH, PICK, BUTTON, GROOVE: widths of a switch, a color, a dropdown or text field, a button, a slider.
--   FEW: a choice with this many items at most is shown as buttons, if they aren't wider than CONTROL together. SEG and
--   SEG_LETTER: a button's margins, and width per letter.
-- Others: EASE, the marker's speed per second. LETTER, a letter's average width. SURE: how far off LETTER may be, as a
-- factor, before a text has to be measured. READ and STEP, in ms: how long indexing runs between checks of its time
-- limit, and how long an entry's `build` may take per frame.
local S = { TOP = 40, NARROW = 620, JUMP = 180, NAV = 164, GAP = 20, BAR = 14, LINE = 22, CAP = 24, HEAD = 50, SECTION = 30, ROW = 28, SAYS = 13,
	TAIL = 18, PAD = 14, CONTROL = 220, GROOVE = 168, ROOM = 18, BACK = 4, FIELD = 28, COUNT = 96, EASE = 14, MARK = 2, LETTER = 5.6, READ = 1, SURE = 1.3,
	SWITCH = 36, SWATCH = 38, PICK = 180, BUTTON = 96, NOTE = 8, SUB = 16, FEW = 3, SEG = 22, SEG_LETTER = 8, STEP = 2 }
local KEPT = { toggle = true, slider = true, choice = true, color = true, text = true }
local WIDE = { toggle = S.SWITCH, color = S.SWATCH, text = S.PICK, action = S.BUTTON, door = S.BUTTON }

---------------------------------------------------------------------------
-- The model: everything in the list
---------------------------------------------------------------------------

-- groups holds one entry per addon, plus "room <key>" groups for the game's settings and the window's rooms. docs is
-- everything the search can find. index is the search, and the first `indexed` docs are in it.
local model = { stamp = -1, commands = -1, groups = {}, byKey = {}, count = 0 }
-- [entry table] = its record `m`, and entry tables made here for commands and rooms.
local records, commandEntries, doorEntries = {}, {}, {}

local function KindOf(e)
	if e.kind then return e.kind end
	if e.section then return "section" end
	if e.note then return "note" end
	if e.build then return "custom" end
	if e.run then return "action" end
	if e.items then return "choice" end
	if e.min then return "slider" end
	if e.color then return "color" end
	if e.text then return "text" end
	return "toggle"
end

local function Path(key)
	local parts = {}
	for part in tostring(key):gmatch("[^.]+") do parts[#parts + 1] = tonumber(part) or part end
	return parts
end

local function Read(root, path)
	local t = root
	for i = 1, #path do
		if type(t) ~= "table" then return nil end
		t = t[path[i]]
	end
	return t
end

local function Write(root, path, value)
	local t = root
	for i = 1, #path - 1 do
		local nxt = t[path[i]]
		if type(nxt) ~= "table" then
			nxt = {}
			t[path[i]] = nxt
		end
		t = nxt
	end
	t[path[#path]] = value
end

-- The list's record `m` for an entry `e`. The same table every time, because rows, undo and the search keep it. under: its
-- section's record.
local function Record(group, e, section)
	local m = records[e]
	if not m then
		m = { e = e }
		records[e] = m
	end
	m.group, m.kind, m.under = group, KindOf(e), section
	if m.pathOf ~= e.key then m.path, m.pathOf = e.key and Path(e.key) or nil, e.key end
	m.label = e.label or e.section or ""
	m.desc = e.desc or e.note
	if type(m.desc) == "function" then
		m.says = m.desc
		m.desc = m.says() or ""
	else
		m.says = nil
	end
	m.hw, m.columnAt, m.sideAt = nil, nil, nil
	return m
end

function Settings.Shown(m)
	local e = m.e
	if e.needs and not Shy.addons[e.needs] then return false end
	if e.shown and not e.shown() then return false end
	local under = m.under
	if under and under ~= m then return Settings.Shown(under) end
	return true
end

function Settings.Get(m)
	local e = m.e
	if e.get then return e.get() end
	local db = m.group.addon.db
	if not (db and m.path) then return nil end
	local value = Read(db, m.path)
	if m.kind == "color" and type(value) == "table" then return value[1], value[2], value[3] end
	return value
end

function Settings.Default(m)
	local e = m.e
	local preset = e.preset and Shy.Setup and Shy.Setup.Preset and Shy.Setup.Preset()
	if preset and e.preset[preset] ~= nil then return e.preset[preset] end
	local default = e.default
	if type(default) == "function" then default = default() end
	if default == nil and m.path then default = Read(m.group.addon.defaults or {}, m.path) end
	return default
end

local function Same(a, b)
	if type(a) == "number" and type(b) == "number" then return abs(a - b) < 0.0001 end
	return a == b
end

function Settings.Changed(m)
	if not KEPT[m.kind] then return false end
	local default = Settings.Default(m)
	if default == nil then return false end
	if m.kind == "color" then
		if type(default) ~= "table" then return false end
		local r, g, b = Settings.Get(m)
		return not (Same(r, default[1]) and Same(g, default[2]) and Same(b, default[3]))
	end
	return not Same(Settings.Get(m), default)
end

-- While Settings.Batch runs: { [group] = true } for the groups whose `apply` runs at its end.
local batch
-- Above 0 while Settings.Change or HandBack runs.
local byCode = 0
-- stack: the player's changes, latest last: { m, at = time, the old value (three for a color) }. STEPS: the most it
-- keeps. RUN: changes of one setting less than this many seconds apart are one step, such as a dragged slider.
local undo = { stack = {}, STEPS = 50, RUN = 1 }
-- After Settings.Hand(true): [m] = the values it had before the player's first change.
local hand

local function GroupApply(group)
	local told, addon = group.told, group.addon
	if told and told.apply then
		told.apply()
	elseif addon.Apply then
		addon:Apply()
	end
end

local function Applied(m, ...)
	local e, group = m.e, m.group
	if e.apply then
		e.apply(...)
	elseif batch then
		batch[group] = true
	else
		GroupApply(group)
	end
	Shy:Fire("SHY_SETTING", group.addon, e.key or e.id, ...)
	Settings.Refresh()
end

function Settings.Set(m, ...)
	local e, db = m.e, m.group.addon.db
	-- Picking what the default currently results in saves the default, so it keeps following.
	if e.shows then
		local value, default = ..., Settings.Default(m)
		if default ~= nil and value ~= default and e.shows(default) == value then return Settings.Set(m, default) end
	end
	if byCode == 0 and KEPT[m.kind] and hand and hand[m] == nil then hand[m] = { Settings.Get(m) } end
	-- No undo steps during setup. Closing setup undoes everything.
	if byCode == 0 and not undo.running and not hand and KEPT[m.kind] then
		local stack, now = undo.stack, GetTime()
		local top = stack[#stack]
		if top and top.m == m and now - top.at < undo.RUN then
			top.at = now
		else
			local step = { m = m, at = now, Settings.Get(m) }
			if m.kind == "color" or not Same(step[1], (...)) then
				if #stack >= undo.STEPS then table.remove(stack, 1) end
				stack[#stack + 1] = step
			end
		end
	end
	if e.set then
		e.set(...)
	elseif m.path and db then
		if m.kind == "color" then
			local color = Read(db, m.path)
			if type(color) ~= "table" then
				color = {}
				Write(db, m.path, color)
			end
			color[1], color[2], color[3] = ...
		else
			Write(db, m.path, (...))
		end
	end
	Applied(m, ...)
end

function Settings.Reset(m)
	local default = Settings.Default(m)
	if default == nil then return end
	if m.kind == "color" then
		Settings.Set(m, default[1], default[2], default[3])
	else
		Settings.Set(m, default)
	end
end

function Settings.Defaults(group)
	local told, addon = group.told, group.addon
	if told.reset then
		told.reset()
	else
		addon:ResetDB()
		if told.apply then told.apply() elseif addon.Apply then addon:Apply() end
	end
	Settings.Refresh()
end

local function Synthetic(cache, key, make)
	local e = cache[key]
	if not e then
		e = make()
		cache[key] = e
	end
	return e
end

-- The texts a setting is found by. named: the name of an entry without a label.
local function Sought(m)
	return m.e.named or m.label, m.e.words or "", m.desc or ""
end

-- Whether the search index still fits a rebuilt list: every indexed entry is at the same place with the same texts.
local function Kept(was, docs)
	local read = model.indexed
	if not (was and model.index) or read > #docs then return false end
	for i = 1, read do
		local m = docs[i]
		if m ~= was[i] then return false end
		local name, words, desc = Sought(m)
		if m.read ~= name or m.readWords ~= words or m.readWhere ~= m.where or m.readDesc ~= desc then return false end
	end
	return true
end

-- Rebuilds the model if settings, rooms or commands were added since (Settings.stamp counts up).
local function Model()
	local listed = Hub.Commands()
	if model.stamp == Settings.stamp and model.commands == #listed then return model end
	model.stamp, model.commands = Settings.stamp, #listed
	local groups, byKey = {}, {}
	model.groups, model.byKey, model.count = groups, byKey, nil
	local docs, was = {}, model.docs
	model.docs = docs

	local function Add(group, e, section)
		local m = Record(group, e, section)
		group.entries[#group.entries + 1] = m
		local id = e.key or e.id
		if id then group.ids[id] = m end
		if m.kind ~= "section" then
			m.where = group.where .. " " .. (section and section.label or "")
			docs[#docs + 1] = m
		end
		return m
	end

	local function Group(told, category)
		local addon = told.addon
		local group = model.kept and model.kept[addon.suffix] or { head = { isHead = true }, tail = { blank = true, h = S.TAIL }, hits = {} }
		group.head.group, group.head.h, group.tail.group = group, S.HEAD, group
		group.key, group.addon, group.told, group.category = addon.suffix, addon, told, category
		group.title = addon.internal and "General" or addon.suffix
		group.tagline = addon.internal and "What every addon shares." or addon.tagline
		group.mark = addon.mark
		group.where = (addon.internal and (Shy.Brand.FAMILY .. " " .. Shy.Brand.OLD .. " general") or (addon.name .. " " .. addon.suffix))
		group.entries, group.ids = {}, {}
		local section
		for _, e in ipairs(told.entries) do
			local m = Add(group, e, section)
			if m.kind == "section" then
				section, m.under = m, nil
			end
		end
		-- The addon's slash commands. ShyCore's are listed in the Tools room and added as doors below.
		local first = true
		for _, command in ipairs(listed) do
			if command.addon and command.addon.name == addon.name then
				if first then
					first = false
					section = Add(group, Synthetic(commandEntries, "section " .. addon.suffix, function()
						return { section = "Commands", words = "slash command" }
					end))
					section.under = nil
				end
				local e = Synthetic(commandEntries, command.word, function() return { kind = "command" } end)
				e.label, e.desc = "/shy " .. command.word, command.help
				Add(group, e, section)
			end
		end
		groups[#groups + 1] = group
		byKey[group.key] = group
		return group
	end

	local core = Settings.told[Shy.core.suffix]
	if core then Group(core, nil) end
	-- The game's settings, from the list setup and the Game room use.
	local setup = Shy.Setup
	if setup and setup.GAME then
		local key = "room game"
		local group = model.kept and model.kept[key] or { head = { isHead = true }, tail = { blank = true, h = S.TAIL }, hits = {} }
		group.head.group, group.head.h, group.tail.group = group, S.HEAD, group
		group.key, group.addon, group.room, group.plain = key, Shy.core, "game", true
		group.title, group.mark = "Game", Shy.core.mark
		group.tagline = "The game's settings."
		group.where = group.title
		group.entries, group.ids = {}, {}
		groups[#groups + 1] = group
		byKey[key] = group
		local named, order = {}, {}
		for _, def in ipairs(setup.GAME) do
			if not named[def.group] then
				named[def.group] = {}
				order[#order + 1] = def.group
			end
			local list = named[def.group]
			list[#list + 1] = def
		end
		for _, name in ipairs(order) do
			local section = Add(group, Synthetic(doorEntries, "game section " .. name, function()
				return { section = name, shown = function()
					for _, def in ipairs(named[name]) do
						if setup.Listed(def) then return true end
					end
					return false
				end }
			end))
			section.under = nil
			for _, def in ipairs(named[name]) do
				Add(group, Synthetic(doorEntries, "game " .. def.key, function()
					return { id = def.key, label = def.title, desc = def.desc, words = def.group .. " game option",
						shown = function() return setup.Listed(def) end,
						enabled = function()
							if setup.Owned(def) then return false, def.holder end
							return true
						end,
						get = function() return setup.Is(def) end,
						set = function(on) setup.Switch(def, on) end,
						apply = function() end }
				end), section)
			end
		end
	end
	for _, category in ipairs(Shy.Listed(function(a) return Settings.told[a.suffix] ~= nil end)) do
		for _, addon in ipairs(category.addons) do Group(Settings.told[addon.suffix], category.title) end
	end
	-- The window's rooms. They only show up in a search.
	local rooms = {}
	for _, item in ipairs(Hub.Rooms()) do rooms[item.key] = item.label end
	local doors = {}
	for i, door in ipairs(Settings.doors) do doors[i] = door end
	for _, command in ipairs(listed) do
		if not command.addon then
			local door = Synthetic(doorEntries, "command " .. command.word, function()
				return { room = "tools", head = "Commands", words = "slash command" }
			end)
			door.label, door.desc = "/shy " .. command.word, command.help
			doors[#doors + 1] = door
		end
	end
	for i, door in ipairs(doors) do
		local key = "room " .. door.room
		local group = byKey[key]
		if not rooms[door.room] then
			-- The room is empty without the addon that fills it.
		elseif not group then
			group = model.kept and model.kept[key] or { head = { isHead = true }, tail = { blank = true, h = S.TAIL }, hits = {} }
			group.head.group, group.head.h, group.tail.group = group, S.HEAD, group
			group.key, group.addon, group.door, group.room = key, Shy.core, true, door.room
			group.title, group.mark = rooms[door.room] or door.room, Shy.core.mark
			group.tagline = "A page of this window."
			group.where = group.title
			group.entries, group.ids = {}, {}
			groups[#groups + 1] = group
			byKey[key] = group
		end
		if group then
			local e = Synthetic(doorEntries, door, function() return { kind = "door" } end)
			e.label, e.desc, e.words, e.door = door.label, door.desc, door.words, door
			Add(group, e, nil)
		end
	end
	-- The addons themselves, each with the row it has on the Home page.
	local parts, group = Shy.Parts, byKey["room home"]
	if parts and group then
		for _, item in ipairs(parts.Keys()) do
			local key = item.key
			local e = Synthetic(doorEntries, "part " .. key, function()
				return { kind = "custom", id = key, height = parts.H,
					build = function(parent, width) return parts.Row(parent, width, key) end,
					shown = function() return parts.Has(key) end }
			end)
			e.named, e.words, e.desc = item.title, "feature part addon turn on off", item.words
			Add(group, e, nil)
		end
	end
	model.kept = byKey
	if not Kept(was, docs) then model.index, model.indexed = Search.New(), 0 end
	return model
end

-- Adds entries to the search index for `ms` milliseconds, or all of them without `ms`. True when complete. Starts when
-- the search field gets focus (ReadAhead). A search finishes it if needed. READ: the fields and their weights.
local READ = { { "", 1 }, { "", 0.7 }, { "", 0.5 }, { "", 0.4 } }
local function Index(ms)
	local docs, index = model.docs, model.index
	local from = debugprofilestop()
	while model.indexed < #docs do
		local m = docs[model.indexed + 1]
		local name, words, desc = Sought(m)
		m.read, m.readWords, m.readWhere, m.readDesc = name, words, m.where, desc
		READ[1][1], READ[2][1], READ[3][1], READ[4][1] = name, words, m.where, desc
		index:Add(m, READ)
		model.indexed = model.indexed + 1
		if ms and debugprofilestop() - from >= ms then break end
	end
	return model.indexed >= #docs
end

local ReadAhead
ReadAhead = Shy.Clocked("settings: words read for the search", function()
	Model()
	while not Index(S.READ) do
		if not Shy.Turns.Room() then
			Shy.Turns.Do(ReadAhead, model, Shy.Turns.RANK.first)
			return
		end
	end
end)
function Settings.ReadAhead()
	Shy.Turns.Do(ReadAhead, model, Shy.Turns.RANK.first)
end

function Settings.Groups() return Model().groups end

function Settings.Entry(suffix, key)
	local group = Model().byKey[suffix == "Game" and "room game" or suffix]
	return group and group.ids and group.ids[key] or nil
end

function Settings.Value(suffix, key)
	local m = Settings.Entry(suffix, key)
	if m then return Settings.Get(m) end
end

function Settings.Batch(fn)
	if batch then return fn() end
	batch = {}
	local ok, err = pcall(fn)
	local waiting = batch
	batch = nil
	for group in pairs(waiting) do GroupApply(group) end
	if not ok then geterrorhandler()(err) end
end

-- Rows call Settings.Set directly. For example, an addon that is off turns on when the player changes one of its
-- settings, but not when code does.
function Settings.ByCode() return byCode > 0 end
function Settings.Change(suffix, key, ...)
	local m = Settings.Entry(suffix, key)
	if not m then return false end
	if select("#", ...) == 1 and m.kind ~= "action" and Same(Settings.Get(m), (...)) then return true end
	byCode = byCode + 1
	local ok, err = pcall(Settings.Set, m, ...)
	byCode = byCode - 1
	if not ok then geterrorhandler()(err) end
	return true
end

-- Tracks the player's changes while setup is open, because setup undoes them if it's closed before Finish.
--   Shy.Settings.Hand(true)    starts, and clears the undo steps. Hand(false) stops. Hand() returns the changes so far,
--                              { [m] = old values }, or nil.
--   Shy.Settings.HandBack(addons)   undoes them and starts again. addons true: keeps changes to the game's settings,
--                              which aren't part of a profile.
--   Shy.Settings.HandNow()     the current values of the changed addon settings: { { suffix, key, values }, ... }
--   Shy.Settings.HandMoved()   whether any of them differs from its old value
function Settings.HandMoved()
	for m, values in pairs(hand or {}) do
		local a, b, c = Settings.Get(m)
		if not Same(a, values[1]) or (m.kind == "color" and (b ~= values[2] or c ~= values[3])) then return true end
	end
	return false
end
function Settings.Hand(on)
	if on == nil then return hand end
	hand = on and {} or nil
	if on then wipe(undo.stack) end
end
function Settings.HandBack(addons)
	local was = hand
	if not was then return end
	hand = {}
	Model()
	byCode = byCode + 1
	local ok, err = pcall(Settings.Batch, function()
		for m, values in pairs(was) do
			if model.byKey[m.group.key] == m.group and (m.group.told or not addons) then
				Settings.Set(m, unpack(values, 1, m.kind == "color" and 3 or 1))
			end
		end
	end)
	byCode = byCode - 1
	if not ok then geterrorhandler()(err) end
end
function Settings.HandNow()
	local out = {}
	for m in pairs(hand or {}) do
		local key = m.e.key or m.e.id
		if key and m.group.told then out[#out + 1] = { m.group.key, key, { Settings.Get(m) } } end
	end
	return out
end

-- The next undo step, or nil. Drops steps of addons that are gone from the list.
local function Step()
	local stack = undo.stack
	local step = stack[#stack]
	while step and model.byKey[step.m.group.key] ~= step.m.group do
		stack[#stack] = nil
		step = stack[#stack]
	end
	return step
end
function Settings.Undo()
	Model()
	local step = Step()
	if not step then return false end
	undo.stack[#undo.stack] = nil
	undo.running = true
	local m = step.m
	local ok, err
	if m.kind == "color" then ok, err = pcall(Settings.Set, m, step[1], step[2], step[3]) else ok, err = pcall(Settings.Set, m, step[1]) end
	undo.running = nil
	if not ok then geterrorhandler()(err) end
	return true
end
function Settings.Undoes()
	Model()
	local step = Step()
	if not step then return nil end
	local m, value = step.m, step[1]
	local e, was = m.e, nil
	if m.kind == "toggle" then
		was = value and "on" or "off"
	elseif m.kind == "color" then
		was = "the color it had"
	elseif m.kind == "choice" then
		local items = type(e.items) == "function" and e.items() or e.items
		for _, item in ipairs(items or {}) do
			if item.value == value then was = item.text end
		end
	elseif m.kind == "slider" and e.format then
		was = e.format(value)
	elseif m.kind == "text" then
		was = "\"" .. tostring(value or "") .. "\""
	end
	return m.group.title, m.label, was or tostring(value)
end

---------------------------------------------------------------------------
-- The room
---------------------------------------------------------------------------

-- The room's frames and state. epoch goes up with every Fill, and a row updates when it's drawn in a new epoch. items:
-- the rows in order. query: the search. asked: the addon to scroll to. pool: unused rows by Pool.Key.
local room = { query = "", epoch = 0, items = {}, order = {}, ranges = {}, parts = {}, pool = {} }

-- Settings hidden by shown() or needs aren't counted.
function Settings.Count()
	local now = Model()
	if now.count and now.countedAt == room.epoch then return now.count end
	local count = 0
	for _, group in ipairs(now.groups) do
		for _, m in ipairs(group.entries) do
			if KEPT[m.kind] and Settings.Shown(m) then count = count + 1 end
		end
	end
	now.count, now.countedAt = count, room.epoch
	return count
end

function Settings.List() return room.list end

local drawing = room

local function Searching() return drawing.query ~= "" end

-- Few short choices are shown as buttons (UI.Segmented), others in a dropdown. Returns the width of all buttons, or nil
-- for a dropdown. All buttons are as wide as the longest text needs.
local function Side(e)
	local items = e.items
	if e.dropdown or type(items) ~= "table" or #items > S.FEW then return nil end
	local longest = 0
	for _, item in ipairs(items) do longest = max(longest, #item.text) end
	local wide = #items * (S.SEG + S.SEG_LETTER * longest)
	if wide > S.CONTROL then return nil end
	return wide
end

-- Goes up when the font changes. Widths measured with another value are measured again.
local face = 0

-- The width of a slider's value text.
local function Column(m)
	if m.columnAt ~= face then
		local e = m.e
		m.column, m.columnAt = UI.SliderSays(e.min, e.max, e.step or 1, e.format, e.widest), face
	end
	return m.column
end

-- The width of a row's control. nil when it has none.
local function ControlWidth(m)
	if m.kind == "slider" then return S.GROOVE + Column(m) end
	if m.kind == "choice" then
		if m.sideAt ~= face then
			local side = Side(m.e)
			if side then
				local labels = {}
				for i, item in ipairs(m.e.items) do labels[i] = item.text end
				side = max(side, UI.SegmentedNeeds(labels))
			end
			m.side, m.sideAt = side or false, face
		end
		return m.side or S.PICK
	end
	return WIDE[m.kind]
end

-- The width left for a row's text.
local function TextWidth(m)
	local control = ControlWidth(m)
	return drawing.listW - S.PAD * 2 - (control and (control + S.ROOM) or 0) - (m.e.sub and S.SUB or 0)
end

-- Sets m.h, a row's height, and m.lines, the lines of its description. Kept until the width, font or text changes.
local function Height(m)
	local e, kind = m.e, m.kind
	if m.says then
		local now = m.says() or ""
		if now ~= m.desc then m.desc, m.hw = now, nil end
	end
	if m.hw == drawing.listW and m.hf == face and not (kind == "custom" and type(e.height) == "function") then return m.h end
	m.hw, m.hf = drawing.listW, face
	if kind == "section" then
		m.h = S.SECTION
	elseif kind == "custom" then
		local tall = e.height
		if type(tall) == "function" then tall = tall(drawing.listW - S.PAD * 2) end
		m.h = (tall or 60) + S.NOTE + (e.label and 22 or 0)
	elseif kind == "note" then
		drawing.measure:SetWidth(drawing.listW - S.PAD * 2)
		drawing.measure:SetText(m.desc or "")
		m.h = max(S.SAYS, drawing.measure:GetStringHeight() or S.SAYS) + S.NOTE * 2
	elseif m.desc and m.desc ~= "" then
		-- The number of lines is estimated from the number of letters. Only a text close to a line's end is measured,
		-- because measuring all of them is slow.
		local wide, guess = TextWidth(m), #m.desc * S.LETTER
		local lines = ceil(guess / S.SURE / wide)
		if lines ~= ceil(guess * S.SURE / wide) then
			if m.saysOf ~= m.desc or m.saysAt ~= wide then
				drawing.measure:SetWidth(wide)
				drawing.measure:SetText(m.desc)
				m.saysLines, m.saysOf, m.saysAt = max(1, drawing.measure:GetNumLines() or 1), m.desc, wide
			end
			lines = m.saysLines
		end
		m.lines = lines
		m.h = S.ROW + lines * S.SAYS
	else
		m.h = S.ROW
	end
	return m.h
end

-- Rows -----------------------------------------------------------------

local function Enabled(m)
	local enabled = m.e.enabled
	if not enabled then return true end
	local on, why = enabled()
	return on and true or false, not on and why or nil
end

-- The position of the last space in `text` at or before `at`, and after `from`. nil if there is none.
local function SpaceBefore(text, at, from)
	for i = at, from + 1, -1 do
		if text:byte(i) == 32 then return i end
	end
end

local function Fits(text, from, to, wide)
	drawing.measure:SetText(text:sub(from, to))
	return (drawing.measure:GetUnboundedStringWidth() or 0) <= wide
end

-- Wraps a row's description at `wide`. Returns the text with line breaks, and where each line after the first starts in
-- the original. Used to highlight found words, which needs the line each word is on.
local function Wrapped(m, wide)
	local text = m.desc
	if m.wrapOf == text and m.wrapAt == wide then return m.wrapped, m.starts end
	local starts = m.starts or {}
	wipe(starts)
	drawing.measure:SetWidth(0)
	local from, last = 1, #text
	local reach = max(8, floor(wide / S.LETTER))   -- about how many letters fit in a line
	while not Fits(text, from, last, wide) do
		-- Guesses the space where the line ends, then moves to the last one that fits.
		local stop = SpaceBefore(text, min(last, from + reach), from) or text:find(" ", from + reach, true)
		if not stop then break end
		if Fits(text, from, stop - 1, wide) then
			while true do
				local after = text:find(" ", stop + 1, true)
				if not after or not Fits(text, from, after - 1, wide) then break end
				stop = after
			end
		else
			-- A word wider than the line gets a line for itself.
			while true do
				local before = SpaceBefore(text, stop - 1, from)
				if not before then break end
				stop = before
				if Fits(text, from, stop - 1, wide) then break end
			end
		end
		starts[#starts + 1] = stop + 1
		from = stop + 1
	end
	local parts, at = drawing.parts, 1
	wipe(parts)
	for i = 1, #starts do
		parts[i] = text:sub(at, starts[i] - 2)
		at = starts[i]
	end
	parts[#starts + 1] = text:sub(at)
	m.wrapped, m.starts, m.wrapOf, m.wrapAt = table.concat(parts, "\n"), starts, text, wide
	return m.wrapped, starts
end

-- Sets a row's texts, and highlights the found words during a search. Does nothing if nothing changed since the last call
-- (row.told).
local function Tell(row)
	local m = row.m
	local label, desc = m.label, m.desc or ""
	local finding = Searching() and model.index:Score(m) ~= nil
	local wide = TextWidth(m)
	-- After a font change the control may need another width.
	if row.face ~= face then
		row.face = face
		row.told = nil
		if m.kind == "slider" then
			row.control:SetSays(Column(m))
		elseif m.kind == "choice" and Side(m.e) then
			row.control:SetLeast(ControlWidth(m))
		end
	end
	local text
	if row.where then
		local says = m.e.says
		text = Searching() and m.under and m.under.label or says and says() or ""
	end
	local query = finding and drawing.query or false
	local told = row.told
	if told and told.label == label and told.desc == desc and told.wide == wide and told.where == text
		and told.query == query and told.index == model.index and told.lines == m.lines
		and (not finding or told.m == m) then
		return
	end
	if not told then
		told = {}
		row.told = told
	end
	told.label, told.desc, told.wide, told.where, told.query, told.index = label, desc, wide, text, query, model.index
	told.lines, told.m = m.lines, m
	local held = 0
	if row.where then
		row.where:SetText(text)
		if row.cut then
			row.where:SetWidth(0)
			row.cut = nil
		end
		if text ~= "" then held = row.where:GetUnboundedStringWidth() or 0 end
	end
	-- The label only gets a width if it's too long. With a width equal to its measured one, pixel rounding can cut its
	-- last letter to "...".
	local line = wide
	row.label:SetWidth(0)
	row.label:SetText(label)
	local need = row.label:GetUnboundedStringWidth() or 0
	local space = max(min(need, 40), line - (held > 0 and held + 8 or 0))
	if need > space then row.label:SetWidth(space) end
	if held > 0 then
		local left = line - min(need, space) - 8
		if held > left then
			row.where:SetWidth(max(1, left))
			row.cut = true
		end
	end
	row.marks:Set(label, finding and model.index:Ranges(m, 1, drawing.ranges, true) or nil)
	if not row.desc then return end
	row.desc:SetWidth(wide)
	local found = finding and model.index:Ranges(m, 4, drawing.ranges, true) or nil
	if found and #found > 0 and m.kind ~= "note" then
		-- If the wrapping here differs from the row's measured lines, badges could be in the wrong place. `false` makes
		-- Set only color the words.
		local text, starts = Wrapped(m, wide)
		if #starts + 1 == m.lines then
			row.says:Set(text, found, starts)
		else
			row.says:Set(desc, found, false)
		end
	else
		row.says:Set(desc, nil)
	end
end

-- What a row's control currently shows, to see whether it has to be updated. ALWAYS: can't be compared, always update.
local ALWAYS = {}
local Showing
local function Holds(m)
	local kind, e = m.kind, m.e
	if kind == "choice" then
		if type(e.items) == "function" then return ALWAYS end
		return Showing(m)
	elseif kind == "action" then
		local word = e.button
		return type(word) == "function" and (word() or "") or false
	elseif kind == "custom" then
		return ALWAYS
	elseif KEPT[kind] then
		return Settings.Get(m)
	end
	return false
end

local EnsureBack
-- Updates a row's control, its dot, its reset button and whether it's dimmed, if any of them changed.
local function Fresh(row)
	local m = row.m
	local on, why = Enabled(m)
	row.off, row.why = not on, why
	local v1, v2, v3 = Holds(m)
	local changed = row.dot ~= nil and Settings.Changed(m) or false
	local back = row.marked and on and changed or false
	if row.shows and v1 ~= ALWAYS and row.v1 == v1 and row.v2 == v2 and row.v3 == v3 and row.on == on
		and row.changed == changed and row.lit == back and row.inked == room.inked then return end
	row.shows, row.v1, row.v2, row.v3, row.on, row.changed, row.lit, row.inked = true, v1, v2, v3, on, changed, back, room.inked
	if row.control and row.control.Refresh then row.control:Refresh() end
	if row.piece and row.piece.Refresh then
		if row.freshBuilt then
			row.freshBuilt = nil
		else
			row.piece:Refresh()
		end
	end
	row.label:SetAlpha(on and 1 or 0.45)
	if row.dot then row.dot:SetShown(changed) end
	if back then
		EnsureBack(row):Show()
	elseif row.back then
		row.back:Hide()
	end
end

local function Base(m)
	local row = CreateFrame("Button", nil, drawing.list.view)
	row:SetSize(drawing.listW, m.h)
	row:Hide()
	row.m, row.item = m, m
	row.sub = m.e.sub and true or false
	row.light = UI.RowLight(row, { right = S.BAR - S.BACK })
	row.label = UI.Text(row, "", UI.TYPE.label)
	row.label:SetPoint("TOPLEFT", S.PAD + (row.sub and S.SUB or 0), -6)
	row.label:SetWordWrap(false)
	row.marks = UI.Marks(row.label)
	row.Tell, row.Fresh = Tell, Fresh
	return row
end

local function Says(row)
	row.desc = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
	row.desc:SetWordWrap(true)
	row.says = UI.Marks(row.desc)
	row.where = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.where:SetPoint("LEFT", row.label, "RIGHT", 8, -1)
	row.where:SetWordWrap(false)
end

-- A setting that differs from its default has a dot at the left and a reset button at the right (made by EnsureBack when
-- first needed).
local function BackEnter(self)
	Theme.Tint(self.glyph, C.head)
	UI.Tip(self, "Back to default")
end
local function BackLeave(self)
	Theme.Tint(self.glyph, C.dim)
	UI.TipHide(self)
end
local function BackClick(self)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	Settings.Reset(self:GetParent().m)
end
local function ToggleRowClick(self)
	if not self.off then self.control:Click() end
end

function EnsureBack(row)
	if row.back then return row.back end
	local back = CreateFrame("Button", nil, row)
	back:SetSize(16, 16)
	back:SetPoint("CENTER", row, "RIGHT", (S.BAR - S.BACK - S.PAD) / 2, 0)
	back.glyph = back:CreateTexture(nil, "ARTWORK")
	back.glyph:SetPoint("CENTER")
	UI.GlyphArt(back.glyph, "reset")
	back.glyph:SetSize(12, 12)
	Theme.Tint(back.glyph, C.dim)
	back:SetScript("OnEnter", BackEnter)
	back:SetScript("OnLeave", BackLeave)
	back:SetScript("OnClick", BackClick)
	back:Hide()
	row.back = back
	return back
end

local function Marks(row)
	row.dot = row:CreateTexture(nil, "ARTWORK")
	UI.Mipped(row.dot, Shy.Skin.GLYPH.dot)
	row.dot:SetSize(6, 6)
	row.dot:SetPoint("CENTER", row, "TOPLEFT", 6, -13)
	Theme.Tint(row.dot, Theme.Accent)
	row.dot:Hide()
	row.marked = true
end

-- Make[kind](m) creates a row. Rows are reused for other entries of the same kind (Pool), so callbacks read row.m, not m.
local Make = {}

function Make.toggle(m)
	local row = Base(m)
	Says(row)
	Marks(row)
	local enabled = function() return Enabled(row.m) end
	row.control = UI.Switch(row, m.label, function() return Settings.Get(row.m) and true or false end,
		function(value) Settings.Set(row.m, value) end, { enabled = enabled })
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	row:SetScript("OnClick", ToggleRowClick)
	return row
end

function Make.slider(m)
	local row = Base(m)
	Says(row)
	Marks(row)
	local e = m.e
	local opts = {
		width = ControlWidth(m),
		says = Column(m),
		bare = true,
		wheel = false,
		format = function(v)
			local fmt = row.m.e.format
			return fmt and fmt(v) or tostring(v)
		end,
		enabled = function() return Enabled(row.m) end,
	}
	local get, set = function() return Settings.Get(row.m) or row.m.e.min end, function(value) Settings.Set(row.m, value) end
	if e.settle then
		get = function() return row.held or Settings.Get(row.m) or row.m.e.min end
		set = function(value) row.held = value end
		opts.settle = function(value)
			row.held = nil
			Settings.Set(row.m, value)
		end
	end
	row.control = UI.Slider(row, "", e.min, e.max, e.step or 1, get, set, opts)
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	if room.sliderRange == nil then room.sliderRange = row.control.SetRange ~= nil end
	return row
end

local function Items(e)
	local items = e.items
	if type(items) == "function" then items = items() end
	return items or {}
end

-- The value of the choice to mark (see `shows` in the header).
function Showing(m)
	local value = Settings.Get(m)
	if m.e.shows then return m.e.shows(value) end
	return value
end

function Make.choice(m)
	local row = Base(m)
	Says(row)
	Marks(row)
	local e = m.e
	local items = Items(e)
	local enabled = function() return Enabled(row.m) end
	local side = Side(e)
	if side then
		row.seg, row.segItems = true, items
		local labels = {}
		for i, item in ipairs(items) do labels[i] = item.text end
		local wide = ControlWidth(m)
		row.segWide = wide
		row.control = UI.Segmented(row, labels, function()
			local now = Showing(row.m)
			for i, item in ipairs(row.segItems) do
				if item.value == now then return i end
			end
			return false
		end, function(i)
			if Enabled(row.m) then Settings.Set(row.m, row.segItems[i].value) end
		end, { width = wide, height = 22 })
		local read = row.control.Refresh
		function row.control:Refresh()
			read(self)
			self:SetAlpha(Enabled(row.m) and 1 or 0.4)
		end
	else
		row.control = UI.Dropdown(row, nil, items, function() return Showing(row.m) end, function(value) Settings.Set(row.m, value) end,
			{ width = S.PICK, enabled = enabled })
		local read, listing = row.control.Refresh, false
		function row.control:Refresh()
			local cur = row.m.e
			if type(cur.items) == "function" then
				if listing or UI.MenuOwner() == self.button then return read(self) end
				listing = true
				self:SetItems(Items(cur))
				listing = false
			else
				read(self)
			end
		end
	end
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	return row
end

function Make.color(m)
	local row = Base(m)
	Says(row)
	Marks(row)
	row.control = UI.ColorSwatch(row, "", function()
		local r, g, b = Settings.Get(row.m)
		return r or 1, g or 1, b or 1
	end, function(r, g, b) Settings.Set(row.m, r, g, b) end, { enabled = function() return Enabled(row.m) end })
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	return row
end

function Make.text(m)
	local row = Base(m)
	Says(row)
	Marks(row)
	local e = m.e
	row.control = UI.Input(row, nil, function() return Settings.Get(row.m) or "" end, function(value) Settings.Set(row.m, value) end,
		{ width = S.PICK, maxLetters = e.maxLetters, enabled = function() return Enabled(row.m) end,
			placeholder = function() return row.m.e.placeholder or "" end })
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	return row
end

function Make.action(m)
	local row = Base(m)
	Says(row)
	local e = m.e
	local function Run()
		row.m.e.run(row.control)
		Settings.Refresh()
	end
	local word = e.button or "Go"
	local says = type(word) == "function" and word or nil
	row.control = UI.Button(row, says and (says() or "") or word, S.BUTTON, e.confirm and function() end or Run)
	if e.confirm then UI.Twice(row.control, Run) end
	if e.secure and Shy.GameClick then
		Shy.GameClick.Dress(row.control, function()
			local what = row.m.e.secure
			if type(what) == "function" then what = what() end
			return Enabled(row.m) and what or nil
		end, { open = e.open })
	end
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	function row.control:Refresh()
		local cur = row.m
		local label = cur.e.button or "Go"
		self:SetUsable(Enabled(cur))
		self:SetLabel(type(label) == "function" and (label() or "") or label)
	end
	return row
end

function Make.door(m)
	local row = Base(m)
	Says(row)
	row.control = UI.Button(row, "Open", S.BUTTON, function()
		local door = row.m.e.door
		if door.head then Hub.OpenAt(door.room, door.head) else Hub.Open(door.room) end
	end)
	row.control:SetPoint("RIGHT", -S.PAD, 0)
	return row
end

function Make.command(m)
	local row = Base(m)
	Says(row)
	UI.Ink(row.label, C.alert)
	return row
end

function Make.note(m)
	local row = Base(m)
	row.label:Hide()
	row.desc = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.desc:SetPoint("TOPLEFT", S.PAD, -S.NOTE)
	row.desc:SetWordWrap(true)
	row.says = UI.Marks(row.desc)
	row.alert = m.e.alert and true or false
	if row.alert then UI.Ink(row.desc, C.alert) end
	row.light = nil
	return row
end

-- `step` for an entry's build: yields when this frame's time is used up. Piece resumes it on the next frame.
local stepping
local function Step()
	if stepping and debugprofilestop() > stepping.due and coroutine.running() == stepping.co then coroutine.yield() end
end
function Make.custom(m)
	local row = Base(m)
	local e = m.e
	local wide = drawing.listW - S.PAD * 2
	row.label:SetShown(e.label ~= nil)
	row.piece = e.build(row, wide, Step)
	row.piece:SetPoint("TOPLEFT", S.PAD, -(e.label and 26 or 4))
	row.light = nil
	row.freshBuilt = true
	function row:Wide(to)
		if self.piece.Fit then self.piece:Fit(to - S.PAD * 2) end
	end
	return row
end

function Make.section(m)
	local row = CreateFrame("Frame", nil, drawing.list.view)
	row:SetSize(drawing.listW, S.SECTION)
	row:Hide()
	row.m = m
	row.caption = Hub.Caption(row, drawing.listW - S.PAD * 2, m.label)
	row.caption:SetPoint("BOTTOMLEFT", S.PAD, 5)
	function row:Tell() end
	function row:Fresh() end
	function row:Wide(wide) self.caption:SetWidth(wide - S.PAD * 2) end
	return row
end

-- An addon's heading: icon, title, tagline, and the buttons Open and Defaults. During a search, the number of results
-- instead of the buttons.
local function Head(item)
	local row = CreateFrame("Frame", nil, room.list.view)
	row:SetSize(room.listW, S.HEAD)
	row:Hide()
	row.item, row.group = item, item.group
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(22, 22)
	row.icon:SetPoint("TOPLEFT", S.PAD - 2, -13)
	row.title = UI.TitleText(row, "", UI.TYPE.lead)
	row.title:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	local stub = row:CreateTexture(nil, "ARTWORK")
	stub:SetSize(36, 2)
	stub:SetPoint("BOTTOMLEFT", S.PAD - 2, 7)
	stub:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(stub, Theme.Accent)
	local rule = row:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", stub, "RIGHT", 0, 0)
	rule:SetPoint("RIGHT", row, "RIGHT", -S.PAD, 0)
	rule:SetPoint("TOP", stub, "TOP", 0, 0)
	row.found = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.found:SetPoint("RIGHT", row, "TOPRIGHT", -S.PAD, -24)
	row.line = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.line:SetPoint("LEFT", row.title, "RIGHT", 10, -1)
	row.line:SetPoint("RIGHT", row.found, "LEFT", -10, 0)
	row.line:SetWordWrap(false)
	local function EnsureButtons(self, group)
		if group.plain then return nil end
		if group.door then
			if not self.go then
				self.go = UI.Button(self, "Open", 64, function() Hub.Open(self.group.room) end)
				self.go:SetHeight(22)
				self.go:SetPoint("RIGHT", self, "TOPRIGHT", -S.PAD, -24)
			end
			return self.go
		end
		if not self.defaults then
			self.defaults = UI.Button(self, "Defaults", 78, function() end)
			self.defaults:SetHeight(22)
			self.defaults:SetPoint("RIGHT", self, "TOPRIGHT", -S.PAD, -24)
			UI.Twice(self.defaults, function() Settings.Defaults(self.group) end)
			UI.Help(self.defaults, "Defaults", function()
				return "Puts every " .. self.group.title .. " setting back to its default."
			end)
		end
		if group.addon and group.addon.OpenWindow then
			if not self.open then
				self.open = UI.Button(self, "Open", 64, function()
					Hub.Close()
					self.group.addon:OpenWindow()
				end)
				self.open:SetHeight(22)
				self.open:SetPoint("RIGHT", self.defaults, "LEFT", -6, 0)
			end
			return self.open
		end
		return self.defaults
	end
	function row:Tell()
		local group = self.group
		local finding = Searching()
		local buttons = group.door or not finding
		local last = buttons and EnsureButtons(self, group) or nil
		local go = self.go ~= nil and group.door and (group.doors or 0) == 0 or false
		local showDefaults = self.defaults ~= nil and not group.plain and not group.door and not finding or false
		local showOpen = self.open ~= nil and showDefaults and group.addon ~= nil and group.addon.OpenWindow ~= nil or false
		local found = finding and not group.door and group.found or false
		local off = group.addon ~= nil and not group.door and not group.plain and Shy.Asleep(group.addon)
		local switched = self.toldGroup ~= group
		if not switched and self.finding == finding and self.going == go and self.counted == found and self.off == off
			and self.showDefaults == showDefaults and self.showOpen == showOpen then return end
		self.toldGroup, self.finding, self.going, self.counted = group, finding, go, found
		self.showDefaults, self.showOpen = showDefaults, showOpen
		if switched then
			Theme.Icon(self.icon, group.mark)
			self.title:SetText(group.title)
		end
		if self.defaults then self.defaults:SetShown(showDefaults) end
		if self.open then self.open:SetShown(showOpen) end
		if self.go then self.go:SetShown(go) end
		if switched or self.off ~= off then
			self.off = off
			self.line:SetText(off and "Off now. Turn it on under Features." or (group.tagline or ""))
			UI.Ink(self.line, off and C.alert or C.dim)
		end
		self.found:SetShown(found ~= false)
		self.found:SetText(found and (found == 1 and "1 found" or (found .. " found")) or "")
		local ends = (buttons and (not group.door or go) and last) or self.found
		if self.ends ~= ends then
			self.ends = ends
			self.line:SetPoint("RIGHT", ends, "LEFT", -10, 0)
		end
	end
	function row:Fresh() end
	return row
end

-- Builds the row of a `build` entry in a coroutine, which can take several frames (Step). Returns nil until it's done,
-- then the row and the width it was built for. If build fails, the error is reported and the row only has its label.
local function Piece(item, deadline)
	local job = item.making
	if not job then
		job = { co = coroutine.create(Make.custom), wide = room.listW }
		item.making = job
	end
	-- S.STEP ms per frame in total, even if the list is placed several times in that frame.
	local now = GetTime()
	if job.at ~= now then
		local cap = debugprofilestop() + S.STEP
		job.at, job.due = now, deadline and min(deadline, cap) or cap
	elseif debugprofilestop() > job.due then
		return nil
	end
	local was = stepping
	stepping = job
	local ok, row = coroutine.resume(job.co, item)
	stepping = was
	if ok and coroutine.status(job.co) ~= "dead" then return nil end
	item.making = nil
	if not ok then
		geterrorhandler()(row)
		row = Base(item)
		row.light = nil
	end
	return row, job.wide
end

local Pool = {}

-- Rows with the same key can be reused for each other. nil: this row can't be reused.
function Pool.Key(item)
	if item.isHead then return "head" end
	local kind, e = item.kind, item.e
	if kind == "custom" then return nil end
	if kind == "action" then
		if e.secure then return nil end
		return e.confirm and "action:confirm" or "action"
	end
	if kind == "choice" then return Side(e) and ("seg:" .. #e.items) or "drop" end
	if kind == "slider" then
		if room.sliderRange then return e.settle and "slider:s" or "slider" end
		return "slider:" .. e.min .. ":" .. e.max .. ":" .. (e.step or 1) .. (e.settle and ":s" or "")
	end
	return kind
end

function Pool.Release(row)
	if room.lit == row then
		if row.light then row.light:Set(false, false) end
		UI.TipHide(row)
		room.lit = nil
	end
	local key = row.poolKey
	if not key then return end
	-- Kept while its menu is open or a button asks "Sure?".
	if key == "drop" and UI.MenuOwner() == row.control.button then return end
	if key == "action:confirm" and row.control.text:GetText() == "Sure?" then return end
	if key == "head" and row.defaults and row.defaults.text:GetText() == "Sure?" then return end
	if row.item and row.item.row == row then row.item.row = nil end
	row.item, row.m, row.group, row.held = nil, nil, nil, nil
	local bucket = room.pool[key]
	if not bucket then
		bucket = {}
		room.pool[key] = bucket
	end
	bucket[#bucket + 1] = row
end

function Pool.Rebind(row, item)
	row.item, row.epoch, row.shows = item, nil, nil
	if item.isHead then
		row.group = item.group
		return
	end
	row.m = item
	local kind = item.kind
	if kind == "section" then
		row.caption.words:SetText(item.label:upper())
		return
	end
	local sub = item.e.sub and true or false
	if row.sub ~= sub then
		row.sub = sub
		row.label:SetPoint("TOPLEFT", S.PAD + (sub and S.SUB or 0), -6)
	end
	if kind == "slider" then
		row.held = nil
		if row.control.SetRange then row.control:SetRange(item.e.min, item.e.max, item.e.step or 1) end
		row.control:SetSays(Column(item))
		row.face = face
	elseif kind == "choice" then
		if row.seg then
			local items = Items(item.e)
			row.segItems = items
			for i = 1, #items do row.control.buttons[i].text:SetText(items[i].text) end
			local wide = ControlWidth(item)
			if row.segWide == wide then row.control:SetLeast(wide + 1) end
			row.control:SetLeast(wide)
			row.segWide = wide
			row.face = face
		elseif type(item.e.items) ~= "function" then
			row.control:SetItems(Items(item.e))
		end
	elseif kind == "text" then
		row.control.box:SetMaxLetters(item.e.maxLetters or 200)
	elseif kind == "note" then
		local alert = item.e.alert and true or false
		if row.alert ~= alert then
			row.alert = alert
			UI.Ink(row.desc, alert and C.alert or C.dim)
		end
	end
end

-- The `draw` of UI.List: returns the row of an item, updated, and whether it was newly made. nil if it isn't ready. may:
-- false when no new frame may be created now. deadline: debugprofilestop() time to be done by, or nil.
local function Draw(item, may, deadline)
	local row, made = item.row, false
	if not row then
		local key = Pool.Key(item)
		local bucket = key and room.pool[key]
		if bucket and #bucket > 0 then
			row = bucket[#bucket]
			bucket[#bucket] = nil
			Pool.Rebind(row, item)
			item.row = row
		else
			if not may then return nil end
			local wide = room.listW
			if item.isHead then
				row = Head(item)
			elseif item.kind == "custom" then
				row, wide = Piece(item, deadline)
				if not row then return nil end
			else
				row = Make[item.kind](item)
				if item.kind == "slider" then key = Pool.Key(item) end
			end
			row.poolKey = key
			row.item = item
			item.row = row
			row.wide = wide
			made = true
		end
	end
	if row.wide ~= room.listW then
		row.wide = room.listW
		row:SetWidth(room.listW)
		if row.Wide then row:Wide(room.listW) end
		row.epoch = nil
	end
	if row.epoch ~= room.epoch then
		row.epoch = room.epoch
		if item.h and row.tall ~= item.h then
			row.tall = item.h
			row:SetHeight(item.h)
		end
		row:Tell()
		row:Fresh()
	end
	return row, made
end

-- The `over` of UI.List: highlights the row under the mouse (item nil: none). A disabled row shows its reason.
local function Over(item)
	local was = room.lit
	if was then
		if was.light then was.light:Set(false, false) end
		UI.TipHide(was)
	end
	local row = item and item.e and item.row or nil
	room.lit = row
	if not row then return end
	if row.light then row.light:Set(true, false) end
	local m = row.m
	if row.why then
		UI.Tip(row, m.label ~= "" and m.label or nil, row.why, { at = UI.Beside(room.window or row, row) })
	end
end

-- The items of the list -------------------------------------------------

-- All addons with their shown settings. cut: may pause between entries (Shy.HubTurn). Then it returns nil if another Fill
-- ran during a pause.
local function Browse(cut)
	local items, n, count, epoch = room.items, 0, 0, room.epoch
	for _, group in ipairs(model.groups) do
		group.found = 0
		if group.door then
			for _, m in ipairs(group.entries) do
				if KEPT[m.kind] and Settings.Shown(m) then count = count + 1 end
			end
		else
			local first, any, caption = n, false, nil
			n = n + 1
			items[n] = group.head
			for _, m in ipairs(group.entries) do
				if cut then
					Shy.HubTurn()
					if room.epoch ~= epoch then return nil end
				end
				if m.kind == "section" then
					caption = Settings.Shown(m) and m or nil
				elseif Settings.Shown(m) then
					if KEPT[m.kind] then count = count + 1 end
					if caption then
						Height(caption)
						n = n + 1
						items[n], caption = caption, nil
					end
					Height(m)
					n = n + 1
					items[n], any = m, true
				end
			end
			if any then
				n = n + 1
				items[n] = group.tail
			else
				n = first
			end
			group.shown = any
		end
	end
	for i = #items, n + 1, -1 do items[i] = nil end
	model.count, model.countedAt = count, room.epoch
	return items
end

-- The search results grouped by addon, best addon first. Also returns how many were found.
local function Results()
	local items, order = room.items, room.order
	local from = debugprofilestop()
	Index()
	local hits, count = model.index:Find(room.query)
	Shy.Clock("settings: looked for"):Lap(debugprofilestop() - from)
	for _, group in ipairs(model.groups) do group.found, group.shown, group.doors = 0, false, 0 end
	for i = #order, 1, -1 do order[i] = nil end
	local total = 0
	for i = 1, count do
		local m = hits[i]
		if Settings.Shown(m) then
			local group = m.group
			if group.found == 0 then order[#order + 1] = group end
			group.found = group.found + 1
			group.hits[group.found] = m
			if m.kind == "door" then group.doors = group.doors + 1 end
			total = total + 1
		end
	end
	local n = 0
	for _, group in ipairs(order) do
		group.shown = true
		n = n + 1
		items[n] = group.head
		for i = 1, group.found do
			local m = group.hits[i]
			Height(m)
			n = n + 1
			items[n] = m
		end
		for i = #group.hits, group.found + 1, -1 do group.hits[i] = nil end
		n = n + 1
		items[n] = group.tail
	end
	for i = #items, n + 1, -1 do items[i] = nil end
	return items, total
end

-- The addon column ----------------------------------------------------------

local function NavLine(parent)
	local line = CreateFrame("Button", nil, parent)
	line:SetHeight(S.LINE)
	line.lift = line:CreateTexture(nil, "BACKGROUND")
	line.lift:SetAllPoints()
	Theme.Paint(line.lift, C.row, 0.5)
	line.lift:Hide()
	line.icon = line:CreateTexture(nil, "ARTWORK")
	line.icon:SetSize(14, 14)
	line.icon:SetPoint("LEFT", 10, 0)
	line.name = UI.Text(line, "", UI.TYPE.body, false, C.dim)
	line.name:SetPoint("LEFT", 30, 0)
	line.name:SetWordWrap(false)
	line.count = UI.Text(line, "", UI.TYPE.small, false, C.dim)
	line.count:SetPoint("RIGHT", -8, 0)
	line:SetScript("OnEnter", function(self)
		self.over = true
		self:Paint()
	end)
	line:SetScript("OnLeave", function(self)
		self.over = false
		self:Paint()
	end)
	line:SetScript("OnClick", function(self)
		if not self.group.shown then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		room.list:Go(self.group.head.y or 0)
	end)
	function line:Paint()
		local group = self.group
		local on, there = room.at == group, group.shown and true or false
		local lit = (self.over and there) or false
		local count = Searching() and group.found or 0
		if self.painted == group and self.on == on and self.there == there and self.lit == lit and self.counted == count
			and self.inked == room.inked then return end
		self.painted, self.on, self.there, self.lit, self.counted, self.inked = group, on, there, lit, count, room.inked
		self.lift:SetShown(lit)
		UI.Ink(self.name, on and C.head or lit and C.text or C.dim)
		self:SetAlpha(there and 1 or 0.35)
		self.count:SetText(count > 0 and tostring(count) or "")
	end
	return line
end

-- Fills the addon column. cut: may pause after a new line (Shy.HubTurn).
local function Nav(cut)
	Model()
	if room.navOf == model.groups then return end
	local groups = model.groups
	local nav = room.nav
	local content = nav.content
	local lines, captions, y, l, c = room.lines, room.captions, 0, 0, 0
	local category = false
	for _, group in ipairs(groups) do
		if not group.door then
			if group.category ~= category and group.category then
				c = c + 1
				local caption = captions[c]
				local madeCaption = false
				if not caption then
					caption = UI.Text(content, "", UI.TYPE.small, true, C.dim)
					captions[c] = caption
					madeCaption = true
				end
				caption:SetText(group.category:upper())
				caption:ClearAllPoints()
				caption:SetPoint("BOTTOMLEFT", content, "TOPLEFT", 10, -(y + S.CAP) + 5)
				caption:Show()
				y = y + S.CAP
				if cut and madeCaption then Shy.HubTurn() end
			end
			category = group.category
			l = l + 1
			local line = lines[l]
			local madeLine = false
			if not line then
				line = NavLine(content)
				lines[l] = line
				madeLine = true
			end
			line.group, group.line, group.lineY = group, line, y
			Theme.Icon(line.icon, group.mark)
			line.name:SetText(group.title)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", 0, -y)
			line:SetPoint("RIGHT", content, "RIGHT", 0, 0)
			line:Show()
			y = y + S.LINE
			if cut and madeLine then Shy.HubTurn() end
		end
	end
	room.navOf = groups
	room.navN = l
	for i = l + 1, #lines do lines[i]:Hide() end
	for i = c + 1, #captions do captions[i]:Hide() end
	content:SetHeight(max(1, y + 8))
	nav:Update()
end

-- OnUpdate that moves the column's marker to the current addon.
local Glide = Shy.Clocked("settings: the addon's mark glides", function(self, elapsed)
	local mark = room.mark
	local gap = mark.goal - mark.at
	if abs(gap) < 0.5 then
		mark.at = mark.goal
		self:SetScript("OnUpdate", nil)
	else
		mark.at = mark.at + gap * min(1, elapsed * S.EASE)
	end
	mark:SetPoint("TOPLEFT", 0, -(mark.at + 4))
end)

-- The `onPlace` of UI.List: marks the addon at the top of the visible part. offset: how far the list is scrolled.
local function Spy(offset)
	local item = room.list:ItemAt(offset + 4)
	local at = item and item.group or nil
	if at == room.at then return end
	local was = room.at
	room.at = at
	if at then room.jump:SetLabel(at.title) end
	if was and was.line then was.line:Paint() end
	local mark = room.mark
	if not (at and at.line) then
		mark:Hide()
		return
	end
	at.line:Paint()
	mark.goal = at.lineY
	if not mark:IsShown() then
		mark.at = mark.goal
		mark:SetPoint("TOPLEFT", 0, -(mark.at + 4))
		mark:Show()
	else
		room.nav.content:SetScript("OnUpdate", Glide)
	end
	room.nav:Reveal(at.lineY, at.lineY + S.LINE)
end

-- Layout ----------------------------------------------------------------------

local function Write(words, text)
	if words.wrote == text then return end
	words.wrote = text
	words:SetText(text)
end

-- The text above the list. Empty in a narrow room, where the menu button is there.
local function Said()
	Write(room.said, room.tight and "" or Searching() and "Looking for \"" .. room.query .. "\"" or "Every setting, addon by addon")
end

-- Whether the items and their heights equal those of the last layout. room.flowed: items at i, their heights at -i.
local function Unmoved(items)
	local flowed = room.flowed
	if not flowed or flowed.n ~= #items then return false end
	for i = 1, #items do
		local item = items[i]
		if flowed[i] ~= item or flowed[-i] ~= item.h then return false end
	end
	return true
end
local function Flowed(items)
	local flowed = room.flowed or {}
	room.flowed = flowed
	for i = 1, #items do flowed[i], flowed[-i] = items[i], items[i].h end
	for i = #items + 1, flowed.n or 0 do flowed[i], flowed[-i] = nil, nil end
	flowed.n = #items
end

-- Updates the whole list. fresh: a new search, so it starts at the top and rows fade in. cut: may pause (Browse). Returns
-- false if another Fill ran during a pause. asked: the addon to scroll to.
local function Fill(fresh, cut, asked)
	Model()
	local epoch = room.epoch + 1
	room.epoch = epoch
	local items, total
	local searching = Searching()
	if searching then
		items, total = Results()
		Write(room.count, total == 0 and "" or total == 1 and "1 found" or (total .. " found"))
		if total == 0 then Write(room.empty, "Nothing found for \"" .. room.query .. "\". Try another word.") end
	else
		items = Browse(cut)
		if not items then return false end
		if room.asked then
			asked, room.asked = room.asked, nil
		end
		Write(room.count, Settings.Count() .. " settings")
	end
	Said()
	local empty = searching and total == 0 or false
	if room.emptied ~= empty then
		room.emptied = empty
		room.empty:SetShown(empty)
	end
	local undo = Step() ~= nil
	if room.undone ~= undo then
		room.undone = undo
		room.undo:SetShown(undo)
	end
	local targetY
	if asked then
		local group = model.byKey[asked.suffix]
		if group and group.shown then
			local y = 0
			for i = 1, #items do
				local it = items[i]
				if it == group.head then
					targetY = y
					break
				end
				y = y + (it.h or 0)
			end
		end
	end
	if cut then
		Shy.HubTurn()
		if room.epoch ~= epoch then return false end
	end
	if fresh or not Unmoved(items) then
		Flowed(items)
		room.at = nil
		room.mark:Hide()
		if targetY then
			room.list.at = targetY
			room.list.scroll:SetVerticalScroll(targetY)
		elseif fresh then
			room.list.at = 0
			room.list.scroll:SetVerticalScroll(0)
		end
		room.list:SetItems(items, fresh)
		if targetY and room.list.scroll:At() ~= room.list.at then
			room.list.scroll:SetVerticalScroll(room.list.at)
			room.list.scroll:Update()
		end
	elseif targetY then
		room.list:Go(targetY, true)
	else
		room.list:Place()
	end
	for i = 1, room.navN or 0 do room.lines[i]:Paint() end
end

-- Switches between the addon column and, in a narrow room, the menu button.
local function Tight(on)
	if room.tight == on then return end
	room.tight = on
	room.nav:SetShown(not on)
	room.rule:SetShown(not on)
	room.jump:SetShown(on)
	room.said:SetPoint("LEFT", room.host, "TOPLEFT", on and S.JUMP + 12 or 2, -S.FIELD / 2)
	room.list.scroll:SetPoint("TOPLEFT", on and 0 or S.NAV + S.GAP / 2 + 2, -S.TOP)
	Said()
end

-- The items of that button's menu.
local function Jumps()
	local list, category = {}, false
	for _, group in ipairs(model.groups) do
		if not group.door then
			if group.category ~= category and group.category then
				list[#list + 1] = { heading = group.category, section = true }
			end
			category = group.category
			local found = Searching() and group.found or 0
			list[#list + 1] = { text = group.title, on = room.at == group, disabled = not group.shown,
				detail = found > 0 and tostring(found) or nil,
				click = function() room.list:Go(group.head.y or 0) end }
		end
	end
	return list
end

local function Lay(wide, tall)
	local tight = wide < S.NARROW
	Tight(tight)
	local left = tight and 0 or S.NAV + S.GAP / 2 + 2
	local listW = wide - left - S.BAR
	local under = tall - S.TOP
	if room.wide == wide and room.tall == tall then return end
	local widened = room.listW ~= listW
	room.wide, room.tall, room.listW = wide, tall, listW
	room.host:SetSize(wide, tall)
	room.nav:SetSize(S.NAV, under)
	room.nav.content:SetWidth(S.NAV - S.BAR)
	room.nav:Update()
	room.list:Resize(listW + S.BAR, under)
	if widened and room.filled then
		local asked = room.asked
		room.asked = nil
		Fill(nil, nil, asked)
	end
end

-- Redraws when a CVar changes, but only while the room is visible.
local game = CreateFrame("Frame")
game:SetScript("OnEvent", function() Settings.Refresh() end)
local function Hears(on)
	if on then game:RegisterEvent("CVAR_UPDATE") else game:UnregisterEvent("CVAR_UPDATE") end
end

local function Create()
	local host = CreateFrame("Frame")
	room.host = host
	room.lines, room.captions = {}, {}
	room.said = UI.Text(host, "", UI.TYPE.body, false, C.dim)
	room.said:SetPoint("LEFT", host, "TOPLEFT", 2, -S.FIELD / 2)
	room.said:SetWordWrap(false)
	room.count = UI.Text(host, "", UI.TYPE.note, false, C.dim)
	room.count:SetPoint("RIGHT", host, "TOPRIGHT", -2, -S.FIELD / 2)
	room.undo = UI.Button(host, "Undo", 64, function() Settings.Undo() end)
	room.undo:SetHeight(22)
	room.undo:SetPoint("RIGHT", host, "TOPRIGHT", -S.COUNT, -S.FIELD / 2)
	room.undo:HookScript("OnEnter", function(self)
		local whose, label, was = Settings.Undoes()
		if whose then UI.Tip(self, "Undo", ("%s, %s: back to %s."):format(whose, label, was), { side = "TOP" }) end
	end)
	room.undo:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	room.undo:Hide()
	room.said:SetPoint("RIGHT", room.undo, "LEFT", -12, 0)

	room.nav = UI.ScrollArea(host, S.NAV, 300, { smooth = true })
	room.nav:SetPoint("TOPLEFT", 0, -S.TOP)
	local mark = room.nav.content:CreateTexture(nil, "ARTWORK")
	mark:SetSize(S.MARK, S.LINE - 8)
	mark:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(mark, Theme.Accent)
	mark:Hide()
	mark.at, mark.goal = 0, 0
	room.mark = mark
	local rule = host:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetWidth(1)
	rule:SetPoint("TOPLEFT", S.NAV + S.GAP / 2, -S.TOP)
	rule:SetPoint("BOTTOM", host, "BOTTOM", 0, 0)
	room.rule = rule
	room.jump = UI.MenuButton(host, { plate = true, drop = true, width = S.JUMP, height = S.FIELD - 2, items = Jumps })
	room.jump:SetPoint("LEFT", host, "TOPLEFT", 0, -S.FIELD / 2)
	room.jump:Hide()

	room.listW = 400
	room.list = UI.List(host, 400, 300, { draw = Draw, over = Over, onPlace = Spy, release = Pool.Release, bar = S.BACK })
	room.list.scroll:SetPoint("TOPLEFT", S.NAV + S.GAP / 2 + 2, -S.TOP)
	-- A gamepad starts at the list's first row, not at the addon column.
	UI.PadFirst(host, function() return UI.PadStart(room.list.scroll) end)
	room.empty = UI.Text(host, "", UI.TYPE.label, false, C.dim)
	room.empty:SetPoint("TOP", room.list.scroll, "TOP", 0, -60)
	room.empty:Hide()
	room.measure = UI.Text(host, "", UI.TYPE.note)
	room.measure:Hide()
	-- Freeing the search index is safe. It's rebuilt when the search field gets focus or at the next search.
	if Shy.Memory then Shy.Memory.Cache("settings: the search's words", function()
		if not model.index then return end
		model.index, model.indexed = Search.New(), 0
	end, function() return model.index and model.index:Size() or 0 end) end
	host:SetScript("OnShow", function() Hears(true) end)
	host:SetScript("OnHide", function() Hears(false) end)

end

-- OnUpdate that redraws the list once.
local Again = Shy.Clocked("settings: the list read again", function(self)
	self:SetScript("OnUpdate", nil)
	room.dirty = nil
	Fill()
end)

-- Redraws on the next frame, however often it's called before.
local function Redraw()
	if room.dirty or not (room.host and room.filled and room.host:IsVisible()) then return end
	room.dirty = true
	room.host:SetScript("OnUpdate", Again)
end

function Settings.Refresh()
	-- The short texts beside the window's rooms may depend on a setting.
	if Shy.HubBriefStale then Shy.HubBriefStale() end
	Redraw()
end

Shy:On("SHY_THEME", function()
	room.inked = (room.inked or 0) + 1   -- makes every line and row update its colors
	Redraw()
end)
Shy:On("SHY_FONT", function()
	face = face + 1
	room.inked = (room.inked or 0) + 1
	Redraw()
end)

Shy.HubSection("settings", function(page)
	page.scrollsItself = true
	local seat = CreateFrame("Frame", nil, page)
	seat:SetPoint("TOPLEFT")
	seat:SetSize(page.width, 1)
	if not room.host then Create() end
	local function Seat()
		local host = room.host
		if host:GetParent() ~= seat then
			host:SetParent(seat)
			host:ClearAllPoints()
			host:SetPoint("TOPLEFT")
		end
		room.window = ShyHubWindow
	end
	if page:IsShown() or not room.host:GetParent() then Seat() end
	function page:Fit(tall)
		Seat()
		Lay(page.width, tall)
	end
	return seat, function()
		room.filled = true
		room.search = ShyHubWindow and ShyHubWindow.find or nil
		Nav(true)
		Shy.HubTurn()
		local asked = room.asked
		room.asked = nil
		if asked and Searching() then
			room.query = ""
			if Hub.Unseek then Hub.Unseek() end
		end
		-- Spread over several frames, so opening the room doesn't freeze the game.
		Fill(nil, true, asked)
	end
end)

local brief = {}
Shy.HubBrief("settings", function()
	local count = Settings.Count()
	if count <= 0 then return nil end
	if brief.count ~= count then brief.count, brief.words = count, count .. " settings" end
	return brief.words
end)

function Settings.Open()
	Hub.Open("settings")
end

Shy:On("SHY_SETUP_SAVED", Redraw)

function Settings.Ask(addon)
	room.asked = addon
end

-- Clears a search, because the addon may not be in its results.
function Settings.Show(addon)
	if not (room.host and room.host:IsVisible()) then
		room.asked = addon
		Hub.Open("settings")
		return
	end
	if not (room.host and room.filled) or (not Searching() and room.list.n == 0) then
		room.asked = addon
		return
	end
	if Searching() then
		room.asked = addon
		Hub.Unseek()
		if not room.asked then return end
		room.asked = nil
	end
	local group = Model().byKey[addon.suffix]
	if group and group.head.y then room.list:Go(group.head.y, true) end
end

function Settings.Query(text)
	local query = strtrim(text or "")
	room.search = ShyHubWindow and ShyHubWindow.find or room.search
	if query == room.query then return end
	room.query = query
	if room.host and room.filled then
		local asked
		if query == "" and room.asked then asked, room.asked = room.asked, nil end
		Fill(true, nil, asked)
	end
end

function Settings.Find(words)
	Hub.Find(words)
end
