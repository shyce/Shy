-- Shy.Share: turns your setup into a code for another player, and applies a code. Also copies settings from another of
-- your profiles into the current one.
--
-- A setup has six subjects (S.SUBJECTS): look, places (positions), layout (the game's Edit Mode layout), console
-- (ShyDock's layout), parts (which addons are on) and settings. A code holds the chosen subjects, and only settings that
-- differ from their default. An addon lists in its NewAddon `share` which settings a code may carry. Anything not listed
-- is never sent. Don't list names, notes, prices, keys or macros.
--
-- The Edit Mode layout is sent as the game's export text, with the moment it switches on (Shy.Moments). Taking it adds
-- a new layout. S.Back deletes that layout and selects the previous one. It isn't sent while a ShyDock layout is used.
--
--   share = { settings = "size look", places = "x y", console = "...", look = "...",   setting names per subject
--             mine = "names keywords",        never sent. For a path inside a listed name, such as "threat.role".
--             range = { x = { -100, 100 } },  least and most, for a number without a slider in the settings
--             items = { page = { "buy", "sell" } } }   the allowed words, for a word without a choice row
-- A name includes everything saved under it. Keys of `range` and `items` can be paths ("rows.target.size") or a parent,
-- which then covers all its children. A number or word without any limit isn't sent, and typed text never is.
--
-- Codes come from strangers. S.Read checks length, nesting and number of values before it decodes the data. S.Plan then
-- accepts only listed settings, with the right type and within range. The rest is dropped and counted.
--
--   S.Pack(picks) -> pack             your current setup. picks: { [subject] = true }, where settings can also be
--                                     { [addon name] = true }. nil picks everything.
--   S.Code(pack) -> text              the code. It can be longer than S.LIMIT.code, and S.Read then refuses it.
--   S.Read(text) -> pack              or nil and the reason, a sentence for the player
--   S.Of(profile) -> pack             another profile's settings. nil for the current profile or an empty one.
--   S.Holds(pack) -> words            what a pack contains, as short texts for the copy page
--   S.LayoutSent() -> boolean         whether there is an Edit Mode layout to send
--   S.Plan(pack) -> plan              what taking it would change. Changes nothing. plan.who: who made it. plan.groups:
--                                     one per subject { key, title, none, n, lines, parts }. plan.n: all changes.
--                                     plan.problems: sentences. plan.dropped: how many values can't be used.
--   S.Take(plan, picks, name, rest)   applies a plan. A code goes into a new profile called `name`, which becomes the
--                                     current one. A profile's settings go into the current profile. picks: false for
--                                     a subject to leave out, settings = { [addon name] = false } for an addon. rest:
--                                     must be true if the plan has problems. Returns true and whether a reload is
--                                     needed, or false and the reason. Refused in combat. Call it from a click.
--   S.Counted(plan, picks) -> n       how many things change with those picks
--   S.NameFree(base) -> name          a profile name that isn't used yet
--   S.Trying() -> record              the last take, while it can be undone. Otherwise nil.
--   S.Back()                          undoes the last take, and deletes the profile made for a code. Returns the same
--                                     as S.Take.
--   S.Settle()                        keeps what was taken. It can't be undone afterwards.
--   S.Leaves(addon) -> leaves, loose  the settings that can be sent, by path, and the list S.Unbounded returns
--   S.Sorting(addon) -> { [key] = subject | "mine" | "keep" | false }   for each saved default. false: not listed.
--   S.Unbounded(addon) -> paths       settings that are listed but not sent, because nothing limits their value
-- Bus: SHY_SHARE after a setup was taken, undone or kept.
local Shy = Shy
local P, Theme = Shy.Profiles, Shy.Theme
local core = Shy.core
local floor, max, min, abs, byte = math.floor, math.max, math.min, math.abs, string.byte

local S = {}
Shy.Share = S
-- ShyCoreDB.share: `back`, what S.Back needs per character, and `waiting`, settings for addons that are off, per profile.
core.keep.share = true

S.SUBJECTS = {
	{ key = "look", title = "Look and colors", none = "The look is the same" },
	{ key = "places", title = "Positions", none = "Nothing moves" },
	{ key = "layout", title = "Edit Mode layout", none = "The layout is the same" },
	{ key = "console", title = "Our layout", none = "Our layout is the same" },
	{ key = "parts", title = "Which features are on", none = "The same features are on" },
	{ key = "settings", title = "Feature settings", none = "Every setting is the same" },
}
local SUBJECT = {}
for _, subject in ipairs(S.SUBJECTS) do SUBJECT[subject.key] = subject end

-- The limits for a code. code: its characters. plain: its bytes once unpacked. items, depth, text: the number of values,
-- their nesting, and bytes per string. addons, paths (per addon), places, parts: how many of each are kept.
-- layout: strings an Edit Mode layout's text is split into, because no string may be longer than `text`.
S.LIMIT = { code = 24000, plain = 160000, items = 9000, depth = 6, text = 80, addons = 80, paths = 700, places = 240, parts = 80,
	layout = 40, out = 12 }
local LIMIT = S.LIMIT
-- A code starts with "shyui1:". SLACK: units a piece may reach past the screen's edge and still keep its position.
local PREFIX, FORMAT, SLACK = "shyui", 1, 2
-- Shy.Visible's rules are picked like an addon in the settings subject, under this name.
local SHOWS = "#shows"
-- ShyCore settings that aren't sent as plain settings, but through Look, Places and Shows below.
local CARRIED = { theme = true, strength = true, bar = true, slotStyle = true, slotGround = true, wellArt = true, health = true,
	healthHSL = true, hud = true, shows = true }
local SIDES = { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }
local NAME, PATH, WORD = "^Shy%a+$", "^[%w_]+$", "^[%w:_%-%.]+$"

S.WHY = {
	empty = "That isn't a code. Copy the whole thing and paste it again.",
	long = "That's too long to be a code.",
	broken = "That code is broken. Ask for it again and paste the whole thing.",
	newer = "That code was made on a newer version. Update yours to take it.",
	fight = "You're in a fight. Do it after.",
	name = "Give it a name you don't use yet.",
	gone = "The profile you had is gone, so there's nothing to go back to.",
	nothing = "There's nothing to take.",
}

---------------------------------------------------------------------------
-- Tables
---------------------------------------------------------------------------

local function Finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function Alike(x, y)
	if type(x) == "number" and type(y) == "number" then return abs(x - y) < 0.00001 end
	if type(x) ~= "table" or type(y) ~= "table" then return x == y end
	for k, v in pairs(x) do
		if not Alike(v, y[k]) then return false end
	end
	for k in pairs(y) do
		if x[k] == nil then return false end
	end
	return true
end
S.Alike = Alike

local function Copy(v)
	return type(v) == "table" and Shy.CopyTable(v) or v
end

local function Read(t, path)
	for part in path:gmatch("[^.]+") do
		if type(t) ~= "table" then return nil end
		t = t[part]
	end
	return t
end

local function Write(t, path, value)
	local last
	for part in path:gmatch("[^.]+") do
		if last then
			if type(t[last]) ~= "table" then t[last] = {} end
			t = t[last]
		end
		last = part
	end
	t[last] = value
end

-- Whether a table is a color: exactly three numbers.
local function Color(t)
	if type(t) ~= "table" then return false end
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n == 3 and type(t[1]) == "number" and type(t[2]) == "number" and type(t[3]) == "number"
end

local function Count(t)
	local n = 0
	for _ in pairs(t or {}) do n = n + 1 end
	return n
end

local function Sorted(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	return keys
end

---------------------------------------------------------------------------
-- Which settings can be sent
---------------------------------------------------------------------------

-- Sets into[name] = value for every name in `text`, a list or a string separated by spaces.
local function Words(text, into, value)
	if type(text) == "table" then
		for _, word in ipairs(text) do into[word] = value end
	elseif type(text) == "string" then
		for word in text:gmatch("%S+") do into[word] = value end
	end
end

-- An addon's `share` table, parsed once and kept on the addon.
local function Told(a)
	local told = a.shyShare
	if told and told.from == a.share then return told end
	local share = type(a.share) == "table" and a.share or {}
	told = { from = a.share, subject = {}, mine = {}, range = share.range or {}, items = share.items or {} }
	for _, subject in ipairs(S.SUBJECTS) do Words(share[subject.key], told.subject, subject.key) end
	Words(share.mine, told.mine, true)
	a.shyShare = told
	return told
end

-- The subject of a saved path, or nil if it isn't sent.
local function SubjectOf(a, path)
	local told = Told(a)
	local top = path:match("^[^.]+")
	if a.keep and a.keep[top] then return nil end
	local subject = told.subject[top]
	if not subject then return nil end
	local at = path
	while at do
		if told.mine[at] then return nil end
		at = at:match("^(.*)%.[^.]+$")
	end
	return subject
end

function S.Sorting(a)
	local told, out = Told(a), {}
	for key in pairs(a.defaults or {}) do
		out[key] = a.keep and a.keep[key] and "keep" or told.subject[key] or told.mine[key] and "mine" or false
	end
	return out
end

-- The type of a settings entry (T:Settings), or nil when it holds no value. The same rules as in Settings.lua.
local function Kind(e)
	if e.kind then return e.kind end
	if e.section or e.note or e.build or e.run then return nil end
	if e.items then return "choice" end
	if e.min then return "slider" end
	if e.color then return "color" end
	if e.text then return "text" end
	return "toggle"
end
local HELD = { toggle = true, slider = true, choice = true, color = true }

-- An addon's settings entries by key. Text entries are left out, so typed text is never sent.
local function Rows(a)
	local out = {}
	local told = Shy.Settings and Shy.Settings.told and Shy.Settings.told[a.suffix]
	for _, e in ipairs(told and told.entries or {}) do
		if type(e.key) == "string" and HELD[Kind(e) or ""] then out[e.key] = e end
	end
	return out
end

local function Items(list)
	if type(list) == "function" then
		local ok, got = pcall(list)
		list = ok and got or nil
	end
	return type(list) == "table" and list or {}
end

-- Whether a settings entry accepts a value. Returns true and the value, rounded to the slider's step, or false.
local function FitRow(e, value)
	local kind = Kind(e)
	if kind == "toggle" then
		return type(value) == "boolean", value
	elseif kind == "slider" then
		if not (Finite(value) and Finite(e.min) and Finite(e.max)) then return false end
		if value < e.min - 0.00001 or value > e.max + 0.00001 then return false end
		if Finite(e.step) and e.step > 0 then value = e.min + floor((value - e.min) / e.step + 0.5) * e.step end
		return true, max(e.min, min(e.max, value))
	elseif kind == "choice" then
		if type(value) == "table" or value == nil then return false end
		for _, item in ipairs(Items(e.items)) do
			if type(item) == "table" and item.value == value then return true, value end
		end
		return false
	elseif kind == "color" then
		if not Color(value) then return false end
		for i = 1, 3 do
			if not Finite(value[i]) or value[i] < 0 or value[i] > 1 then return false end
		end
		return true, { value[1], value[2], value[3] }
	end
	return false
end

-- The entry of `range` or `items` for a path, or for its nearest parent.
local function Bound(map, path)
	while path do
		if map[path] then return map[path] end
		path = path:match("^(.*)%.[^.]+$")
	end
end

-- FitRow for a setting without a settings entry. It must have the default's type and be within `range` or `items`.
local function FitPlain(a, path, value, default)
	local told = Told(a)
	if type(default) == "boolean" then
		return type(value) == "boolean", value
	elseif type(default) == "number" then
		local range = Bound(told.range, path)
		if not (range and Finite(value)) or value < range[1] or value > range[2] then return false end
		return true, value
	elseif type(default) == "string" then
		for _, item in ipairs(Bound(told.items, path) or {}) do
			if item == value then return true, value end
		end
		return false
	elseif Color(default) and default[1] >= 0 and default[1] <= 1 then
		return FitRow({ color = true }, value)
	end
	return false
end

-- [addon] = { out, loose }, what Leaves returned. Every public function clears it first with Fresh, because settings
-- entries and choices can change.
local memo = {}
local function Fresh()
	for a in pairs(memo) do memo[a] = nil end
end

-- The settings of an addon that can be sent: { [path] = { path, subject, default, row = its settings entry or nil } },
-- and a sorted list of the paths left out because nothing limits them.
local function Leaves(a)
	local known = memo[a]
	if known then return known.out, known.loose end
	local out, rows, told = {}, Rows(a), Told(a)
	local function Walk(t, prefix)
		for key, value in pairs(t) do
			if type(key) == "string" and key:find(PATH) then
				local path = prefix .. key
				if type(value) == "table" and not Color(value) then
					Walk(value, path .. ".")
				else
					local subject = SubjectOf(a, path)
					if subject then
						-- `get` can show the value in another form than the saved one. The entry's `default` is in the
						-- shown form, so it is used then.
						local e = rows[path]
						local shown = e and e.get and e.default
						if shown == nil or type(shown) == "function" then shown = value end
						out[path] = { path = path, subject = subject, default = shown, row = e }
					end
				end
			end
		end
	end
	Walk(a.defaults or {}, "")
	-- Settings entries without a saved default.
	for path, e in pairs(rows) do
		local subject = not out[path] and #path <= LIMIT.text and SubjectOf(a, path)
		if subject then
			local default = e.default
			if type(default) == "function" then default = nil end
			out[path] = { path = path, subject = subject, default = default, row = e }
		end
	end
	if a == core then
		for path in pairs(out) do
			if CARRIED[path:match("^[^.]+")] then out[path] = nil end
		end
	end
	local loose = {}
	for path, leaf in pairs(out) do
		local kind = type(leaf.default)
		if not leaf.row and ((kind == "number" and not Bound(told.range, path)) or (kind == "string" and not Bound(told.items, path))) then
			loose[#loose + 1] = path
			out[path] = nil
		end
	end
	table.sort(loose)
	memo[a] = { out = out, loose = loose }
	return out, loose
end
function S.Leaves(a)
	Fresh()
	return Leaves(a)
end

-- Whether a leaf accepts a value: true and the cleaned value, or false.
local function Fit(a, leaf, value)
	if value == nil then return false end
	if leaf.row then
		local ok, clean = FitRow(leaf.row, value)
		if ok then return true, clean, true end
	end
	if leaf.default ~= nil then return FitPlain(a, leaf.path, value, leaf.default) end
	return false
end

-- A setting's current value, through its entry's `get` if it has one.
local function Now(a, leaf)
	local e = leaf.row
	if e and type(e.get) == "function" and Kind(e) ~= "color" then
		local ok, value = pcall(e.get)
		if ok and value ~= nil and (FitRow(e, value)) then return value end
	end
	return Read(a.db, leaf.path)
end

-- Each path returned here needs a slider or choice in the settings, a `range` or `items` entry, or a place in `mine`.
function S.Unbounded(a)
	Fresh()
	local _, loose = Leaves(a)
	return loose
end

-- The loaded addons that have settings and aren't asleep.
local function Awake()
	local out = {}
	for _, a in ipairs(Shy.order) do
		if a.db and a.savedVariables and not a.asleep then out[#out + 1] = a end
	end
	return out
end

local function Named(name)
	for _, a in ipairs(Shy.order) do
		if a.name == name then return a end
	end
end

---------------------------------------------------------------------------
-- The look: read from ShyCore's saved settings, applied with the setters of Theme, Skin and Slot
---------------------------------------------------------------------------

local Look = {}

local function Keyed(list, field)
	local out = {}
	for _, item in ipairs(list or {}) do out[item[field or "key"]] = item end
	return out
end

-- The look saved in `db` (ShyCoreDB or a profile's copy of it), as flat parts. Codes hold these parts, so their names
-- must not change:
--   look, opt      the look's key and its options
--   font, text, ts font, text effect (or false) and its strength, 0 to 1
--   accent         "class", "gradient", "custom" or a named color. ramp: the gradient. hsl: { hue, saturation, light }
--   health, hhsl   the color of health bars, and its hue, saturation and light when "custom"
--   bar, slot, ground, wells   bar texture, slot style, slot background and its strength in percent
--   strength       the Background setting, in percent
--   frames, plates the styles of unit frames and nameplates, or false
function Look.Of(db)
	local t = type(db.theme) == "table" and db.theme or {}
	local parts = { look = t.look or Theme.LOOK_DEFAULT, font = t.font or Theme.FONT, text = t.text or false, ts = tonumber(t.textStrength) or 0,
		bar = db.bar or "auto", slot = db.slotStyle or "auto", ground = db.slotGround or "auto", health = db.health or "class",
		strength = type(db.strength) == "number" and db.strength or Theme.STRENGTH, wells = type(db.wellArt) == "number" and db.wellArt or 100 }
	parts.opt = type(t.looks) == "table" and type(t.looks[parts.look]) == "table" and Shy.CopyTable(t.looks[parts.look]) or {}
	for _, kind in ipairs(Theme.STYLE_KINDS) do parts[kind] = type(t[kind]) == "string" and t[kind] or false end
	local ramp = Theme.Grad.Clean(t.gradient)
	if ramp then
		parts.accent, parts.ramp = "gradient", ramp
	elseif t.mode ~= "hue" then
		parts.accent = "class"
	else
		-- A named color is sent with its values, for a version that doesn't have the name.
		parts.accent = Theme.PresetColor(t.preset) and t.preset or "custom"
		parts.hsl = { t.hue or Theme.SAPPHIRE or 212, t.sat or Theme.SATURATION or 1, t.light or Theme.LIGHTNESS or 0.5 }
	end
	if parts.health == "custom" and type(db.healthHSL) == "table" then parts.hhsl = { db.healthHSL[1], db.healthHSL[2], db.healthHSL[3] } end
	return parts
end

local function Held(v, range, default)
	if not Finite(v) then return default end
	return max(range[1], min(range[2], v))
end

-- Checks the parts of a look. Anything unknown here becomes its default. Returns the parts, and the look's key when this
-- version doesn't have that look. parts.look is then your current one.
function Look.Fit(raw)
	local Skin, Slot = Shy.Skin, Shy.Slot
	local parts, lacking = {}, nil
	local looks = {}
	for _, look in ipairs(Theme.LOOKS) do looks[look] = true end
	if looks[raw.look] then
		parts.look = raw.look
	else
		parts.look, lacking = Theme.Look(), raw.look
	end
	parts.opt = {}
	for _, o in ipairs(not lacking and Theme.LookOptions(parts.look) or {}) do
		local value = type(raw.opt) == "table" and raw.opt[o.key]
		local fits = false
		if o.kind == "switch" then
			fits = type(value) == "boolean"
		elseif o.kind == "slider" then
			fits = Finite(value) and value >= o.min and value <= o.max
		else
			for _, c in ipairs(o.choices or {}) do fits = fits or (value ~= nil and c.value == value) end
		end
		if fits then parts.opt[o.key] = value else parts.opt[o.key] = o.default end
	end
	local picks = Keyed(Theme.Picks(), "value")
	local ramp = raw.accent == "gradient" and Theme.Grad.Clean(raw.ramp)
	if ramp then
		parts.accent, parts.ramp = "gradient", ramp
	elseif raw.accent ~= "gradient" and raw.accent ~= "custom" and picks[raw.accent] then
		parts.accent = raw.accent
	elseif raw.accent ~= "class" and raw.accent ~= "gradient" and type(raw.hsl) == "table" then
		parts.accent = "custom"
		parts.hsl = { floor(Held(raw.hsl[1], { 0, 359 }, 0) + 0.5), Held(raw.hsl[2], Theme.SAT_RANGE, 1), Held(raw.hsl[3], Theme.LIGHT_RANGE, 0.5) }
	else
		parts.accent = "class"
	end
	parts.bar = Keyed(Skin.BARS)[raw.bar] and raw.bar or "auto"
	parts.slot = Keyed(Slot.STYLES)[raw.slot] and raw.slot or "auto"
	parts.ground = (raw.ground == "plain" or Slot.GROUNDS[raw.ground]) and raw.ground or "auto"
	parts.health = (raw.health == "custom" and type(raw.hhsl) == "table" or raw.health ~= "custom" and Keyed(Skin.HealthPicks(), "value")[raw.health])
		and raw.health or "class"
	if parts.health == "custom" then
		parts.hhsl = { floor(Held(raw.hhsl[1], { 0, 359 }, 120) + 0.5), Held(raw.hhsl[2], Theme.SAT_RANGE, 1), Held(raw.hhsl[3], Theme.LIGHT_RANGE, 0.5) }
	end
	parts.font = Keyed(Theme.FONTS)[raw.font] and raw.font or Theme.FONT
	parts.text = Keyed(Theme.TEXTS)[raw.text] and raw.text or false
	parts.ts = Held(raw.ts, { 0, 1 }, 0)
	parts.strength = floor(Held(raw.strength, { 0, 100 }, Theme.STRENGTH) + 0.5)
	parts.wells = floor(Held(raw.wells, { 0, 100 }, 100) + 0.5)
	for _, kind in ipairs(Theme.STYLE_KINDS) do
		parts[kind] = type(raw[kind]) == "string" and Theme.HasStyle(kind, raw[kind]) and raw[kind] or false
	end
	return parts, lacking
end

-- Look.Kept copies the saved values of the look and Look.Keep writes them back. Look.Wear alone would lose values that
-- aren't in use, such as your custom color while the class color is on.
local LOOK_KEYS = { "theme", "strength", "bar", "slotStyle", "slotGround", "wellArt", "health", "healthHSL" }
function Look.Kept(db)
	local kept = {}
	for _, key in ipairs(LOOK_KEYS) do kept[key] = Copy(db[key]) end
	return kept
end
function Look.Keep(db, kept)
	for _, key in ipairs(LOOK_KEYS) do
		local was = kept[key]
		if was == nil then
			db[key] = nil
		elseif type(was) == "table" and type(db[key]) == "table" then
			-- Written into the same table, because Theme holds a reference to it.
			for k in pairs(db[key]) do
				if was[k] == nil then db[key][k] = nil end
			end
			for k, v in pairs(was) do db[key][k] = Copy(v) end
		else
			db[key] = Copy(was)
		end
	end
end

-- Applies parts that Look.Fit has checked, with one theme change event for all.
function Look.Wear(parts)
	local Skin, Slot = Shy.Skin, Shy.Slot
	Theme.Batch(function()
		for key, value in pairs(parts.opt or {}) do Theme.SetLookOption(parts.look, key, value) end
		Theme.SetLook(parts.look)
		if parts.accent == "gradient" then
			Theme.SetGradient(parts.ramp)
		elseif parts.accent == "custom" then
			Theme.Set("hue", parts.hsl[1], parts.hsl[2], parts.hsl[3])
		else
			Theme.SetPick(parts.accent)
		end
		Skin.SetBar(parts.bar)
		Slot.SetStyle(parts.slot)
		Slot.SetGround(parts.ground)
		if parts.health == "custom" then
			Skin.SetHealthHSL(parts.hhsl[1], parts.hhsl[2], parts.hhsl[3])
		else
			Skin.SetHealthColor(parts.health)
		end
		Theme.SetFont(parts.font)
		Theme.SetTextStrength(parts.ts)
		Theme.SetTextEffect(parts.text or nil)
		Theme.SetStrength(parts.strength)
		if Slot.SetWellArt then Slot.SetWellArt(parts.wells) end
		for _, kind in ipairs(Theme.STYLE_KINDS) do Theme.SetStyle(kind, parts[kind] or nil) end
	end)
end

local function AccentWords(parts)
	if parts.accent == "class" then return "your class color" end
	if parts.accent == "gradient" then return "a gradient" end
	if parts.accent == "custom" then return "a custom color" end
	local pick = Keyed(Theme.Picks(), "value")[parts.accent]
	return pick and pick.text or "another color"
end

-- The differences between two looks: lines for the player, and how many parts differ.
function Look.Lines(from, to)
	local lines, n = {}, 0
	local UI = Shy.UI
	local names = UI and UI.LOOK_NAMES or {}
	if from.look ~= to.look then
		n = n + 1
		lines[#lines + 1] = ("Look: %s to %s"):format(names[from.look] or from.look, names[to.look] or to.look)
	end
	if from.accent ~= to.accent or (to.accent == "custom" and not Alike(from.hsl, to.hsl))
		or (to.accent == "gradient" and not Alike(from.ramp, to.ramp)) then
		n = n + 1
		local was, now = AccentWords(from), AccentWords(to)
		lines[#lines + 1] = was ~= now and ("Color: %s to %s"):format(was, now) or "Color: another shade"
	end
	if from.font ~= to.font then
		n = n + 1
		local fonts = Keyed(Theme.FONTS)
		lines[#lines + 1] = ("Lettering: %s to %s"):format(fonts[from.font] and fonts[from.font].name or from.font, fonts[to.font] and fonts[to.font].name or to.font)
	end
	local more = 0
	for _, key in ipairs({ "bar", "slot", "ground", "health", "text", "ts", "strength", "wells", "hhsl", "frames", "plates" }) do
		if not Alike(from[key], to[key]) then more = more + 1 end
	end
	if from.look == to.look and not Alike(from.opt, to.opt) then more = more + 1 end
	if more > 0 then
		n = n + more
		lines[#lines + 1] = #lines > 0 and ("%d more of the look"):format(more) or Shy.Count(more, "part") .. " of the look"
	end
	return lines, n
end
S.Look = Look

---------------------------------------------------------------------------
-- Places: positions, measured from the nearest screen edges so they work on another screen size
---------------------------------------------------------------------------

local Places = {}

local function Screen()
	return UIParent:GetWidth(), UIParent:GetHeight()
end

local function Boxes()
	local by = {}
	Shy.HUD.Each(function(box)
		if box.id then by[box.id] = box end
	end)
	return by
end

-- The edge a piece is measured from, by the third of the screen its center is in: 0 left or bottom, 0.5 center, 1 right or
-- top.
local function Third(middle, whole)
	return middle < whole / 3 and 0 or middle > 2 * whole / 3 and 1 or 0.5
end

-- The positions in `hud` (ShyCoreDB.hud), without windows. Each entry is a copy of the saved one plus
--   p = { ax, ay, dx, dy, width, height, scale }
-- ax, ay: the edges it's measured from (Third). dx, dy: the distance from them, in UIParent units. width and height are
-- its size in UIParent units, 0 when the piece isn't loaded or its size is secret. Codes hold these entries.
function Places.Read(hud)
	local out, by = {}, Boxes()
	local W, H = Screen()
	for id, saved in pairs(hud or {}) do
		local box = by[id]
		if type(id) == "string" and type(saved) == "table" and not (box and box.window) then
			local e = { scale = saved.scale, w = saved.w, h = saved.h, dock = saved.dock, dockTo = saved.dockTo,
				folded = saved.folded, slim = saved.slim, foot = saved.foot, snug = saved.snug }
			if type(saved.along) == "table" then e.along = { saved.along[1], saved.along[2] } end
			if Finite(saved.x) and Finite(saved.y) then
				e.x, e.y, e.top = saved.x, saved.y, saved.top
				local s, sw, sh = saved.scale or 1, 0, 0
				if box then
					local bw, bh, mine, all = box:GetWidth(), box:GetHeight(), box:GetEffectiveScale(), UIParent:GetEffectiveScale()
					if not (issecretvalue(bw) or issecretvalue(bh) or issecretvalue(mine) or issecretvalue(all)) and Finite(bw) and Finite(bh) and all > 0 then
						s = mine / all
						sw, sh = bw * s, bh * s
					end
				end
				local left, bottom = saved.x * s, saved.y * s
				local ax, ay = Third(left + sw / 2, W), Third(bottom + sh / 2, H)
				e.p = { ax, ay, left + ax * sw - ax * W, bottom + ay * sh - ay * H, sw, sh, s }
			end
			if next(e) ~= nil then out[id] = e end
		end
	end
	return out
end

-- Converts entries of Places.Read to ShyCoreDB.hud entries for this screen. screen: { width, height } they were made on.
-- Also returns how many pieces would be off the screen. Those get no position, so they go to their default place.
function Places.Fit(raw, screen)
	local out, home = {}, 0
	local by = Boxes()
	local W, H = Screen()
	local same = type(screen) == "table" and Finite(screen[1]) and Finite(screen[2]) and abs(screen[1] - W) < 0.5 and abs(screen[2] - H) < 0.5
	for id, e in pairs(raw or {}) do
		local box = by[id]
		if not (box and box.window) then
			local saved = { scale = e.scale, w = e.w, h = e.h, dock = e.dock, dockTo = e.dockTo, folded = e.folded,
				slim = e.slim, foot = e.foot, snug = e.snug }
			if e.along then saved.along = { e.along[1], e.along[2] } end
			if same and e.x then
				saved.x, saved.y, saved.top = e.x, e.y, e.top
			elseif e.p then
				local ax, ay, dx, dy, sw, sh, s = e.p[1], e.p[2], e.p[3], e.p[4], e.p[5], e.p[6], e.p[7]
				local left, bottom = ax * W + dx - ax * sw, ay * H + dy - ay * sh
				if left < -SLACK or bottom < -SLACK or left + sw > W + SLACK or bottom + sh > H + SLACK then
					home = home + 1
					saved.foot = nil
					-- Larger than this screen: its default size too.
					if sw > W or sh > H then saved.scale, saved.w, saved.h = nil, nil, nil end
				else
					saved.x, saved.y = left / s, bottom / s
					if e.top then saved.top = (bottom + sh) / s end
				end
			end
			if next(saved) ~= nil then out[id] = saved end
		end
	end
	return out, home
end

-- Whether two lists of names have the same names, in any order.
local function Same(a, b)
	if #a ~= #b then return false end
	for _, name in ipairs(a) do
		local found = false
		for _, other in ipairs(b) do found = found or other == name end
		if not found then return false end
	end
	return true
end

-- How many pieces differ between two ShyCoreDB.hud tables, without windows.
function Places.Moved(from, to)
	local n, by = 0, Boxes()
	local seen = {}
	for id, saved in pairs(to) do
		seen[id] = true
		if not (by[id] and by[id].window) and not Alike(saved, from[id] or {}) then n = n + 1 end
	end
	for id, saved in pairs(from) do
		if not seen[id] and not (by[id] and by[id].window) and next(saved) ~= nil then n = n + 1 end
	end
	return n
end
S.Places = Places

---------------------------------------------------------------------------
-- Shows: the rules of Shy.Visible
---------------------------------------------------------------------------

local Shows = {}

-- A checked copy of one rule. nil when it's invalid, or "always" with nothing else set.
local function Rule(raw)
	local V = Shy.Visible
	if not V or type(raw) ~= "table" then return nil end
	local rule, choices, conditions = {}, Keyed(V.CHOICES, "value"), Keyed(V.CONDITIONS)
	rule.choice = choices[raw.choice] and raw.choice or "always"
	if Finite(raw.rest) and raw.rest > 0 then rule.rest = min(V.MOST, floor(raw.rest / 10 + 0.5) * 10) end
	if rule.rest == 0 then rule.rest = nil end
	if raw.all == true then rule.all = true end
	local when
	for key, on in pairs(type(raw.when) == "table" and raw.when or {}) do
		if conditions[key] and on == true then
			when = when or {}
			when[key] = true
		end
	end
	rule.when = when
	if rule.choice == "always" and not (rule.rest or rule.all or rule.when) then return nil end
	return rule
end

-- The checked rules in `db` (ShyCoreDB or a profile's copy of it): { [piece id] = rule }.
function Shows.Of(db)
	local out, n = {}, 0
	for id, raw in pairs(type(db) == "table" and type(db.shows) == "table" and db.shows or {}) do
		local rule = type(id) == "string" and n < LIMIT.places and Rule(raw)
		if rule then
			out[id] = rule
			n = n + 1
		end
	end
	return out
end

-- What has to change for the current rules to equal `want`: { [id] = rule, or false to remove it }, and how many.
function Shows.Todo(want)
	local now, todo, n = Shows.Of(core.db), {}, 0
	for id, raw in pairs(want or {}) do
		local rule = Rule(raw)
		if rule and not Alike(rule, now[id]) then
			todo[id] = rule
			n = n + 1
		end
	end
	for id in pairs(now) do
		if not Rule(want and want[id]) then
			todo[id] = false
			n = n + 1
		end
	end
	return todo, n
end

function Shows.Put(todo)
	local V = Shy.Visible
	if not V then return end
	for id, rule in pairs(todo) do V.SetRule(id, rule and Shy.CopyTable(rule) or nil) end
end
S.Shows = Shows

---------------------------------------------------------------------------
-- Reading a code
---------------------------------------------------------------------------

-- Walks CBOR data (RFC 8949) without building tables. True when it's complete and within LIMIT.depth, LIMIT.items and
-- LIMIT.text. left[depth] is how many values that level still expects, -1 for one with an end marker (byte 255).
local function Scan(s)
	local n, at, seen, depth = #s, 1, 0, 1
	local left = { 1 }
	while depth > 0 do
		if left[depth] == 0 then
			depth = depth - 1
		else
			if at > n then return false end
			local b = byte(s, at)
			at = at + 1
			if b == 255 then
				if left[depth] ~= -1 or depth == 1 then return false end
				depth = depth - 1
			else
				local major, info = floor(b / 32), b % 32
				local arg = info
				if info >= 24 and info <= 27 then
					local size = 2 ^ (info - 24)
					if at + size - 1 > n then return false end
					arg = 0
					for i = 0, size - 1 do arg = arg * 256 + byte(s, at + i) end
					at = at + size
				elseif info >= 28 and info <= 30 then
					return false
				end
				seen = seen + 1
				if seen > LIMIT.items then return false end
				if left[depth] > 0 then left[depth] = left[depth] - 1 end
				if major == 2 or major == 3 then   -- strings
					if info == 31 then
						depth = depth + 1
						if depth - 1 > LIMIT.depth then return false end
						left[depth] = -1
					else
						if arg > LIMIT.text then return false end
						at = at + arg
						if at - 1 > n then return false end
					end
				elseif major == 4 or major == 5 then   -- an array, or a map of `arg` pairs
					local count = info == 31 and -1 or major == 5 and arg * 2 or arg
					if count > LIMIT.items then return false end
					depth = depth + 1
					if depth - 1 > LIMIT.depth then return false end
					left[depth] = count
				elseif major == 6 then   -- a tag: its value follows
					if left[depth] >= 0 then left[depth] = left[depth] + 1 end
				elseif major == 7 and info == 31 then
					return false
				end
			end
		end
	end
	return at == n + 1
end
S.Scan = Scan

-- Checks the same limits on the decoded table, in case the game's decoder reads the data differently than Scan.
local function Sound(t, depth, seen)
	if depth > LIMIT.depth then return false end
	for key, value in pairs(t) do
		seen[1] = seen[1] + 1
		if seen[1] > LIMIT.items then return false end
		local kind = type(key)
		if kind == "string" then
			if #key > LIMIT.text then return false end
		elseif kind ~= "number" then
			return false
		end
		kind = type(value)
		if kind == "table" then
			if not Sound(value, depth + 1, seen) then return false end
		elseif kind == "string" then
			if #value > LIMIT.text then return false end
		elseif kind ~= "number" and kind ~= "boolean" then
			return false
		end
	end
	return true
end

local function Word(v, pattern, most)
	return type(v) == "string" and #v <= (most or 40) and v:find(pattern or WORD) ~= nil
end

local function Number(v, least, most)
	return Finite(v) and v >= least and v <= most
end

-- Copies the known fields of a decoded code into a new pack, each checked for type and range. Counts invalid entries in
-- clean.dropped. Whether an addon has the settings named here is checked later, in S.Plan.
--   v = FORMAT, by = version, c = class file name, s = { UI width, UI height, screen width, screen height in pixels },
--   has = { [subject] = true }, look (Look.Of), places (Places.Read), shows (Shows.Of), console = { style, size, grow },
--   out = the pieces taken out of ShyDock's cooldown manager (with places; missing when none are, and in older codes),
--   layout = { name, moment, preset = index } or { name, moment, kind = "a" account or "c" character, text = strings },
--   parts = { [addon] = on }, set = { [addon] = { [path] = value } }
-- This is the format of every code ever made. Add fields, but never rename one or change its meaning.
local function Clean(raw)
	local clean = { v = FORMAT, has = {}, dropped = 0 }
	local function Drop(n) clean.dropped = clean.dropped + (n or 1) end
	if Word(raw.by, "^%d+[%d%.]*$", 16) then clean.by = raw.by end
	if Word(raw.c, "^%u+$", 20) and (RAID_CLASS_COLORS == nil or RAID_CLASS_COLORS[raw.c]) then clean.c = raw.c end
	if type(raw.s) == "table" and Number(raw.s[1], 300, 20000) and Number(raw.s[2], 300, 20000) then
		clean.s = { raw.s[1], raw.s[2], Number(raw.s[3], 300, 40000) and floor(raw.s[3]) or nil, Number(raw.s[4], 300, 40000) and floor(raw.s[4]) or nil }
	end
	for _, subject in ipairs(S.SUBJECTS) do
		if type(raw.has) == "table" and raw.has[subject.key] == true then clean.has[subject.key] = true end
	end

	if clean.has.look and type(raw.look) == "table" then
		local from, look = raw.look, {}
		for _, key in ipairs({ "look", "accent", "bar", "slot", "ground", "health", "font", "frames", "plates" }) do
			if Word(from[key]) then look[key] = from[key] end
		end
		if Word(from.text) then look.text = from.text else look.text = false end
		for _, key in ipairs({ "ts", "strength", "wells" }) do
			if Finite(from[key]) then look[key] = from[key] end
		end
		look.opt = {}
		local kept = 0
		for key, value in pairs(type(from.opt) == "table" and from.opt or {}) do
			if kept < 40 and Word(key, PATH) and (type(value) == "boolean" or Finite(value) or Word(value)) then
				look.opt[key] = value
				kept = kept + 1
			else
				Drop()
			end
		end
		for _, key in ipairs({ "hsl", "hhsl" }) do
			local t = from[key]
			if type(t) == "table" and Finite(t[1]) and Finite(t[2]) and Finite(t[3]) then look[key] = { t[1], t[2], t[3] } end
		end
		if type(from.ramp) == "table" and type(from.ramp.stops) == "table" then
			-- Only shape and size are checked here. Theme.Grad.Clean checks the values later.
			local ramp = { stops = {}, mids = {}, spread = Word(from.ramp.spread) and from.ramp.spread or nil,
				flow = Finite(from.ramp.flow) and from.ramp.flow or nil }
			for i, stop in ipairs(from.ramp.stops) do
				if i <= 16 and type(stop) == "table" and Finite(stop.at) and Finite(stop.h) and Finite(stop.s) and Finite(stop.l) then
					ramp.stops[#ramp.stops + 1] = { at = stop.at, h = stop.h, s = stop.s, l = stop.l }
				end
			end
			for i, mid in ipairs(type(from.ramp.mids) == "table" and from.ramp.mids or {}) do
				if i <= 16 and Finite(mid) then ramp.mids[#ramp.mids + 1] = mid end
			end
			look.ramp = ramp
		end
		clean.look = look
	end

	if clean.has.places and type(raw.places) == "table" then
		clean.places = {}
		local kept = 0
		for id, e in pairs(raw.places) do
			if kept < LIMIT.places and Word(id, "^[%w%._%-]+$", 48) and type(e) == "table" then
				local to = {}
				if Number(e.scale, 0.3, 3) then to.scale = e.scale end
				if Number(e.w, 8, 6000) and Number(e.h, 8, 6000) then to.w, to.h = e.w, e.h end
				if e.dock == false or SIDES[e.dock] then to.dock = e.dock end
				if Word(e.dockTo, "^[%w%._%-]+$", 48) then to.dockTo = e.dockTo end
				if type(e.along) == "table" and (SIDES[e.along[1]] or e.along[1] == "MIDDLE") and Number(e.along[2], -20000, 20000) then to.along = { e.along[1], e.along[2] } end
				for _, key in ipairs({ "locked", "folded", "slim", "foot", "snug" }) do
					if e[key] == true then to[key] = true end
				end
				if Number(e.x, -20000, 20000) and Number(e.y, -20000, 20000) then
					to.x, to.y = e.x, e.y
					if Number(e.top, -20000, 20000) then to.top = e.top end
				end
				local p = e.p
				if type(p) == "table" and (p[1] == 0 or p[1] == 0.5 or p[1] == 1) and (p[2] == 0 or p[2] == 0.5 or p[2] == 1)
					and Number(p[3], -20000, 20000) and Number(p[4], -20000, 20000) and Number(p[5], 0, 20000) and Number(p[6], 0, 20000)
					and Number(p[7], 0.05, 20) then
					to.p = { p[1], p[2], p[3], p[4], p[5], p[6], p[7] }
				end
				clean.places[id] = to
				kept = kept + 1
			else
				Drop()
			end
		end
	end

	if clean.has.places and type(raw.out) == "table" then
		clean.out = {}
		for i = 1, min(#raw.out, LIMIT.out) do
			if Word(raw.out[i], "^%l+$", 16) then clean.out[#clean.out + 1] = raw.out[i] else Drop() end
		end
	end

	if clean.has.console and type(raw.console) == "table" and Word(raw.console.style, PATH, 24) and Word(raw.console.size, PATH, 24) then
		clean.console = { style = raw.console.style, size = raw.console.size, grow = raw.console.grow == true }
	end

	-- The text must be printable ASCII. S.Plan checks with Shy.Layouts.Read whether it is a valid layout.
	if clean.has.layout and type(raw.layout) == "table" then
		local from, to = raw.layout, {}
		if type(from.name) == "string" and #from.name <= LIMIT.text and not from.name:find("[%c|]") then to.name = from.name end
		if Word(from.moment, "^%l+$", 16) then to.moment = from.moment end
		if Number(from.preset, 1, 16) and from.preset == floor(from.preset) then
			to.preset = from.preset
		elseif type(from.text) == "table" and (from.kind == "c" or from.kind == "a") then
			local parts, long = {}, 0
			for i = 1, min(#from.text, LIMIT.layout + 1) do
				local part = from.text[i]
				if not Word(part, "^[\32-\126]+$", LIMIT.text) then
					parts = nil
					break
				end
				parts[i], long = part, long + #part
			end
			if parts and #parts > 0 and #parts <= LIMIT.layout and long <= LIMIT.text * LIMIT.layout then
				to.kind, to.text = from.kind, table.concat(parts)
			end
		end
		if to.preset or to.text then clean.layout = to else Drop() end
	end

	if clean.has.parts and type(raw.parts) == "table" then
		clean.parts = {}
		local kept = 0
		for name, on in pairs(raw.parts) do
			if kept < LIMIT.parts and Word(name, NAME, 24) and type(on) == "boolean" then
				clean.parts[name] = on
				kept = kept + 1
			else
				Drop()
			end
		end
	end

	-- Only the shape of each rule. Rule checks the values in S.Plan.
	if clean.has.settings and type(raw.shows) == "table" then
		clean.shows = {}
		local kept = 0
		for id, rule in pairs(raw.shows) do
			if kept < LIMIT.places and Word(id, "^[%w%._%-]+$", 48) and type(rule) == "table" then
				local to = { choice = Word(rule.choice, PATH, 24) and rule.choice or nil, rest = Number(rule.rest, 0, 100) and rule.rest or nil,
					all = rule.all == true or nil }
				local n = 0
				for key, on in pairs(type(rule.when) == "table" and rule.when or {}) do
					if n < 16 and Word(key, PATH, 24) and on == true then
						to.when = to.when or {}
						to.when[key] = true
						n = n + 1
					end
				end
				clean.shows[id] = to
				kept = kept + 1
			else
				Drop()
			end
		end
	end

	clean.set = {}
	local addons = 0
	for name, paths in pairs(type(raw.set) == "table" and raw.set or {}) do
		if addons < LIMIT.addons and Word(name, NAME, 24) and type(paths) == "table" then
			addons = addons + 1
			local to, kept = {}, 0
			for path, value in pairs(paths) do
				local fine = kept < LIMIT.paths and Word(path, "^[%w_]+[%w_%.]*$", 64) and not path:find("..", 1, true)
				if fine and (type(value) == "boolean" or Finite(value) or Word(value, nil, 48)) then
					to[path] = value
				elseif fine and Color(value) and Finite(value[1]) and Finite(value[2]) and Finite(value[3]) then
					to[path] = { value[1], value[2], value[3] }
				else
					fine = false
				end
				if fine then kept = kept + 1 else Drop() end
			end
			clean.set[name] = to
		else
			Drop(type(paths) == "table" and max(1, Count(paths)) or 1)
		end
	end
	return clean
end

function S.Code(pack)
	local E = C_EncodingUtil
	local plain = E.SerializeCBOR(pack)
	local packed = E.CompressString(plain, Enum.CompressionMethod.Deflate)
	return PREFIX .. FORMAT .. ":" .. E.EncodeBase64(packed)
end

-- The result of a decoding function, or nil if it returns nil or raises an error.
local function Try(fn, ...)
	local ok, got = pcall(fn, ...)
	if ok and got ~= nil then return got end
end

function S.Read(text)
	if type(text) ~= "string" then return nil, S.WHY.empty end
	if #text > LIMIT.code * 2 then return nil, S.WHY.long end
	text = text:gsub("%s+", "")
	if text == "" then return nil, S.WHY.empty end
	if #text > LIMIT.code then return nil, S.WHY.long end
	local format, body = text:match("^" .. PREFIX .. "(%d%d?):(.+)$")
	if not format then return nil, S.WHY.empty end
	if tonumber(format) > FORMAT then return nil, S.WHY.newer end
	if not body:find("^[%w%+/]+=?=?$") then return nil, S.WHY.broken end
	local E = C_EncodingUtil
	local packed = Try(E.DecodeBase64, body)
	local plain = packed and Try(E.DecompressString, packed, Enum.CompressionMethod.Deflate)
	if type(plain) ~= "string" or #plain == 0 then return nil, S.WHY.broken end
	if #plain > LIMIT.plain then return nil, S.WHY.long end
	if not Scan(plain) then return nil, S.WHY.broken end
	local raw = Try(E.DeserializeCBOR, plain)
	if type(raw) ~= "table" or not Sound(raw, 0, { 0 }) then return nil, S.WHY.broken end
	if raw.v ~= FORMAT then return nil, Finite(raw.v) and raw.v > FORMAT and S.WHY.newer or S.WHY.broken end
	return Clean(raw)
end

---------------------------------------------------------------------------
-- Packing your setup
---------------------------------------------------------------------------

-- Whether S.Pack's `picks` include a subject. name: the addon, for the settings subject.
local function Wanted(picks, subject, name)
	if not picks then return true end
	local pick = picks[subject]
	if subject == "settings" and type(pick) == "table" then return pick[name] == true end
	return pick == true
end

-- The picked settings of an addon that differ from their default: { [path] = value }. db: its saved settings, or those of
-- another profile.
local function Differing(a, db, picks)
	local out = {}
	for path, leaf in pairs(Leaves(a)) do
		if Wanted(picks, leaf.subject, a.name) then
			local held
			if db == a.db then held = Now(a, leaf) else held = Read(db, path) end
			local ok, value = Fit(a, leaf, held)
			if ok and not Alike(value, leaf.default) then out[path] = value end
		end
	end
	return out
end

-- ShyDock's layout, { style, size, grow }, or nil when it isn't used.
local function Layout()
	return Shy.Console.Layout()
end

-- Your active Edit Mode layout as pack.layout (see Clean). nil while a ShyDock layout is used.
local function LayoutOut()
	local lay = Shy.Layouts
	local row = lay and Layout() == nil and lay.Active() or nil
	if not row then return nil end
	local out = {}
	if #row.name <= LIMIT.text then out.name = row.name end
	local moments = Shy.Moments
	out.moment = moments and row.key and moments.Of(row.key) or nil
	if row.kind == "preset" then
		out.preset = row.index
		return out
	end
	local text = lay.Export(row.index)
	if not text or #text > lay.LIMIT.text or text:find("[^\32-\126]") then return nil end
	out.kind, out.text = row.kind == "character" and "c" or "a", {}
	for at = 1, #text, LIMIT.text do out.text[#out.text + 1] = text:sub(at, at + LIMIT.text - 1) end
	return out
end

function S.LayoutSent()
	local lay = Shy.Layouts
	return lay ~= nil and Layout() == nil and lay.Active() ~= nil
end

function S.Pack(picks)
	Fresh()
	local W, H = Screen()
	local pw, ph = GetPhysicalScreenSize()
	local pack = { v = FORMAT, by = core.version, c = UnitClassBase("player"), s = { floor(W + 0.5), floor(H + 0.5), pw, ph }, has = {}, set = {} }
	for _, subject in ipairs(S.SUBJECTS) do
		if Wanted(picks, subject.key) or (subject.key == "settings" and picks and type(picks.settings) == "table") then pack.has[subject.key] = true end
	end
	if pack.has.look then pack.look = Look.Of(core.db) end
	if pack.has.places then pack.places, pack.out = Places.Read(Shy.HUD.Places()), Shy.Console.PiecesOut() end
	if pack.has.settings and Shy.Visible and Wanted(picks, "settings", core.name) then pack.shows = Shows.Of(core.db) end
	if not Shy.Console.Present() then pack.has.console = nil end
	if pack.has.console then pack.console = Layout() end
	if pack.has.layout then
		pack.layout = LayoutOut()
		if not pack.layout then pack.has.layout = nil end
	end
	if pack.has.parts then
		pack.parts = {}
		for _, part in ipairs(Shy.Features()) do pack.parts[part.name] = part.on and true or false end
	end
	for _, a in ipairs(Awake()) do
		local told, any = Told(a), false
		for _, subject in pairs(told.subject) do
			any = any or (pack.has[subject] and Wanted(picks, subject, a.name))
		end
		if any then pack.set[a.name] = Differing(a, a.db, picks) end
	end
	return pack
end

-- Texts for a pack made by S.Pack: look, places, layout, console, partsOn and settings (nil for a subject it doesn't
-- have), and parts, the addons with settings: { name, title, n = how many you changed, mark = its icon }.
function S.Holds(pack)
	Fresh()
	local out = { parts = {} }
	if pack.look then
		local names = Shy.UI and Shy.UI.LOOK_NAMES or {}
		out.look = (names[pack.look.look] or pack.look.look) .. ", " .. AccentWords(pack.look)
	end
	if pack.places then out.places = Shy.Count(Count(pack.places), "piece") .. " placed" end
	if pack.layout then
		local moments = Shy.Moments
		local when = pack.layout.moment and moments and moments.Short(pack.layout.moment)
		out.layout = (pack.layout.name or "The one you're on") .. (when and (", " .. when) or "")
	end
	if pack.has.console then
		local name = pack.console and Shy.Console.LayoutName(pack.console.style)
		out.console = name and (name:gsub("^%l", string.upper)) or "The game's layout"
	end
	if pack.parts then
		local on, of = 0, 0
		for _, is in pairs(pack.parts) do
			of = of + 1
			if is then on = on + 1 end
		end
		out.partsOn = ("%d of %d on"):format(on, of)
	end
	local total = 0
	for _, a in ipairs(Awake()) do
		local n = 0
		for path in pairs(pack.set[a.name] or {}) do
			local leaf = Leaves(a)[path]
			if leaf and leaf.subject == "settings" then n = n + 1 end
		end
		if Count(Told(a).subject) > 0 then
			local has = false
			for _, subject in pairs(Told(a).subject) do has = has or subject == "settings" end
			if has then
				out.parts[#out.parts + 1] = { name = a.name, title = a.internal and "General" or a.suffix, n = n, mark = a.mark }
				total = total + n
			end
		end
	end
	table.sort(out.parts, function(x, y) return x.title:lower() < y.title:lower() end)
	out.settings = total == 0 and "All at default" or Shy.Count(total, "setting") .. " of yours"
	return out
end

-- Holds only the settings of addons that are loaded now.
function S.Of(profile)
	local held = profile ~= P.Current() and P.Held(profile)
	if not held or next(held) == nil then return nil end
	Fresh()
	local pack = { v = FORMAT, has = {}, set = {}, profile = profile, dropped = 0 }
	for _, subject in ipairs(S.SUBJECTS) do pack.has[subject.key] = true end
	-- Not saved in a profile. pack.console stays nil too, but the subject is kept for the settings listed under it.
	pack.has.parts = nil
	pack.has.layout = nil
	local W, H = Screen()
	pack.s = { W, H }
	for _, a in ipairs(Awake()) do
		local db = held[a.name]
		if db then
			Shy.MergeDefaults(db, a.defaults or {})
			pack.set[a.name] = Differing(a, db)
			if a == core then
				pack.look = Look.Of(db)
				pack.places = Places.Read(type(db.hud) == "table" and db.hud or {})
				if Shy.Visible then pack.shows = Shows.Of(db) end
			end
		end
	end
	if not pack.look then pack.has.look, pack.has.places = nil, nil end
	return pack
end

---------------------------------------------------------------------------
-- Planning
---------------------------------------------------------------------------

-- "6.1.10" -> { 6, 1, 10 }
local function Version(text)
	local out = {}
	for part in tostring(text or ""):gmatch("%d+") do out[#out + 1] = tonumber(part) end
	return out
end

local function Newer(theirs, mine)
	local a, b = Version(theirs), Version(mine)
	for i = 1, max(#a, #b) do
		if (a[i] or 0) ~= (b[i] or 0) then return (a[i] or 0) > (b[i] or 0) end
	end
	return false
end

local function Feature(name)
	for _, part in ipairs(Shy.Features()) do
		if part.name == name then return part end
	end
end

local function Label(leaf)
	local label = leaf.row and leaf.row.label
	return type(label) == "string" and label ~= "" and label or leaf.path
end

-- "A, B, C and 4 more". Sorts `labels`.
local function Few(labels)
	table.sort(labels)
	local out = {}
	for i = 1, min(3, #labels) do out[i] = labels[i] end
	local words = table.concat(out, ", ")
	if #labels > 3 then words = words .. (" and %d more"):format(#labels - 3) end
	return words
end

-- plan.todo is what S.Take applies: look, places, console, layout and shows, each nil when nothing changes, parts =
-- { { name, on } }, set = { [addon] = { { path, to, leaf } } } and wait = { [addon] = paths } for addons that are off.
function S.Plan(pack)
	Fresh()
	local plan = { pack = pack, mode = pack.profile and "here" or "code", from = pack.profile, groups = {}, problems = {},
		dropped = pack.dropped or 0, todo = { set = {}, wait = {}, parts = {} } }
	local todo = plan.todo
	local by = {}
	for _, subject in ipairs(S.SUBJECTS) do
		if pack.has[subject.key] then
			local group = { key = subject.key, title = subject.title, none = subject.none, n = 0, lines = {}, parts = {} }
			plan.groups[#plan.groups + 1] = group
			by[subject.key] = group
		end
	end
	local function Say(key, line) table.insert(by[key].lines, line) end

	local who = {}
	if pack.c then who[#who + 1] = "Made on a " .. (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[pack.c] or pack.c:lower()) end
	if pack.s and pack.s[3] and pack.s[4] then who[#who + 1] = ("%d x %d"):format(pack.s[3], pack.s[4]) end
	if pack.by then who[#who + 1] = "version " .. pack.by end
	plan.who = table.concat(who, ", ")
	if pack.by and Newer(pack.by, core.version) then
		plan.problems[#plan.problems + 1] = ("It was made on a newer version (%s). What yours doesn't know is left out."):format(pack.by)
	end

	if by.look and pack.look then
		local parts, lacking = Look.Fit(pack.look)
		if lacking then
			plan.problems[#plan.problems + 1] = "Its look isn't in your version, so yours stays."
		else
			local lines, n = Look.Lines(Look.Of(core.db), parts)
			by.look.n, by.look.lines = n, lines
			if n > 0 then todo.look = parts end
		end
	end

	if by.places and pack.places then
		local W, H = Screen()
		local places, home = Places.Fit(pack.places, pack.s)
		local moved = Places.Moved(Shy.HUD.Places(), places)
		-- Another profile (pack.profile) doesn't hold which pieces are out.
		local out = not pack.profile and Shy.Console.Present() and (pack.out or {}) or nil
		if out and Same(out, Shy.Console.PiecesOut() or {}) then out = nil end
		if out and moved == 0 then moved = 1 end
		by.places.n = moved
		if moved > 0 then
			todo.places, todo.out = places, out
			Say("places", moved == 1 and "1 thing moves" or ("%d things move"):format(moved))
		end
		if home > 0 then
			Say("places", home == 1 and "1 piece doesn't fit here and uses its default spot"
				or ("%d pieces don't fit here and use their default spots"):format(home))
		end
		if pack.s and (pack.s[1] > W + 0.5 or pack.s[2] > H + 0.5) and moved > 0 then
			Say("places", "It was made on a bigger screen. Things keep their distance from the nearest edge")
		end
	end

	if by.console then
		local console = Shy.Console
		local now = Layout()
		local want = pack.console
		if want and not console.Present() then
			plan.problems[#plan.problems + 1] = "It brings a layout, and layouts are off here."
		elseif want then
			local fits, why = console.LayoutFits(want.style)
			if not fits then
				plan.problems[#plan.problems + 1] = why == "unknown" and "Its layout isn't in your version."
					or ("Its layout doesn't fit your screen: %s."):format((why or "it needs more room"):lower())
			elseif not now or now.style ~= want.style or now.size ~= want.size then
				todo.console = want
				by.console.n = by.console.n + 1
				local name = console.LayoutName(want.style) or want.style
				Say("console", now and ("Layout: %s to %s"):format(console.LayoutName(now.style) or now.style, name) or ("Layout: yours to %s"):format(name))
			end
		end
	end

	-- A preset is only selected. Anything else becomes a new layout, for the account or the character as it was, or the
	-- other one if that list is full.
	if by.layout and pack.layout then
		local lay, want = Shy.Layouts, pack.layout
		if lay and Layout() ~= nil then
			Say("layout", "You're on one of our layouts, so the Edit Mode layout in this code stays out")
		elseif lay then
			-- made: what to apply. nil: the code's layout is invalid. false: no room for another.
			local on, made, same = lay.Active(), nil, false
			if want.preset then
				local row = lay.Find("preset:" .. want.preset)
				if row and row.usable then
					made, same = { preset = row.index, name = row.name }, on ~= nil and on.index == row.index
				end
			else
				local layout = lay.Read(want.text)
				if layout then
					made = { layout = layout, kind = want.kind == "c" and "character" or "account", name = lay.NameFree(want.name or "Shared") }
					if not lay.Room(made.kind) then made.kind = made.kind == "character" and "account" or "character" end
					if not made.name or not lay.Room(made.kind) then made = false end
					same = on ~= nil and on.kind ~= "preset" and lay.Export(on.index) == want.text
				end
			end
			if made == false then
				plan.problems[#plan.problems + 1] = "You have as many layouts as the game keeps, so its Edit Mode layout is left out."
			elseif not made then
				plan.problems[#plan.problems + 1] = "Its Edit Mode layout can't be read here, so yours stays."
			elseif not same then
				local moments = Shy.Moments
				made.moment = want.moment and moments and moments.Known(want.moment) and want.moment or nil
				todo.layout = made
				by.layout.n = 1
				Say("layout", made.preset and ("You go to the game's %s layout"):format(made.name) or ("A new layout of the game's, %s"):format(made.name))
				if made.moment then Say("layout", "It comes up " .. moments.Short(made.moment)) end
			end
		end
	end

	if by.parts and pack.parts then
		local lacking = {}
		for _, name in ipairs(Sorted(pack.parts)) do
			local part = Feature(name)
			if not part then
				if pack.parts[name] then lacking[#lacking + 1] = (name:gsub("^Shy", "")) end
			elseif part.on ~= pack.parts[name] and not part.always then
				todo.parts[#todo.parts + 1] = { name = name, on = pack.parts[name] }
				by.parts.n = by.parts.n + 1
				Say("parts", part.title .. (pack.parts[name] and " goes on" or " goes off"))
			end
		end
		if #lacking > 0 then
			plan.problems[#plan.problems + 1] = ("You don't have %s installed."):format(table.concat(lacking, ", "))
		end
	end

	-- A setting that isn't in the code was at its default there, so it's set to the default.
	for _, name in ipairs(Sorted(pack.set)) do
		local a, paths = Named(name), pack.set[name]
		if a and a.db and not a.asleep then
			local leaves, changes, labels = Leaves(a), {}, {}
			for path in pairs(paths) do
				if not leaves[path] then plan.dropped = plan.dropped + 1 end
			end
			for path, leaf in pairs(leaves) do
				if by[leaf.subject] then
					local to = leaf.default
					if paths[path] ~= nil then
						local ok, value = Fit(a, leaf, paths[path])
						if ok then to = value else plan.dropped = plan.dropped + 1 end
					end
					if to ~= nil and not Alike(Now(a, leaf), to) then
						changes[#changes + 1] = { path = path, to = to, leaf = leaf }
						local group = by[leaf.subject]
						group.n = group.n + 1
						labels[leaf.subject] = labels[leaf.subject] or {}
						table.insert(labels[leaf.subject], Label(leaf))
					end
				end
			end
			if #changes > 0 then todo.set[name] = changes end
			for subject, list in pairs(labels) do
				local title = a.internal and "General" or a.suffix
				if subject == "settings" then
					table.insert(by.settings.parts, { name = name, title = title, n = #list, words = Few(list), mark = a.mark })
				else
					Say(subject, ("%s: %s"):format(title, Few(list)))
				end
			end
		elseif next(paths) ~= nil and plan.mode == "code" then
			-- The addon is off: its settings are saved for when it loads (see Waiting).
			local class = C_AddOns.GetAddOnMetadata(name, "X-Shy-Class")
			local why = class and class ~= UnitClassBase("player") and "Waits for a character of that class"
				or C_AddOns.DoesAddOnExist(name) and "Waits until it's on" or nil
			if why then
				todo.wait[name] = paths
				if by.settings then
					table.insert(by.settings.parts, { name = name, title = (name:gsub("^Shy", "")), n = Count(paths), words = why, waits = true })
				end
			else
				plan.dropped = plan.dropped + Count(paths)
			end
		end
	end
	if by.settings and pack.shows and Shy.Visible then
		local rules, n = Shows.Todo(pack.shows)
		if n > 0 then
			todo.shows = rules
			by.settings.n = by.settings.n + n
			table.insert(by.settings.parts, { name = SHOWS, title = "When things show", n = n, words = Shy.Count(n, "rule") })
		end
	end
	if by.settings then table.sort(by.settings.parts, function(x, y) return x.title:lower() < y.title:lower() end) end
	plan.n = 0
	for _, group in ipairs(plan.groups) do plan.n = plan.n + group.n end
	return plan
end

---------------------------------------------------------------------------
-- Taking, and undoing it
---------------------------------------------------------------------------

-- ShyCoreDB.share, with its tables: back = { [character] = record }, waiting = { [profile] = { [addon] = paths } }.
local function Book()
	local db = ShyCoreDB
	db.share = db.share or {}
	db.share.back, db.share.waiting = db.share.back or {}, db.share.waiting or {}
	return db.share
end

-- Forgets the last take once you use another profile than the one it went into.
function S.Trying()
	if not ShyCoreDB then return nil end
	local book, me = Book(), P.Character()
	local back = book.back[me]
	if back and back.worn ~= P.Current() then
		book.back[me] = nil
		return nil
	end
	return back
end

function S.Settle()
	Book().back[P.Character()] = nil
	Shy:Fire("SHY_SHARE")
end

-- Sets one setting, through its settings entry if it can. Returns true when the value was only written to the saved
-- settings. The addon then hasn't applied it yet.
local function Put(a, leaf, value)
	local Settings = Shy.Settings
	if leaf.row and Settings.Change and Settings.Entry and Settings.Entry(a.suffix, leaf.path) and (FitRow(leaf.row, value)) then
		if type(value) == "table" then
			Settings.Change(a.suffix, leaf.path, value[1], value[2], value[3])
		else
			Settings.Change(a.suffix, leaf.path, value)
		end
		if Alike(Now(a, leaf), value) then return false end
	end
	Write(a.db, leaf.path, Copy(value))
	return true
end

-- Makes an addon apply its saved settings, after some were only written.
local function Apply(a)
	local told = Shy.Settings.told and Shy.Settings.told[a.suffix]
	local ok, err = true, nil
	if told and type(told.apply) == "function" then
		ok, err = pcall(told.apply)
	elseif type(a.Apply) == "function" then
		ok, err = pcall(a.Apply, a)
	end
	if not ok then geterrorhandler()(err) end
end

-- Makes `dst` equal to `src` without replacing its tables, because addons hold references to them. keep: top-level keys to
-- leave alone. Returns how many values changed.
local function Sync(dst, src, keep)
	local n = 0
	for key, value in pairs(src) do
		if not (keep and keep[key]) then
			if type(value) == "table" then
				if type(dst[key]) ~= "table" then
					dst[key] = Shy.CopyTable(value)
					n = n + 1
				else
					n = n + Sync(dst[key], value)
				end
			elseif dst[key] ~= value then
				dst[key] = value
				n = n + 1
			end
		end
	end
	local gone = {}
	for key in pairs(dst) do
		if src[key] == nil and not (keep and keep[key]) then gone[#gone + 1] = key end
	end
	for _, key in ipairs(gone) do
		dst[key] = nil
		n = n + 1
	end
	return n
end

-- The `lay` of P.Wear for S.Back: applies a profile's settings to a running addon. Uses the settings entries where it can,
-- then makes the saved table exactly equal. back.seen: the values the entries showed before the take, for entries whose
-- shown value differs from the saved one. raw.n counts settings that were only written.
local function Lay(a, settings, back, raw)
	if not a.asleep then
		local seen = back.seen and back.seen[a.name] or {}
		local leaves = Leaves(a)
		for path, leaf in pairs(leaves) do
			local want = seen[path]
			if want == nil then want = Read(settings, path) end
			if want ~= nil and not Alike(Now(a, leaf), want) and Put(a, leaf, want) then raw.n = raw.n + 1 end
		end
		-- Settings that are never sent, but that you may have changed since the take.
		for path, e in pairs(Rows(a)) do
			if not leaves[path] then
				local want = Read(settings, path)
				if want ~= nil and not Alike(Read(a.db, path), want) then Put(a, { path = path, row = e }, want) end
			end
		end
	end
	local wrote = Sync(a.db, settings, a.keep)
	Shy.MergeDefaults(a.db, a.defaults or {})
	if wrote > 0 and not a.asleep then Apply(a) end
end

-- Turns an addon on or off. Returns true when that needs a reload.
local function Switch(name, on)
	local part = Feature(name)
	if not part or part.on == on then return false end
	if on then return not Shy.Bring(name) end
	return Shy.Drop(name) and true or false
end

-- Writes the settings that a code had for an addon that was off. Runs when the addon loads, before its login(). The keys
-- "#look", "#settings" and so on mark the subjects that were picked.
local function Waiting(a)
	Fresh()
	local book = Book()
	local profile = P.Current()
	local waiting = book.waiting[profile]
	local paths = waiting and waiting[a.name]
	if type(paths) ~= "table" then return end
	waiting[a.name] = nil
	if next(waiting) == nil then book.waiting[profile] = nil end
	for path, leaf in pairs(Leaves(a)) do
		if paths["#" .. leaf.subject] then
			local to = leaf.default
			if paths[path] ~= nil then
				local ok, value = Fit(a, leaf, paths[path])
				if ok then to = value end
			end
			if to ~= nil then Write(a.db, path, Copy(to)) end
		end
	end
end
Shy:On("SHY_ADDON_LOADED", function(a)
	if a == core or not (ShyCoreDB and a.db) then return end
	local ok, err = pcall(Waiting, a)
	if not ok then geterrorhandler()(err) end
end)
-- Removes the entries of deleted profiles.
Shy:On("SHY_LOGIN", function()
	local book = Book()
	for profile in pairs(book.waiting) do
		if profile ~= P.GLOBAL and not ShyCoreDB.profiles[profile] then book.waiting[profile] = nil end
	end
end)

-- Whether S.Take's `picks` include a subject. Unlike Wanted, what isn't named is included.
local function Picked(picks, key, name)
	if not picks then return true end
	if key == "settings" and type(picks.settings) == "table" then return name == nil or picks.settings[name] ~= false end
	return picks[key] ~= false
end

function S.NameFree(base)
	base = base or "From a friend"
	local name, n = base, 1
	while not P.Free(name) and n < 99 do
		n = n + 1
		name = base .. " " .. n
	end
	return name
end

function S.Counted(plan, picks)
	local n = 0
	for _, group in ipairs(plan.groups) do
		if group.key ~= "settings" or not (picks and type(picks.settings) == "table") then
			if Picked(picks, group.key) then n = n + group.n end
		else
			for _, part in ipairs(group.parts) do
				if not part.waits and Picked(picks, "settings", part.name) then n = n + part.n end
			end
		end
	end
	return n
end

-- The record for S.Back, saved in ShyCoreDB.share.back:
--   mode      "code" or "here"
--   from, to  the profile before, and the new profile (a code) or the one the settings came from
--   worn      the profile in use after the take
--   look, kept, places, shows   the look, positions and rules before
--   out       the pieces that were out of ShyDock's cooldown manager, or nil if the take didn't change that
--   set       { [addon] = { [path] = the saved value before, or false, ["#" .. path] = true if there was none } }
--   seen      { [addon] = { [path] = the value the settings entry showed before } }
--   parts     { [addon] = whether it was on }
--   layout    { was = key of the layout before, made = key of the new one }, console = ShyDock's layout before, or false
--   reload    whether the take needed a reload. shown: the window has opened once after it (ShareWindow.lua).
function S.Take(plan, picks, name, rest)
	if InCombatLockdown() then return false, S.WHY.fight end
	if #plan.problems > 0 and not rest then return false, plan.problems[1] end
	Fresh()
	local todo = plan.todo
	-- Checked before anything changes.
	local layouts = todo.layout and Picked(picks, "layout") and Shy.Layouts or nil
	if layouts then
		local ok, why = layouts.Able()
		if not ok then return false, why end
	end
	local code = plan.mode == "code"
	if code then
		name = P.Free(name)
		if not name then return false, S.WHY.name end
	end
	-- Closing setup before Finish undoes its choices. They must not end up in the new profile or in `back`.
	if Shy.Setup and Shy.Setup.IsOpen and Shy.Setup.IsOpen() then Shy.Setup.Close() end
	local back = { mode = plan.mode, from = P.Current(), to = code and name or plan.from, at = time(), set = {}, seen = {}, parts = {} }
	local looks, places = todo.look and Picked(picks, "look"), todo.places and Picked(picks, "places")
	local shows = todo.shows and Picked(picks, "settings", SHOWS)
	-- Going back from a code restores a whole profile, so all of these are saved whatever was picked.
	if code or looks then back.look, back.kept = Look.Of(core.db), Look.Kept(core.db) end
	if code or places then back.places = Shy.HUD.Places() end
	if (code or shows) and Shy.Visible then back.shows = Shows.Of(core.db) end
	-- P.Create copies the current settings into the new profile and switches to it.
	if code then
		P.Create(name)
		local waiting = {}
		for addon, paths in pairs(todo.wait) do
			if Picked(picks, "settings", addon) then
				local kept = Shy.CopyTable(paths)
				for _, subject in ipairs(S.SUBJECTS) do
					if plan.pack.has[subject.key] and Picked(picks, subject.key) then kept["#" .. subject.key] = true end
				end
				waiting[addon] = kept
			end
		end
		if next(waiting) then Book().waiting[name] = waiting end
	end
	back.worn = P.Current()
	local reload, written = false, {}
	Shy.Settings.Batch(function()
		for addon, changes in pairs(todo.set) do
			local a = Named(addon)
			for _, change in ipairs(changes) do
				if a and Picked(picks, change.leaf.subject, addon) then
					back.set[addon], back.seen[addon] = back.set[addon] or {}, back.seen[addon] or {}
					local was = Read(a.db, change.path)
					if was == nil then
						back.set[addon][change.path], back.set[addon]["#" .. change.path] = false, true
					else
						back.set[addon][change.path] = Copy(was)
					end
					if change.leaf.row then back.seen[addon][change.path] = Copy(Now(a, change.leaf)) end
					if Put(a, change.leaf, change.to) then written[a] = true end
				end
			end
		end
	end)
	for a in pairs(written) do
		Apply(a)
		reload = true
	end
	-- The Edit Mode layout before the positions, because positions are saved per Edit Mode layout.
	if layouts then
		local want, was = todo.layout, layouts.Active()
		local ok, _, key
		if want.preset then
			ok = layouts.Switch(want.preset, "share")
		else
			ok, _, key = layouts.Import(want.layout, layouts.NameFree(want.name) or want.name, want.kind, "share")
		end
		if ok then
			back.layout = { was = was and was.key or false, made = key or false }
			local now, moments = layouts.Active(), Shy.Moments
			if want.moment and moments and now and now.key then moments.Set(now.key, want.moment) end
		end
	end
	if looks then Look.Wear(todo.look) end
	if places then
		if todo.out then
			back.out = Shy.Console.PiecesOut() or {}
			Shy.Console.TakeOut(todo.out)
		end
		Shy.HUD.PutPlaces(todo.places)
	end
	if shows then Shows.Put(todo.shows) end
	if Picked(picks, "parts") then
		for _, part in ipairs(todo.parts) do
			back.parts[part.name] = not part.on
			if Switch(part.name, part.on) then reload = true end
		end
	end
	local words = "Your new setup is on. Reload to finish."
	if todo.console and Picked(picks, "console") then
		local now = Layout()
		-- SetLayout shows the reload prompt itself, with `words`.
		if Shy.Console.SetLayout(todo.console.style, todo.console.size, todo.console.grow, words) then
			back.console = now or false
			reload = true
		end
	end
	back.reload = reload or nil
	Book().back[P.Character()] = back
	if reload then Shy.Reload(words) end
	Shy:Fire("SHY_SHARE")
	return true, reload
end

-- Whether another character uses a profile.
local function Shared(profile)
	local me = P.Character()
	for character, used in pairs(ShyCoreDB.uses or {}) do
		if used == profile and character ~= me then return true end
	end
	return false
end

function S.Back()
	local back = S.Trying()
	if not back then return false, S.WHY.nothing end
	Fresh()
	if InCombatLockdown() then return false, S.WHY.fight end
	local code = back.mode == "code"
	if code and back.from ~= P.GLOBAL and not ShyCoreDB.profiles[back.from] then return false, S.WHY.gone end
	local layouts = back.layout and Shy.Layouts or nil
	if layouts then
		local ok, why = layouts.Able()
		if not ok then return false, why end
	end
	local raw = { n = 0 }
	-- The Edit Mode layout before the profile, because positions are saved per Edit Mode layout. A layout you renamed
	-- since has another key, so it isn't found and stays.
	if layouts then
		local made = back.layout.made and layouts.Find(back.layout.made)
		local was = back.layout.was and layouts.Find(back.layout.was)
		if made then
			layouts.Delete(made.index, was and was.key or nil)
		elseif was then
			layouts.Switch(was.index, "share")
		end
	end
	-- These go through their setters, so they show at once. The saved values follow below.
	if back.look then Look.Wear((Look.Fit(back.look))) end
	if back.kept then Look.Keep(core.db, back.kept) end
	if back.out then Shy.Console.TakeOut(back.out) end
	if back.places then Shy.HUD.PutPlaces(back.places) end
	if back.shows then Shows.Put((Shows.Todo(back.shows))) end
	if code then
		Shy.Settings.Batch(function()
			P.Wear(back.from, function(a, settings) Lay(a, settings, back, raw) end)
		end)
		-- The code's profile is deleted, unless another character uses it now.
		if back.to and back.to ~= back.from and not Shared(back.to) then
			P.Delete(back.to)
			Book().waiting[back.to] = nil
		end
	else
		local written = {}
		Shy.Settings.Batch(function()
			for addon, paths in pairs(back.set) do
				local a = Named(addon)
				local leaves = a and a.db and Leaves(a) or {}
				local seen = back.seen and back.seen[addon] or {}
				for path, was in pairs(paths) do
					local leaf = path:sub(1, 1) ~= "#" and leaves[path]
					if leaf then
						-- First through its settings entry, then the exact saved value.
						if seen[path] ~= nil then
							if Put(a, leaf, seen[path]) then written[a] = true end
						else
							written[a] = true
						end
						if paths["#" .. path] then Write(a.db, path, nil) else Write(a.db, path, Copy(was)) end
					end
				end
			end
		end)
		for a in pairs(written) do
			Apply(a)
			raw.n = raw.n + 1
		end
	end
	for name, on in pairs(back.parts or {}) do
		if Switch(name, on) then raw.n = raw.n + 1 end
	end
	local words = "Your setup is back. Reload to finish."
	local reload = raw.n > 0 or back.reload == true
	if back.console ~= nil then
		local console = Shy.Console
		local done
		if back.console then
			done = console.SetLayout(back.console.style, back.console.size, back.console.grow, words)
		else
			done = console.LayoutBack()
		end
		reload = reload or done == true
	end
	Book().back[P.Character()] = nil
	if reload then Shy.Reload(words) end
	Shy:Fire("SHY_SHARE")
	return true, reload
end
