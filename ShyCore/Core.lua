-- ShyCore: addon registration, the message bus, profiles, addon messages and loading the other addons.
-- It loads first, so nothing here may use another ShyCore file while it loads.
--
-- In an addon's .toc:   ## Dependencies: ShyCore
--
--   local T = Shy:NewAddon(..., {
--       suffix = "Tip",                         -- shown as "Shy" + "Tip"
--       icon = "Interface\\AddOns\\ShyTip\\Media\\ShyTip",            -- the start of its art files' names
--       smallIcon = "Interface\\AddOns\\ShyTip\\Media\\ShyTipSmall",  -- round, for a minimap button or a notice
--       mark = ...,                             -- its icon in lists and chat (icon .. "Mark" if nil)
--       category = "interface",                 -- its list group when the .toc has no X-Shy-Group (Shy.GroupOf)
--       tagline = "...",                        -- optional; the .toc's Notes (without the slash command) if nil
--       savedVariables = "ShyTipDB",            -- optional; becomes T.db with defaults merged in
--       defaults = { ... },
--       keep = { key = true },                  -- optional; saved keys that are account-wide, not per profile
--       share = { settings = "size look", mine = "names" },   -- optional; settings a share code carries (Share.lua).
--                                               -- One not named is never shared
--       rest = { enabled = false },             -- optional; how to turn off without a reload (see "Asleep" below)
--       before = { enabled = true },            -- optional; for characters set up long ago (see "Carried over" below)
--       recommend = function() return { ... } end,   -- optional; settings recommended since, offered to
--                                               -- existing profiles (Recommend.lua)
--   })
--   function T:OnSleep() end  T:OnWake()        -- optional; extra work when turned off or on without a reload
--   function T:OnLoad() end                     -- ADDON_LOADED; T.db is ready
--   function T:OnLogin() end                    -- PLAYER_LOGIN
--   function T:OnComm(msg, sender, channel) end -- from another player's copy of this addon
--   function T:OnBNComm(msg, gameAccountID) end -- the same over Battle.net
--   function T:OpenWindow() end                 -- optional; opened from the minimap menu and the /shy window
--   T.menuRows = { { "Dungeons", glyph = "sword", open = fn } }   -- optional; more rows for the minimap menu.
--                                               -- glyph: a UI.MenuGlyph name
--
--   T:Print(msg)   T:ResetDB()   T:SendComm(msg, channel, target)   T:SendBNComm(msg, gameAccountID)
--   T:Once(flag, fn)                            -- fn(settings) once per account, on T.db and every profile's copy;
--                                               -- `flag` must be named in `keep`
--   T:With(name, load, login)                   -- work that needs another addon, run once that one is loaded
--   T:Settings(list)   T:Command(word, help, fn)   T:OpenOptions()   -- settings and /shy commands (Hub.lua)
--   Shy:On(event, fn)   Shy:Off(event, fn)   Shy:Fire(event, ...)
--   Shy:OnFor(event, key, fn)   Shy:OffFor(event, key, fn)   -- only when the event's first value is `key`
--   Shy:After(event, fn)                        -- runs after all the event's other listeners
--   Shy.WhenSeen(region, key, fn)   Shy.EachSeen(set, fn)   -- see "Out of sight" below
--   Shy.Profiles                               -- see "Profiles" below
--   Shy.Hold(setting, value)                    -- see "Game settings an addon holds" below
--   Shy.Plural(noun)   Shy.Count(n, noun)       -- "Stranglethorn Tigresses", "3 wolves"
--   Shy.Advise(topic, fn)                       -- see "Advice" below
--
-- Bus events: SHY_ADDON_LOADED (addon), SHY_LOGIN, SHY_COMM (addon, msg, sender, channel),
-- SHY_BN_COMM (addon, msg, gameAccountID), SHY_THEME (the theme changed, Theme.lua),
-- SHY_SLEPT (addon) when one is turned off without a reload, SHY_JOINED when one is turned on,
-- SHY_SPLASH_OVER when the login splash has ended (Brand.lua).

local CORE = ...
Shy = {}
local Shy = Shy

local GetMeta = C_AddOns.GetAddOnMetadata

Shy.MEDIA = "Interface\\AddOns\\ShyCore\\Media\\"
Shy.FONT = Shy.MEDIA .. "LilitaOne.ttf"             -- titles; Latin only, so never for text a player typed
-- The rounded and text fonts cover Latin, Cyrillic, Greek, Thai, symbols and emoji, but not Chinese or Korean.
Shy.FONT_ROUNDED = Shy.MEDIA .. "NunitoExtraBold.ttf" -- player names and numbers
Shy.FONT_TEXT = Shy.MEDIA .. "NunitoSansText.ttf"   -- running text (chat); Shy.UI.TextFont picks the weight
Shy.FONT_TEXT_LARGE = Shy.MEDIA .. "NunitoSansTextLarge.ttf" -- a lighter weight for sizes 16 and up
-- Small numbers and keys on icons, where 3, 6, 8 and 9 must stay easy to tell apart. Latin only.
Shy.FONT_NUMBER = Shy.MEDIA .. "AtkinsonHyperlegibleNext-Bold.ttf"
Shy.ICON = Shy.MEDIA .. "ShyCore"
Shy.SMALL_ICON = Shy.MEDIA .. "ShyRound"
Shy.COMM_PREFIX = "Shy"
-- How far our art reaches past three of the game's frames, set by the addon that skins each and read by ShyDock.
-- Shy.wings.chat / .meter / .tracker = { left, top, right, bottom }, negative when inside, nil while unskinned.
-- The tracker's top has the opposite sign: how far the art starts below the frame's top.
-- Shy.wings.chatColumn: the extra reach at the left while the game's chat button column always shows. 0 or nil without it.
Shy.wings = {}
Shy.addons = {}   -- by suffix
Shy.order = {}    -- in load order
local byName = {}

-- Words

-- English plurals, by the last word of a name, or the one before "of" ("Sister of Pain").
local PLURAL = {
	irregular = { man = "men", woman = "women", child = "children", person = "people", foot = "feet", tooth = "teeth",
		goose = "geese", mouse = "mice", louse = "lice", ox = "oxen", die = "dice", leaf = "leaves", loaf = "loaves",
		thief = "thieves", wolf = "wolves", elf = "elves", dwarf = "dwarves", half = "halves", calf = "calves",
		self = "selves", shelf = "shelves", sheaf = "sheaves", scarf = "scarves", knife = "knives", wife = "wives",
		life = "lives", hoof = "hooves", staff = "staves", cactus = "cacti", fungus = "fungi", larva = "larvae" },
	same = { deer = true, sheep = true, fish = true, moose = true, bison = true, swine = true, trout = true,
		salmon = true, cod = true, species = true, series = true, aircraft = true, offspring = true },
	-- Ends in "man" but isn't one ("Shamans", not "Shamen").
	mans = { human = true, shaman = true, talisman = true, caiman = true, cayman = true, german = true },
	-- "ch" sounds like "k", so they take "s" ("Matriarchs").
	harsh = { monarch = true, matriarch = true, patriarch = true, stomach = true, epoch = true, eunuch = true },
	-- "o" words that take "es".
	oes = { hero = true, potato = true, tomato = true, echo = true, torpedo = true, volcano = true, veto = true },
}

local function PluralWord(word)
	local low = word:lower()
	local out = PLURAL.irregular[low]
	if PLURAL.same[low] then
		out = low
	elseif not out and low:sub(-3) == "man" and not PLURAL.mans[low] then
		out = low:sub(1, -4) .. "men"
	elseif not out and (low:match("[sxz]$") or low:match("[cs]h$")) and not PLURAL.harsh[low] then
		out = low .. "es"
	elseif not out and low:match("[^aeiou]y$") then
		out = low:sub(1, -2) .. "ies"
	elseif not out and PLURAL.oes[low] then
		out = low .. "es"
	elseif not out then
		out = low .. "s"
	end
	-- Keeps the word's capitals: "Watchmen", "WOLVES".
	if word == word:upper() and word ~= low then return out:upper() end
	if word:sub(1, 1) ~= low:sub(1, 1) then return out:sub(1, 1):upper() .. out:sub(2) end
	return out
end

-- "Stranglethorn Tigress" -> "Stranglethorn Tigresses", "Defias Watchman" -> "Defias Watchmen",
-- "Sister of Pain" -> "Sisters of Pain".
function Shy.Plural(noun)
	if type(noun) ~= "string" or noun == "" then return noun end
	local head, tail = noun:match("^(.-)( of .*)$")
	if not head or head == "" then head, tail = noun, "" end
	local before, last = head:match("^(.-)([%a']+)$")
	if not last then return noun end
	return before .. PluralWord(last) .. tail
end

-- "1 wolf", "3 wolves". `many` is the plural to use when the rules above get it wrong.
function Shy.Count(n, noun, many)
	return n .. " " .. (n == 1 and noun or many or Shy.Plural(noun))
end

-- Screen pixels per UI unit at a region's scale, for pixel-exact art (also UI.Per). nil while the scale is secret or 0.
function Shy.Per(region)
	local scale = region and region:GetEffectiveScale()
	if not scale or issecretvalue(scale) or scale <= 0 then return nil end
	return scale / PixelUtil.GetPixelToUIUnitFactor()
end

-- A frame's opacity with its parents' included. nil when it's secret.
function Shy.Alpha(frame)
	local alpha = frame:GetEffectiveAlpha()
	if alpha == nil or issecretvalue(alpha) then return nil end
	return alpha
end

-- Tables

-- Reuses tables instead of making new ones (Shy.Pool). A cache that compares tables by identity can't tell when
-- one was reused for something else, so each table has a turn: a count that goes up on every reuse. Save the turn
-- with the table and check it with Same.
--   local pool = Shy.Pool.New(most[, reset])   keeps up to `most` tables (32); reset(t) clears a reused one (wipe)
--   pool:Get() -> t    pool:Put(t) -> false if it was already in or the pool is full    pool:Size()    pool:Clear()
--   Shy.Pool.Turn(t)          the table's turn now
--   Shy.Pool.Touch(t)         call it after changing a table's content yourself: its turn goes up
--   Shy.Pool.Same(t, turn)    true while t hasn't been reused or touched since that turn
do
	local turns = setmetatable({}, { __mode = "k" })
	local Pool, Each = {}, {}
	Each.__index = Each
	Shy.Pool = Pool
	function Pool.Turn(t) return turns[t] or 0 end
	function Pool.Touch(t)
		if type(t) == "table" then turns[t] = (turns[t] or 0) + 1 end
	end
	function Pool.Same(t, turn) return turn ~= nil and (turns[t] or 0) == turn end
	function Pool.New(most, reset)
		return setmetatable({ most = most or 32, reset = reset or wipe, free = {}, idle = {}, n = 0 }, Each)
	end
	function Each:Get()
		local n = self.n
		if n == 0 then return {} end
		local t = self.free[n]
		self.free[n], self.idle[t], self.n = nil, nil, n - 1
		self.reset(t)
		turns[t] = (turns[t] or 0) + 1
		return t
	end
	function Each:Put(t)
		if type(t) ~= "table" or self.idle[t] or self.n >= self.most then return false end
		self.n = self.n + 1
		self.free[self.n], self.idle[t] = t, true
		return true
	end
	function Each:Size() return self.n end
	function Each:Clear()
		wipe(self.free)
		wipe(self.idle)
		self.n = 0
	end
end

function Shy.CopyTable(t)
	local out = {}
	for k, v in pairs(t) do out[k] = type(v) == "table" and Shy.CopyTable(v) or v end
	return out
end

function Shy.MergeDefaults(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			Shy.MergeDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

-- Clocks

-- Times our handlers by name, for ShyMonitor to show. A handler's time includes everything it calls, other addons too.
--   Shy.Clocked(name, fn) -> fn wrapped in a timer. "group: what it does" as the name sorts it under that group.
--   Shy.Clock(name[, addon]) -> the clock itself;  clock:Lap(ms[, kb]) adds a run you timed yourself
--   Shy.Clocks() -> every clock by name;  Shy.ClocksSince() -> GetTime() of the last reset
--   Shy.ResetClocks()
--   Shy.ClockDetail(on) -> on:  also counts the memory each run uses, and times each bus listener by itself.
--                            nil only asks. Off unless the monitor needs it, since it makes every call slower.
--   Shy.ClockMeasure(name, runs, done) -> true:  runs the next `runs` calls through C_AddOnProfiler.MeasureCall,
--                            then calls done(results). false when nothing by that name can be measured.
--   Shy.AddonOf(level) -> the Shy addon whose file is `level` calls up (1: the caller), "ShyCore" if none is
-- A clock: { name, addon, group, where, calls, ms, most, mostAt, kb, collected }. most: the slowest run in ms.
-- collected: runs during which garbage collection ran, so their memory couldn't be counted.
local clocks, clockedAt = {}, GetTime()
Shy.clocks = clocks
local detail = false
-- One per wrapped handler: { clock, fn, run }. The wrapper calls `run`, so detail and measuring can swap it.
local slots = setmetatable({}, { __mode = "k" })

-- Returns the addon and "File.lua:line" that called. Level 1 is the function that called Caller, 2 the one above it.
local function Caller(level)
	local line = debugstack(level + 1, 1, 0)
	-- In combat, tainted code gets a secret stack.
	if issecretvalue(line) or not line then return "ShyCore", nil end
	-- Matches both forms: `[...File.lua]:12:` and `File.lua"]:12:`.
	local file, at = line:match("([%w_]+%.lua)[%]\"]*:(%d+)")
	return line:match("AddOns[/\\](Shy[%w_]*)[/\\]") or "ShyCore", file and (file .. ":" .. at) or nil
end
function Shy.AddonOf(level)
	return (Caller((level or 1) + 1))
end
local Entry = {}
Entry.__index = Entry
-- Without `addon` it's read from the stack, so call this straight from a Shy.* function, never in a tail call.
local function Clock(name, addon)
	local clock = clocks[name]
	if not clock then
		local from, where = Caller(3)
		clock = setmetatable({ name = name, addon = addon or from, where = not addon and where or nil,
			group = name:match("^(.-):") or name:match("^[%w_]+") or name,
			calls = 0, ms = 0, most = 0, mostAt = 0, kb = 0, collected = 0 }, Entry)
		clocks[name] = clock
	end
	return clock
end
-- Records hitches: a clocked call that took HITCH.item ms or more, and a whole frame of HITCH.frame ms or more
-- (rendering included). A frame's note has its largest clocked call and how much memory changed. When memory
-- dropped and no call was large, the hitch was garbage collection.
--   Shy.Spike(what, ms[, note])   records one      Shy.ResetSpikes()
--   Shy.Spikes() -> list, total   newest first, each { at, what, ms, note }; total counts dropped ones too
--   Shy.HITCH = { item, frame, keep }   the two limits in ms, and how many are kept
local HITCH = { item = 8, frame = 50, keep = 40 }
Shy.HITCH = HITCH
local spikes, spiked, spikeTotal = {}, 0, 0
local worst, worstMs = nil, 0   -- the largest clocked call since the last frame began
-- Call Shy.Excuse() from inside work that is slow on purpose, like the monitor reading every addon's memory. Neither
-- that call nor its frame counts as a hitch.
local excused = false
function Shy.Excuse() excused = true end
function Shy.Spike(what, ms, note)
	spiked = spiked % HITCH.keep + 1
	spikeTotal = spikeTotal + 1
	local entry = spikes[spiked]
	if not entry then
		entry = {}
		spikes[spiked] = entry
	end
	entry.at, entry.what, entry.ms, entry.note = GetTime(), what, ms, note
end
function Shy.Spikes()
	local out, size = {}, #spikes
	for back = 0, size - 1 do out[back + 1] = spikes[(spiked - 1 - back) % size + 1] end
	return out, spikeTotal
end
function Shy.ResetSpikes()
	wipe(spikes)
	spiked, spikeTotal = 0, 0
end
do
	local watch = CreateFrame("Frame")
	local last, heap, skip = debugprofilestop(), collectgarbage("count"), true
	-- The first frame after a loading screen is skipped: it's always long.
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	watch:RegisterEvent("PLAYER_LEAVING_WORLD")
	watch:SetScript("OnEvent", function() skip = true end)
	watch:SetScript("OnUpdate", function()
		local now, size = debugprofilestop(), collectgarbage("count")
		if skip then
			skip = false
		elseif now - last >= HITCH.frame and not excused then
			Shy.Spike("frame", now - last, ("largest call: %s, %.1f ms; memory %+.0f KB%s"):format(
				worst and worst.name or "none", worstMs, size - heap, size < heap and " (cleaned up)" or ""))
		end
		last, heap, worst, worstMs, excused = now, size, nil, 0, false
	end)
end

local function Took(clock, from, ...)
	local took = debugprofilestop() - from
	clock.calls, clock.ms = clock.calls + 1, clock.ms + took
	if took > clock.most then clock.most, clock.mostAt = took, GetTime() end
	if took > worstMs then worst, worstMs = clock, took end
	if took >= HITCH.item and not excused then Shy.Spike(clock.name, took) end
	return ...
end
local function Made(clock, heap, ...)
	local made = collectgarbage("count") - heap
	if made < 0 then clock.collected = clock.collected + 1 else clock.kb = clock.kb + made end
	return ...
end
local function Detailed(slot)
	local clock, fn = slot.clock, slot.fn
	return function(...) return Made(clock, collectgarbage("count"), fn(...)) end
end
local timed = setmetatable({}, { __mode = "k" })   -- wrapped handlers, which the census below skips
function Shy.Clocked(name, fn)
	local clock = Clock(name)
	local slot = { clock = clock, fn = fn }
	slot.run = detail and Detailed(slot) or fn
	slots[slot] = true
	local run = function(...) return Took(clock, debugprofilestop(), slot.run(...)) end
	timed[run] = true
	return run
end

-- The census finds handlers nobody wrapped in a clock. While it's on, any script in SCRIPTS that a Shy file sets is
-- timed under the line that set it ("unclocked: ShyDock/Move.lua:295 OnUpdate"). It hooks SetScript for every frame
-- in the game, so it's off by default and runs for one session only, from the next reload.
--   Shy.SetCensus(on)   asks for it at the next reload, or takes that back      Shy.Census() -> whether it's on now
-- Scripts ShyCore's files set while loading are missed: they run before it starts.
-- WIDGETS has no EditBox: creating one, even hidden, takes the keyboard focus.
-- DEEP: how many calls up the stack to look. KEPT: how many unreadable stacks to save.
local census = { on = false, SCRIPTS = { OnUpdate = true, OnEvent = true, OnClick = true, OnMouseUp = true, OnMouseDown = true,
	OnValueChanged = true, OnEnter = true, OnLeave = true }, DEEP = 6, KEPT = 12,
	WIDGETS = { "Frame", "Button", "CheckButton", "StatusBar", "ScrollFrame", "Slider" } }
function Shy.Census() return census.on end
function Shy.SetCensus(on)
	if not ShyCoreDB then return end
	ShyCoreDB.census = on and true or nil
	if not on then ShyCoreDB.censusUnread = nil end
end
-- Returns the addon, file and line of the nearest file on the stack, or nil if that file isn't a Shy addon's.
function census.Setter(stack)
	for line in stack:gmatch("[^\n]+") do
		local path = line:match("Interface[/\\]([^%]\":<>]-%.lua)")
		if path then
			local addon, file = path:match("^AddOns[/\\](Shy[%w_]*)[/\\](.+)$")
			if not addon then return nil end
			return addon, (file:gsub("\\", "/")), line:match("%.lua[%]\"]*:(%d+)") or "?"
		end
	end
end
-- Runs after every SetScript. Sets an unwrapped script of ours again, wrapped.
function census.Set(frame, script, fn)
	if census.setting or not census.SCRIPTS[script] or type(fn) ~= "function" or timed[fn] then return end
	local run = census.runs[fn]
	if not run then
		local stack = debugstack(2, census.DEEP, 0)
		-- Secret when tainted code set the script in combat.
		if issecretvalue(stack) or not stack then return end
		local addon, file, line = census.Setter(stack)
		if not addon then
			-- Saves the first few stacks that name no file, or that have a Shy file further up, to look into later.
			local unread = census.unread
			if unread and #unread < census.KEPT and (stack:find("AddOns[/\\]Shy") or not stack:find("Interface[/\\]")) then
				unread[#unread + 1] = script .. "\n" .. stack
			end
			return
		end
		local clock = Clock(("unclocked: %s/%s:%s %s"):format(addon, file, line, script), addon)
		run = function(...) return Took(clock, debugprofilestop(), fn(...)) end
		census.runs[fn], timed[run] = run, true
	end
	census.setting = true
	pcall(frame.SetScript, frame, script, run)
	census.setting = false
end
function census.Start()
	if census.on then return end
	-- Function -> its wrapper. The wrapper refers back to the function, so with weak keys alone neither would be freed.
	census.on, census.runs = true, setmetatable({}, { __mode = "kv" })
	census.unread = {}
	if ShyCoreDB then ShyCoreDB.censusUnread = census.unread end
	local seen = {}
	for _, kind in ipairs(census.WIDGETS) do
		-- Only needed for its method table.
		local probe = CreateFrame(kind)
		probe:Hide()
		probe:EnableMouse(false)
		local meta = getmetatable(probe)
		local index = meta and meta.__index
		if type(index) == "table" and not seen[index] then
			seen[index] = true
			hooksecurefunc(index, "SetScript", census.Set)
		end
	end
end
Shy.census = census
function Shy.Clock(name, addon)
	local clock = Clock(name, addon)   -- not a tail call, or Caller would read the wrong level
	return clock
end

-- TooltipDataProcessor.AddTooltipPostCall with a clock around it.
--   Shy.OnTip(kind, name, fn)   kind: an Enum.TooltipDataType, or TooltipDataProcessor.AllTypes
function Shy.OnTip(kind, name, fn)
	local label = "tip lines: " .. name
	Clock(label, Shy.AddonOf(2))   -- made first, for the calling addon; Clocked reuses it
	TooltipDataProcessor.AddTooltipPostCall(kind, Shy.Clocked(label, fn))
end
function Entry:Lap(took, made)
	self.calls, self.ms = self.calls + 1, self.ms + took
	if took > self.most then self.most, self.mostAt = took, GetTime() end
	if took > worstMs then worst, worstMs = self, took end
	if made then
		if made < 0 then self.collected = self.collected + 1 else self.kb = self.kb + made end
	end
end
function Shy.Clocks() return clocks end
function Shy.ClocksSince() return clockedAt end

function Shy.ResetClocks()
	for _, clock in pairs(clocks) do
		clock.calls, clock.ms, clock.most, clock.mostAt, clock.kb, clock.collected = 0, 0, 0, 0, 0, 0
	end
	clockedAt = GetTime()
end

function Shy.ClockDetail(on)
	if on == nil then return detail end
	on = on and true or false
	if on ~= detail then
		detail = on
		for slot in pairs(slots) do
			if not slot.measuring then slot.run = on and Detailed(slot) or slot.fn end
		end
	end
	return detail
end

-- False for clocks with no wrapped handler: the ones timed with Lap, and the bus's.
function Shy.ClockMeasurable(name)
	local clock = clocks[name]
	if not clock then return false end
	for slot in pairs(slots) do
		if slot.clock == clock then return true end
	end
	return false
end

local function Kept(list, result, ...)
	list[#list + 1] = result
	return ...
end
function Shy.ClockMeasure(name, runs, done)
	local clock, results, left, mine = clocks[name], {}, runs, {}
	if not clock then return false end
	for slot in pairs(slots) do
		if slot.clock == clock and not slot.measuring then mine[#mine + 1] = slot end
	end
	if #mine == 0 then return false end
	local function Restore()
		for _, slot in ipairs(mine) do
			slot.measuring = nil
			slot.run = detail and Detailed(slot) or slot.fn
		end
		done(results)
	end
	for _, slot in ipairs(mine) do
		local fn = slot.fn
		slot.measuring = true
		slot.run = function(...)
			if left <= 0 then return fn(...) end
			left = left - 1
			if left == 0 then
				return Kept(results, C_AddOnProfiler.MeasureCall(fn, ...)), Restore()
			end
			return Kept(results, C_AddOnProfiler.MeasureCall(fn, ...))
		end
	end
	return true
end

-- The bus. On and Off replace an event's list instead of changing it, so a Fire in progress keeps the list it
-- started with and doesn't need a copy.
local listeners = {}
local owners = setmetatable({}, { __mode = "k" })   -- listener -> its addon, for the detail clocks
local sites = setmetatable({}, { __mode = "k" })    -- listener -> "File.lua:line"
local afters = {}   -- event -> its Shy:After listeners

-- While addons load after login (LateIn): their SHY_LOGIN listeners, which LateIn calls since that event has passed.
local lateLogin
function Shy:On(event, fn)
	local list = { unpack(listeners[event] or {}) }
	list[#list + 1] = fn
	listeners[event] = list
	owners[fn], sites[fn] = Caller(2)
	if lateLogin and event == "SHY_LOGIN" then lateLogin[#lateLogin + 1] = fn end
	return fn
end

function Shy:Off(event, fn)
	local list = listeners[event]
	if not list then return end
	local kept = {}
	for _, each in ipairs(list) do
		if each ~= fn then kept[#kept + 1] = each end
	end
	listeners[event] = kept
end

-- Like On, but only called when the event's first value is `key` (say, one HUD box). Runs after the On listeners.
local keyed = {}   -- event -> key -> { fn, ... }
function Shy:OnFor(event, key, fn)
	if key == nil then return Shy:On(event, fn) end
	local byKey = keyed[event]
	if not byKey then
		byKey = setmetatable({}, { __mode = "k" })
		keyed[event] = byKey
	end
	local list = { unpack(byKey[key] or {}) }
	list[#list + 1] = fn
	byKey[key] = list
	owners[fn], sites[fn] = Caller(2)
	if not listeners[event] then listeners[event] = {} end   -- Fire skips an event with no list
	return fn
end

-- Like On, but runs after all the event's other listeners.
function Shy:After(event, fn)
	local list = { unpack(afters[event] or {}) }
	list[#list + 1] = fn
	afters[event] = list
	owners[fn], sites[fn] = Caller(2)
	if not listeners[event] then listeners[event] = {} end   -- as in OnFor
	return fn
end

function Shy:OffFor(event, key, fn)
	local byKey = keyed[event]
	local list = byKey and key ~= nil and byKey[key]
	if not list then return end
	local kept = {}
	for _, each in ipairs(list) do
		if each ~= fn then kept[#kept + 1] = each end
	end
	byKey[key] = #kept > 0 and kept or nil
end

-- One listener's error never stops the others. An event's listeners are timed together as "bus EVENT". With
-- ClockDetail on, each On and After listener is also timed separately, as "bus EVENT → Addon File.lua line".
local busClocks, busBy = {}, {}
local function FireFor(event, ...)
	local byKey = keyed[event]
	if not byKey then return end
	local key = ...
	if key == nil or issecretvalue(key) then return end
	local list = byKey[key]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then geterrorhandler()(err) end
	end
end
local function Run(event, list, ...)
	if not detail then
		for i = 1, #list do
			local ok, err = pcall(list[i], ...)
			if not ok then geterrorhandler()(err) end
		end
		return
	end
	local by = busBy[event]
	if not by then
		by = setmetatable({}, { __mode = "k" })   -- listener -> its clock
		busBy[event] = by
	end
	for i = 1, #list do
		local fn = list[i]
		local each = by[fn]
		if not each then
			local addon, site = owners[fn] or "ShyCore", sites[fn]
			each = Clock("bus " .. tostring(event) .. " \226\134\146 " .. addon .. (site and (" " .. (site:gsub(":", " "))) or ""), addon)
			by[fn] = each
		end
		local at, heap = debugprofilestop(), collectgarbage("count")
		local ok, err = pcall(fn, ...)
		Made(each, heap)
		Took(each, at)
		if not ok then geterrorhandler()(err) end
	end
end
function Shy:Fire(event, ...)
	local list = listeners[event]
	if not list then return end
	local clock = busClocks[event]
	if not clock then
		clock = Clock("bus " .. tostring(event), "ShyCore")
		busClocks[event] = clock
	end
	local from = debugprofilestop()
	Run(event, list, ...)
	FireFor(event, ...)
	local after = afters[event]
	if after then Run(event, after, ...) end
	Took(clock, from)
end

-- Advice
--
-- What the addons recommend, as plain data for any other addon or program. The table is a global without the names
-- of these addons, so a reader only needs the topic, and another addon can provide a topic too.
--   AddonAdvice[topic]() -> a table of numbers, strings, booleans and such tables, or nil without advice right now
-- Topics: "route" (ShyQuest, T:Guidance) and "gear" (ShyGear, T:Guidance). A topic is only computed when it's read.
AddonAdvice = AddonAdvice or {}
function Shy.Advise(topic, fn)
	AddonAdvice[topic] = fn
end

-- Out of sight
--
-- Puts off work on hidden things until they show. A theme change then repaints what you can see now, and a closed
-- window when it opens.
--   Shy.WhenSeen(region, key, fn) -> true: it waits, and fn(key) runs once when the region's hidden frame shows.
--                                     false: do the work yourself now. The region is visible, or can't be waited on.
--   Shy.EachSeen(set, fn)   for each region that is a key of `set`: fn(region) now if visible, else when it shows
-- Jobs waiting on one frame run in the order they were added. The same fn and key wait only once, so pass a shared
-- function and put what it needs in the key; a new closure each time is a new job.
-- Nothing ever waits on a protected frame: with an addon's script on it, the game can't show or hide it in combat.
--
-- Sets a gradient without creating color objects. SetGradient copies the numbers, so two colors serve every texture.
--   Shy.Gradient(texture, "HORIZONTAL" or "VERTICAL", r, g, b, a, r2, g2, b2, a2)
do
	local from, to = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)
	function Shy.Gradient(texture, way, r, g, b, a, r2, g2, b2, a2)
		from.r, from.g, from.b, from.a = r, g, b, a or 1
		to.r, to.g, to.b, to.a = r2, g2, b2, a2 or 1
		texture:SetGradient(way, from, to)
	end
end

-- C_ClassColor.GetClassColor, cached because the game makes a new table on every call.
--   Shy.ClassColor(class) -> a shared color object, read only; nil for a secret or unknown class ("MAGE" form)
do
	local cache, missing, missingCount = {}, {}, 0
	function Shy.ClassColor(class)
		if not class or issecretvalue(class) or type(class) ~= "string" then return nil end
		local color = cache[class]
		if color then return color end
		if missing[class] then return nil end
		color = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class) or nil
		if color then
			cache[class] = color
		elseif missingCount < 64 then
			missing[class] = true
			missingCount = missingCount + 1
		end
		return color
	end
end

-- Some frames must never get a script from an addon: the ones the game shows and hides with a secret value, like the
-- aura buttons in its aura containers. With an addon's script on one, the game's SetShown is blocked.
-- While auras are secret, any call into such a frame is an error too. It's "sealed" then: check Shy.Sealed first.
-- Shy.WhenSeen checks it for you and holds the job until auras can be read again.
--   Shy.Scriptless(frame)   marks a frame as one of these      Shy.IsScriptless(frame) -> whether it's marked
--   Shy.Sealed(frame) -> true while calling into it isn't allowed
--   Shy.CanReach(frame) -> whether an addon may call into a frame or region now, marked or not. False for forbidden ones,
--                          and while auras are secret for aura buttons and everything in them. Check it in code that
--                          walks through frames, because those can be anyone's
--   Shy.AnyScriptless() -> false until the first is marked, so hot code can skip the checks
do
	local scriptless = setmetatable({}, { __mode = "k" })
	local any = false
	function Shy.Scriptless(frame) scriptless[frame], any = true, true end
	function Shy.IsScriptless(frame) return scriptless[frame] == true end
	function Shy.AnyScriptless() return any end
	function Shy.Sealed(frame) return scriptless[frame] == true and C_Secrets.ShouldAurasBeSecret() end
	function Shy.CanReach(frame)
		-- IsForbidden returns false for an aura button. Only CanBeAccessedInContext knows about its restriction.
		local forbidden = frame:IsForbidden()
		if issecretvalue(forbidden) or forbidden then return false end
		if not C_Secrets.ShouldAurasBeSecret() then return true end
		local can = frame:CanBeAccessedInContext()
		return not issecretvalue(can) and can
	end
	local kept = setmetatable({}, { __mode = "k" })     -- fn -> key -> true while its job is in `queue`
	local queue = {}                                    -- jobs for sealed frames: { fn, key, fn, key, ... }
	local function Later(fn, key)
		local set = kept[fn]
		if not set then
			set = setmetatable({}, { __mode = "k" })
			kept[fn] = set
		end
		if not set[key] then
			set[key] = true
			queue[#queue + 1] = fn
			queue[#queue + 1] = key
		end
		return true
	end
	local function Freed()
		if #queue == 0 or C_Secrets.ShouldAurasBeSecret() then return end
		local list = queue
		queue = {}
		for i = 1, #list, 2 do
			local fn, key = list[i], list[i + 1]
			local set = kept[fn]
			if set then set[key] = nil end
			local ok, err = pcall(fn, key)
			if not ok then geterrorhandler()(err) end
		end
	end
	local free = CreateFrame("Frame")
	free:RegisterEvent("PLAYER_REGEN_ENABLED")
	free:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	-- A frame later, because the restriction still applies when the event fires.
	free:SetScript("OnEvent", function() if #queue > 0 then C_Timer.After(0, Freed) end end)
	local waits = setmetatable({}, { __mode = "k" })    -- fn -> key -> the frame it waits on now
	local at = setmetatable({}, { __mode = "k" })       -- hidden frame -> its jobs: { fn, key, fn, key, ... }
	local hooked = setmetatable({}, { __mode = "k" })   -- frame -> true: OnShow is hooked; false: it can't be
	local function Shown(frame)
		local list = at[frame]
		if not list then return end
		at[frame] = nil
		for i = 1, #list, 2 do
			local fn, key = list[i], list[i + 1]
			local waiting = waits[fn]
			if waiting and waiting[key] then
				waiting[key] = nil
				local ok, err = pcall(fn, key)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
	-- Shut returns the nearest hidden frame: this one or a parent. nil if none is, or if one's state is secret.
	-- A look change asks this for every part of a window, so the answer is cached for each frame on the way up. It
	-- counts only during the same screen frame (foundAt) and while that parent is still hidden.
	-- The caches are never wiped: refilling a wiped table allocates.
	local found = setmetatable({}, { __mode = "kv" })    -- frame -> the hidden frame found above it
	local foundAt = setmetatable({}, { __mode = "k" })   -- frame -> GetTime() when it was found
	local path = {}
	local function Shut(frame)
		local now = GetTime()
		local f, n, shut = frame, 0, nil
		while f do
			local known = foundAt[f] == now and found[f]
			if known then
				local shown = known:IsShown()
				if not issecretvalue(shown) and not shown then
					shut = known
					break
				end
			end
			local shown = f:IsShown()
			if issecretvalue(shown) then break end
			if not shown then
				shut = f
				break
			end
			n = n + 1
			path[n] = f
			f = f:GetParent()
		end
		for i = 1, n do
			if shut then found[path[i]], foundAt[path[i]] = shut, now end
			path[i] = nil
		end
		return shut
	end
	function Shy.WhenSeen(region, key, fn)
		local waiting = waits[fn]
		-- Already waiting on a frame that's still hidden.
		local was = waiting and waiting[key]
		if was then
			local shown = was:IsShown()
			if not issecretvalue(shown) and not shown then return true end
		end
		-- Textures and font strings use their parent frame. They have HookScript too, but with a script on one the client
		-- rejects Blizzard's SetShown(secret) on it, as for the shield on a cast bar. Only frames have RegisterEvent.
		-- A font object has no parent, so there's nothing to wait for.
		local frame = region
		local hidden = C_Secrets.ShouldAurasBeSecret()
		if frame and not frame.RegisterEvent then
			local up = frame.GetParent
			if not up then return false end
			if hidden then
				-- A region on a sealed frame can refuse calls too.
				local ok, parent = pcall(up, frame)
				if not ok then return Later(fn, key) end
				frame = parent
			else
				frame = up(frame)
			end
		end
		if not frame then return false end
		if hidden and scriptless[frame] then return Later(fn, key) end
		local visible = frame:IsVisible()
		if issecretvalue(visible) or visible then
			if waiting then waiting[key] = nil end
			return false
		end
		local shut = Shut(frame)
		-- Can't hook a scriptless frame, so wait on a hidden parent above it.
		while shut and scriptless[shut] do shut = Shut(shut:GetParent()) end
		if not shut then return false end
		local can = hooked[shut]
		if can == false then return false end
		if not can then
			if shut:IsProtected() or not pcall(shut.HookScript, shut, "OnShow", Shown) then
				hooked[shut] = false
				return false
			end
			hooked[shut] = true
		end
		if not waiting then
			waiting = setmetatable({}, { __mode = "kv" })
			waits[fn] = waiting
		end
		if waiting[key] == shut then return true end
		waiting[key] = shut
		local list = at[shut]
		if not list then
			list = {}
			at[shut] = list
		end
		list[#list + 1] = fn
		list[#list + 1] = key
		return true
	end
	function Shy.EachSeen(set, fn)
		for region in pairs(set) do
			if not Shy.WhenSeen(region, region, fn) then fn(region) end
		end
	end
end

-- Facts
--
-- Your money, spells and realm, read once and cached for every addon. Use the bus events below instead of the game's
-- PLAYER_MONEY and SPELLS_CHANGED, which also fire when nothing you care about changed.
--   Shy.Money() -> your copper                    bus SHY_MONEY (now, was)
--   Shy.MoneyEdges(owner, crossed) -> an empty list to fill with prices in copper. crossed(now, was) then runs only
--                                  when your money goes from under a price to at least that price, or back.
--                                  Another call with the same `owner` replaces the list.
--   Shy.Ruleset([realm]) -> "PvP", "RP", "Normal" or "Hardcore", read from a realm's name (yours if nil).
--                                  nil while the name is empty, as it can be just after login. Another realm is
--                                  "Hardcore" only when its name says so.
--   Shy.RealmOf(guid) -> the realm ID in a character's GUID ("Player-6930-..." -> "6930"). Works right at login.
--   Shy.SameServer(guid, c, ruleset) -> whether you could play with a character: same realm, and on a PvP realm the
--                                  same c.faction. ruleset: used while yours can't be read yet.
--   Shy.Spells() -> goes up each time your spellbook changes (0: not read yet)
--                                  bus SHY_SPELLS: a spell was learned, lost, or added as a future one. It also
--                                  fires on the first read.
do
	local facts = { book = {}, size = 0, spells = 0 }

	function Shy.Money()
		if facts.money == nil then facts.money = GetMoney() end
		return facts.money
	end

	function Shy.Spells()
		return facts.spells
	end

	function Shy.Ruleset(realm)
		if not realm and C_GameRules.IsHardcoreActive() then return "Hardcore" end
		local name = realm or GetRealmName()
		if type(name) ~= "string" or issecretvalue(name) or name == "" then return nil end
		name = name:lower()
		if name:find("hardcore", 1, true) then return "Hardcore" end
		if name:find("pvp", 1, true) then return "PvP" end
		if name:find("%f[%a]rp%f[%A]") then return "RP" end
		return "Normal"
	end

	function Shy.RealmOf(guid)
		if type(guid) ~= "string" or issecretvalue(guid) then return nil end
		return guid:match("^Player%-(%d+)%-")
	end

	local function Named(text)
		return type(text) == "string" and not issecretvalue(text) and text ~= ""
	end

	-- Your realm's name: "CAMWOW US2 Realm 4 PvP", or normalized as in full names: "CAMWOWUS2Realm4PvP".
	-- Just after login the game may return an empty one, so the last known name is saved in ShyCoreDB.realms.
	-- nil if neither is known.
	function Shy.Realm(normalized)
		local db, id = ShyCoreDB, Shy.RealmOf(UnitGUID("player"))
		local name, short = GetRealmName(), GetNormalizedRealmName()
		if Named(name) and Named(short) then
			if db and id then
				db.realms = db.realms or {}
				local kept = db.realms[id]
				if not (kept and kept[1] == name and kept[2] == short) then db.realms[id] = { name, short } end
			end
			return normalized and short or name
		end
		local kept = db and id and db.realms and db.realms[id]
		return kept and kept[normalized and 2 or 1] or nil
	end

	function Shy.SameServer(guid, c, ruleset)
		local theirs, mine = Shy.RealmOf(guid), Shy.RealmOf(UnitGUID("player"))
		if theirs and mine and theirs ~= mine then return false end
		ruleset = Shy.Ruleset() or ruleset
		if ruleset == "PvP" and c.faction and c.faction ~= UnitFactionGroup("player") then return false end
		return true
	end

	-- Reads the spellbook over the last read. True if anything differs: a spell, or its kind (future or known).
	local function Moved()
		local book, n, moved = facts.book, 0, false
		local bank = Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if info then
				for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local kind, id = C_SpellBook.GetSpellBookItemType(slot, bank)
					if not issecretvalue(kind) and not issecretvalue(id) and kind then
						n = n + 1
						local mark = (id or 0) * 16 + kind
						if book[n] ~= mark then book[n], moved = mark, true end
					end
				end
			end
		end
		if n ~= facts.size then
			for i = n + 1, facts.size do book[i] = nil end
			facts.size, moved = n, true
		end
		return moved
	end

	local Read = Shy.Clocked("facts: the spellbook read", function()
		if not Moved() and facts.spells > 0 then return end
		facts.spells = facts.spells + 1
		Shy:Fire("SHY_SPELLS")
	end)

	-- edges: owner -> { copper, ..., crossed = fn }. band: the nearest price at or below your money and the nearest
	-- above it. While your money stays between them, no price was crossed. stale: work it out again.
	local edges, band = {}, { low = -math.huge, high = math.huge, stale = false }

	function Shy.MoneyEdges(owner, crossed)
		local list = edges[owner]
		if not list then
			list = {}
			edges[owner] = list
		end
		for i = #list, 1, -1 do list[i] = nil end
		list.crossed = crossed
		band.stale = true
		return list
	end

	local function Band(money)
		local low, high = -math.huge, math.huge
		for _, list in pairs(edges) do
			for i = 1, #list do
				local price = list[i]
				if price <= money then
					if price > low then low = price end
				elseif price < high then
					high = price
				end
			end
		end
		band.low, band.high, band.stale = low, high, false
	end

	-- Calls each owner with a price between the two amounts, once.
	local function Cross(now, was)
		local from, to = math.min(now, was), math.max(now, was)
		for _, list in pairs(edges) do
			for i = 1, #list do
				local price = list[i]
				if price > from and price <= to then
					if list.crossed then
						local ok, err = pcall(list.crossed, now, was)
						if not ok then geterrorhandler()(err) end
					end
					break
				end
			end
		end
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_MONEY")
	events:RegisterEvent("PLAYER_LOGIN")   -- in case Shy.Money was called before the game knew it
	events:RegisterEvent("SPELLS_CHANGED")
	events:SetScript("OnEvent", function(_, event)
		if event == "SPELLS_CHANGED" then return Read() end
		local now, was = GetMoney(), facts.money
		if now == was then return end
		facts.money = now
		if was ~= nil then
			if band.stale then Band(was) end
			if now < band.low or now >= band.high then
				Cross(now, was)
				band.stale = true
			end
		end
		Shy:Fire("SHY_MONEY", now, was)
	end)
end

-- The loading screen
--
-- Work that takes long can run behind the loading screen, where nobody sees it stutter.
--   Shy.Loading() -> true while the screen is up, including login and reloads
--   Shy.AfterLoading(fn)    runs fn when the screen goes away, before the first frame you see; now if none is up
--   bus "SHY_LOADING" (up)  true when it goes up, false when it goes away (after the AfterLoading jobs)
do
	local screen = { up = not IsLoggedIn(), jobs = {}, n = 0 }
	function Shy.Loading() return screen.up end
	function Shy.AfterLoading(fn)
		if not screen.up then
			fn()
			return
		end
		screen.n = screen.n + 1
		screen.jobs[screen.n] = fn
	end
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("LOADING_SCREEN_ENABLED")
	frame:RegisterEvent("LOADING_SCREEN_DISABLED")
	frame:SetScript("OnEvent", function(_, event)
		if event == "LOADING_SCREEN_ENABLED" then
			screen.up = true
			Shy:Fire("SHY_LOADING", true)
			return
		end
		screen.up = false
		-- `up` is already false, so a job that calls AfterLoading runs it at once instead of adding to this list.
		local jobs, n = screen.jobs, screen.n
		screen.n = 0
		for i = 1, n do
			local fn = jobs[i]
			jobs[i] = nil
			local ok, err = pcall(fn)
			if not ok then geterrorhandler()(err) end
		end
		Shy:Fire("SHY_LOADING", false)
	end)
end

-- Where the player is
--
-- The map API returns positions as vector objects, about 3.6 KB of garbage per reading, and this is read many times a
-- second. UnitPosition returns plain numbers, but not which one is north. So the first reading compares the two, and
-- after that UnitPosition is used alone while it agrees. They're compared again every CHECK seconds while moving,
-- every STILL seconds standing, every FLIGHT seconds on a flight, and when the zone changes. Where UnitPosition
-- returns nothing (instances) or doesn't match, the map API is used every time.
--   Shy.Here([fresh]) -> continent, north, west   in yards; nil in instances and on loading screens
--   Shy.Stand() -> north, west, up                from UnitPosition alone, so it can also work in an instance. nil if
--                                                 it returns nothing or a secret, or before the first match this
--                                                 session, which needs you outdoors
--   Shy.HereOn([fresh]) -> map, x, y              your map ID and place on it (0 to 1); x and y nil if unknown
--   Shy.MapInfo(map) -> C_Map.GetMapInfo(map), cached: read only
--   Shy.MapFrame(map) -> { continent, north, west, north across, west across } | false
--                                                 where a map lies on its continent: its top left corner, and its
--                                                 size in yards (negative, since north and west shrink across it);
--                                                 false for a map with no place in the world
-- A map API reading is cached until the next frame. `fresh` reads again anyway.
do
	-- NEAR: yards the two may differ and still match. SAME: the same for map coordinates. loose: maps that aren't a
	-- plain rectangle on their continent, so x and y can't be worked out from the world position.
	local here = { CHECK = 1, STILL = 5, FLIGHT = 5, NEAR = 1, SAME = 0.0005, at = -1, checked = -math.huge, loose = {} }
	Shy.here = here
	local frames = {}
	local abs = math.abs

	function Shy.MapFrame(map)
		local frame = frames[map]
		if frame == nil then
			frame = false
			local c0, a = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
			local c1, b = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(1, 1))
			if c0 and a and b and c1 == c0 then
				local n0, w0 = a:GetXY()
				local n1, w1 = b:GetXY()
				frame = { c0, n0, w0, n1 - n0, w1 - w0 }
			end
			frames[map] = frame
		end
		return frame
	end

	local infos = {}
	function Shy.MapInfo(map)
		if not map then return nil end
		local info = infos[map]
		if info == nil then
			info = C_Map.GetMapInfo(map)
			if info == nil then return nil end   -- not cached, so it's asked again
			infos[map] = info
		end
		return info
	end

	-- Which of UnitPosition's two numbers is north: 1 or 2. nil if neither order matches the map API.
	local function Agree(a, b, north, west)
		if abs(a - north) < here.NEAR and abs(b - west) < here.NEAR then return 1 end
		if abs(b - north) < here.NEAR and abs(a - west) < here.NEAR then return 2 end
	end

	-- Reads the map API into `here`, and compares UnitPosition's a and b with it.
	local function Ask(now, a, b, instance)
		here.at, here.checked, here.a, here.b, here.asked = now, now, a, b, true
		local map = C_Map.GetBestMapForUnit("player")
		local position = map and C_Map.GetPlayerMapPosition(map, "player")
		local x, y, continent, north, west
		if position then
			x, y = position:GetXY()
			if x == nil or issecretvalue(x) or issecretvalue(y) then
				x, y = nil, nil
			else
				local world
				continent, world = C_Map.GetWorldPosFromMapPos(map, position)
				if continent and world then north, west = world:GetXY() else continent = nil end
			end
		end
		here.map, here.x, here.y, here.continent, here.north, here.west = map, x, y, continent, north, west
		here.order = nil
		if a and continent then
			here.order, here.instance = Agree(a, b, north, west), instance
			here.north1 = here.order or here.north1   -- the order is the same on every map, so it's kept for Stand
			-- Return UnitPosition's numbers here too. The map API's differ a little, so arrows and pins would jump at
			-- every check.
			if here.order == 1 then
				here.north, here.west = a, b
			elseif here.order == 2 then
				here.north, here.west = b, a
			end
			local frame = Shy.MapFrame(map)
			if frame and frame[4] ~= 0 and frame[5] ~= 0
				and (abs((west - frame[3]) / frame[5] - x) > here.SAME or abs((north - frame[2]) / frame[4] - y) > here.SAME) then
				here.loose[map] = true
			end
		end
	end

	function Shy.Here(fresh)
		local now = GetTime()
		local a, b, _, instance = UnitPosition("player")
		if a == nil or b == nil or issecretvalue(a) or issecretvalue(b) or issecretvalue(instance) then a, b = nil, nil end
		local wait = (a == here.a and b == here.b) and here.STILL
			or (UnitOnTaxi and UnitOnTaxi("player") and here.FLIGHT)
			or here.CHECK
		if a and here.order and here.instance == instance and now - here.checked < wait then
			here.asked = false
			if here.order == 1 then here.north, here.west = a, b else here.north, here.west = b, a end
		elseif fresh or here.at ~= now or not here.asked then
			Ask(now, a, b, instance)
		end
		return here.continent, here.north, here.west
	end

	function Shy.Stand()
		local a, b, up = UnitPosition("player")
		if a == nil or b == nil or not here.north1 or issecretvalue(a) or issecretvalue(b) or issecretvalue(up) then return nil end
		if here.north1 == 1 then return a, b, up end
		return b, a, up
	end

	function Shy.HereOn(fresh)
		local continent, north, west = Shy.Here(fresh)
		if here.asked then return here.map, here.x, here.y end
		local map = C_Map.GetBestMapForUnit("player")
		local frame = map and not here.loose[map] and Shy.MapFrame(map)
		if frame and frame[1] == continent and frame[4] ~= 0 and frame[5] ~= 0 then
			return map, (west - frame[3]) / frame[5], (north - frame[2]) / frame[4]
		end
		local position = map and C_Map.GetPlayerMapPosition(map, "player")
		if not position then return map end
		local x, y = position:GetXY()
		if x == nil or issecretvalue(x) or issecretvalue(y) then return map end
		return map, x, y
	end

	-- Compare again after a zone change, a new floor or a loading screen.
	local zones = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
		zones:RegisterEvent(event)
	end
	zones:SetScript("OnEvent", function() here.checked = -math.huge end)
end

-- Motion and drivers
--
-- Arrows, distances and minimap pins have nothing to update while you stand still. The game has events for the keys
-- and mouse that move, turn or look around, but none for a boat, lift, fall or knockback. So your position is also
-- checked every LOOK seconds. Moving ends once no key is held and two checks match.
--   Shy.Moving() -> true while your position or facing may be changing
--   bus SHY_MOVING (moving)     when that changes
--   Shy.Carried() -> true on a flight path. Its landing point is already known, so routes can wait until you land.
--   bus SHY_CARRIED (carried)   when that changes
--
-- A driver is an OnUpdate that turns itself off when there's nothing to do.
--   Shy.Driver(frame, name, fn[, follows[, every]]) -> driver
--       fn(elapsed): return true to run again next frame.  name: its clock (Shy.Clocked)
--       follows: also run while you move. true: always; "afoot": not on a flight path
--       every: run on a timer every `every` seconds instead of each frame, never sooner, even when woken. fn then
--       gets the seconds since its last run, or 0 on the first run after a rest.
--   driver:Wake([seconds])   call it when something fn reads has changed. Runs from the next frame, for at least
--                            `seconds`
--   driver:Rest()            stops now
--   driver:Awake() -> whether it's running
--   driver:Pace(every)       changes `every`, from the run after the next one; only for a driver made with it
-- It starts awake, and wakes again when its frame shows. Nothing else may set the frame's OnUpdate.
do
	-- held: how many move, turn and look keys are down. LOOK: seconds between checks. SAME: the smallest change in
	-- yards or radians that counts.
	local motion = { on = false, held = 0, LOOK = 0.3, SAME = 0.0005,
		EVENTS = { PLAYER_STARTED_MOVING = 1, PLAYER_STARTED_TURNING = 1, PLAYER_STARTED_LOOKING = 1,
			PLAYER_STOPPED_MOVING = -1, PLAYER_STOPPED_TURNING = -1, PLAYER_STOPPED_LOOKING = -1 } }
	Shy.motion = motion
	local followers = setmetatable({}, { __mode = "k" })
	local abs = math.abs

	function Shy.Moving() return motion.on end
	function Shy.Carried() return motion.carried == true end

	-- true (landing): wakes the "afoot" drivers. false: wakes them all, but on a flight not the "afoot" ones.
	local function Wake(afoot)
		for driver, how in pairs(followers) do
			if (how == "afoot") == afoot or (not afoot and not motion.carried) then driver:Wake() end
		end
	end

	local function Set(on)
		if motion.on == on then return end
		motion.on = on
		if on then Wake(false) end
		Shy:Fire("SHY_MOVING", on)
	end

	local function Carry()
		local carried = UnitOnTaxi("player") == true
		if carried == (motion.carried == true) then return end
		motion.carried = carried
		if not carried and motion.on then Wake(true) end
		Shy:Fire("SHY_CARRIED", carried)
	end

	-- Whether you moved or turned since the last check. Always false where the game returns neither (instances), so
	-- there only the keys count.
	local function Differs()
		local a, b, up = UnitPosition("player")
		local facing = GetPlayerFacing()
		if a == nil or b == nil or issecretvalue(a) or issecretvalue(b) or issecretvalue(up) then a, b, up = nil, nil, nil end
		if facing == nil or issecretvalue(facing) then facing = nil end
		local was = motion
		local differs = (a ~= nil and was.a ~= nil and (abs(a - was.a) > was.SAME or abs(b - was.b) > was.SAME
				or abs((up or 0) - (was.up or 0)) > was.SAME))
			or (facing ~= nil and was.facing ~= nil and abs(facing - was.facing) > was.SAME)
		was.a, was.b, was.up, was.facing = a, b, up, facing
		return differs
	end

	local watch = CreateFrame("Frame")
	for event in pairs(motion.EVENTS) do watch:RegisterEvent(event) end
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	watch:SetScript("OnEvent", Shy.Clocked("motion: a key held or let go", function(_, event)
		local step = motion.EVENTS[event]
		if not step then
			-- PLAYER_ENTERING_WORLD: a loading screen releases every key without an event.
			motion.held = 0
			Set(true)
			return
		end
		motion.held = math.max(0, motion.held + step)
		if step > 0 then Set(true) end
	end))
	C_Timer.NewTicker(motion.LOOK, Shy.Clocked("motion: a look at where you stand", function()
		Carry()
		if Differs() then Set(true) elseif motion.held == 0 then Set(false) end
	end))

	local Driver = {}
	Driver.__index = Driver
	function Driver:Wake(seconds)
		self.woken = true
		if seconds then
			local till = GetTime() + seconds
			if till > self.till then self.till = till end
		end
		if not self.on then
			self.on = true
			self.frame:SetScript("OnUpdate", self.run)
		end
	end
	function Driver:Rest()
		self.till = 0
		if self.on then
			self.on = false
			self.frame:SetScript("OnUpdate", nil)
		end
	end
	function Driver:Awake() return self.on end

	-- A driver made with `every`. One timer is pending at a time (`planned`), even while it rests.
	local Paced = setmetatable({}, { __index = Driver })
	Paced.__index = Paced
	function Paced:Plan()
		if self.planned then return end
		self.planned = true
		C_Timer.After(math.max(0, self.last + self.every - GetTime()), self.ring)
	end
	function Paced:Wake(seconds)
		self.woken = true
		if seconds then
			local till = GetTime() + seconds
			if till > self.till then self.till = till end
		end
		if not self.on then
			self.on, self.from = true, nil
		end
		self:Plan()
	end
	function Paced:Rest()
		self.till, self.on = 0, false
	end
	function Paced:Pace(every) self.every = every end

	local function Pace(driver, name, fn, follows, every)
		local frame = driver.frame
		driver.every, driver.last, driver.planned = every, -math.huge, false
		local run = Shy.Clocked(name, function(_, elapsed)
			driver.woken = false
			if fn(elapsed) or driver.woken or GetTime() < driver.till then return end
			if follows and motion.on and not (follows == "afoot" and motion.carried) then return end
			driver.on = false
		end)
		driver.ring = function()
			driver.planned = false
			if not driver.on then return end
			-- Stops while hidden, as an OnUpdate would. OnShow wakes it.
			if not frame:IsVisible() then
				driver.on = false
				return
			end
			local now = GetTime()
			local elapsed = driver.from and now - driver.from or 0
			driver.last, driver.from = now, now
			driver:Plan()   -- first, so an error in fn doesn't stop the driver for good
			run(frame, elapsed)
		end
	end

	function Shy.Driver(frame, name, fn, follows, every)
		local driver = setmetatable({ frame = frame, on = false, till = 0, woken = false }, every and Paced or Driver)
		Clock(name, Shy.AddonOf(2))   -- made first, for the calling addon; Clocked reuses it
		if every then Pace(driver, name, fn, follows, every) end
		driver.run = not every and Shy.Clocked(name, function(_, elapsed)
			driver.woken = false
			if fn(elapsed) or driver.woken or GetTime() < driver.till then return end
			if follows and motion.on and not (follows == "afoot" and motion.carried) then return end
			driver.on = false
			frame:SetScript("OnUpdate", nil)
		end)
		if follows then followers[driver] = follows end
		if not (InCombatLockdown() and frame:IsProtected()) then
			frame:HookScript("OnShow", function() driver:Wake() end)
		end
		driver:Wake()
		return driver
	end
end

-- Addons

local Addon = {}
Addon.__index = Addon
Shy.AddonPrototype = Addon

-- The .toc's Notes without the colored slash command at the end.
local function Tagline(notes)
	return notes and (notes:gsub("%s*|c%x%x%x%x%x%x%x%x/[^|]*|r%s*$", "")) or nil
end

function Shy:NewAddon(name, info)
	local a = setmetatable(info or {}, Addon)
	a.name = name
	a.suffix = a.suffix or name:gsub("^Shy", "")
	a.version = a.version or GetMeta(name, "Version")
	a.tagline = a.tagline or Tagline(GetMeta(name, "Notes"))
	a.group = a.group or GetMeta(name, "X-Shy-Group")
	a.smallIcon = a.smallIcon or a.icon
	a.mark = a.mark or (a.icon or Shy.ICON) .. "Mark"
	if not Shy.addons[a.suffix] then table.insert(Shy.order, a) end
	Shy.addons[a.suffix] = a
	byName[name] = a
	return a
end

-- The groups addons are listed under, in this order. An addon's group is its .toc's X-Shy-Group. Without one, as in
-- the class addons, FROM turns its `category` into a group.
Shy.CATEGORIES = {
	{ key = "screen", title = "On your screen" },
	{ key = "fight", title = "In a fight" },
	{ key = "windows", title = "Windows" },
	{ key = "leveling", title = "Questing and leveling" },
	{ key = "helpers", title = "Helpers" },
	{ key = "more", title = "More" },
}
local FROM = { combat = "fight", leveling = "leveling", items = "windows", social = "windows", interface = "more" }

-- An addon's group: a key of Shy.CATEGORIES.
function Shy.GroupOf(a)
	return a.group or FROM[a.category] or "more"
end

-- The loaded addons by group, sorted by name: { { key, title, addons }, ... }. Leaves out empty groups, internal
-- addons and any that keep(a) is false for (keep is optional).
function Shy.Listed(keep)
	local by, out = {}, {}
	for _, c in ipairs(Shy.CATEGORIES) do by[c.key] = { key = c.key, title = c.title, addons = {} } end
	for _, a in ipairs(Shy.order) do
		if not a.internal and (not keep or keep(a)) then
			local group = by[Shy.GroupOf(a)] or by.more
			group.addons[#group.addons + 1] = a
		end
	end
	for _, c in ipairs(Shy.CATEGORIES) do
		local group = by[c.key]
		if #group.addons > 0 then
			table.sort(group.addons, function(x, y) return x.suffix:lower() < y.suffix:lower() end)
			out[#out + 1] = group
		end
	end
	return out
end

function Addon:Print(msg)
	local B = Shy.Brand
	local icon = B.Icon(self.mark, 14) .. " "
	print(icon .. B.Name(self.suffix) .. "|cff888888:|r " .. tostring(msg))
end

-- Back to defaults, except the keys named in `keep`.
function Addon:ResetDB()
	if not self.db then return end
	for key in pairs(self.db) do
		if not (self.keep and self.keep[key]) then self.db[key] = nil end
	end
	Shy.MergeDefaults(self.db, self.defaults or {})
end

-- Profiles
--
-- A profile holds every addon's settings (T.db), ShyCore's too. A character uses Global (the default), a
-- character profile, or a custom one.
--
-- Each addon's saved table holds one profile's settings at a time; `live` says which. The other profiles are copies in
-- ShyCoreDB.profiles. They're swapped while an addon loads, before it sees T.db, so switching profiles needs a
-- reload. A new profile starts as a copy of the current settings, so creating one doesn't.
--
--   ShyCoreDB.profiles[name] = { kind = "global" | "character" | "custom", data = { [addon] = settings } }
--   ShyCoreDB.uses[character] = name     nil: Global
--   ShyCoreDB.live[addon] = name         nil: Global. NONE: load the profile's copy even if it's the one in use
--   ShyCoreDB.seen[addon] = true         every addon that has ever loaded on this account
--
--   P.Current()          the profile this character uses
--   P.Character()        this character's key in saved tables, and its "character" profile's name ("First Surname - Realm")
--   P.List()             { name, kind, current, mine, new } each: Global, this character's, then the rest.
--                        new: it doesn't exist yet
--   P.Create(name)       copies the current settings to a custom profile and uses it: true, or false and why (see Free)
--   P.Use(name)          switches to it: true when that needs a reload
--   P.CopyFrom(name)     copies its settings into the current profile: true when it did, and you need to reload
--   P.Delete(name)       true when deleted. Global and the one in use can't be.
--   P.Free(name)         the trimmed name if you can use it, else nil and why: "empty" or "taken"
--   P.Fresh(name, kind)  creates or empties a profile, with default settings, and switches to it: needs a reload
--   P.Wear(name, lay)    switches without a reload. lay(addon, settings) must apply the settings to the running addon
--   P.Held(name)         a copy of a profile's saved settings: { [addon name] = settings }, loaded addons only. Empty
--                        for the one in use, whose settings are in each T.db. nil if there's no such profile.
--   P.Label(entry)       the text to show for a List entry

local GLOBAL, NONE = "Global", ""
local P = { GLOBAL = GLOBAL }
Shy.Profiles = P

local function Store()
	local db = ShyCoreDB
	db.profiles, db.uses, db.live, db.seen = db.profiles or {}, db.uses or {}, db.live or {}, db.seen or {}
	return db
end

-- nil for a deleted profile. Global is made when missing.
local function Profile(name)
	local profiles = Store().profiles
	if name == GLOBAL and not profiles[GLOBAL] then profiles[GLOBAL] = { kind = "global", data = {} } end
	return profiles[name]
end

function P.Character()
	local name, surname = UnitName("player")
	if surname and surname ~= "" then name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname end
	return name .. " - " .. (Shy.Realm() or "")
end

-- Just after login the realm's name can still be unknown, so something may have been saved under "First Surname - ".
-- P.Fold moves it to the full name, unless that already has an entry. NAMED: the ShyCoreDB tables to look in.
local NAMED = { { "uses" }, { "held" }, { "woken" }, { "builds" }, { "lineups" }, { "lineupMarks" }, { "voice", "heard" }, { "setup", "chars" } }
function P.Fold()
	local realm, db = Shy.Realm(), ShyCoreDB
	if not (realm and db) then return end
	local me = P.Character()
	local stray = me:sub(1, #me - #realm)
	for _, path in ipairs(NAMED) do
		local t = db
		for _, key in ipairs(path) do t = type(t) == "table" and t[key] or nil end
		if type(t) == "table" and t[stray] ~= nil then
			if t[me] == nil then t[me] = t[stray] end
			t[stray] = nil
		end
	end
end

-- Also updates the profile's name in the /shy window.
local function Used(store, name)
	store.uses[P.Character()] = name
	if Shy.HubBriefStale then Shy.HubBriefStale("profiles") end
end

function P.Current()
	local store = Store()
	local name = store.uses[P.Character()]
	return name and store.profiles[name] and name or GLOBAL
end

-- The profile whose settings are in the addon's saved table.
local function Holds(a)
	return Store().live[a.name] or GLOBAL
end

-- Copies an addon's current settings into a profile.
local function Take(a, name)
	local profile = Profile(name)
	if not profile then return end   -- deleted since
	local copy = {}
	for key, value in pairs(_G[a.savedVariables]) do
		if not (a.keep and a.keep[key]) then copy[key] = type(value) == "table" and Shy.CopyTable(value) or value end
	end
	profile.data[a.name] = copy
end

-- Moves a profile's settings into an addon's saved table. If the profile has none for this addon, the current ones
-- stay, except in a `blank` profile (P.Fresh), where the addon starts from its defaults.
local function Give(a, name)
	local profile, saved = Profile(name), _G[a.savedVariables]
	local settings = profile.data[a.name]
	if settings or profile.blank then
		for key in pairs(saved) do
			if not (a.keep and a.keep[key]) then saved[key] = nil end
		end
		-- An old copy can hold a key that was added to `keep` later.
		for key, value in pairs(settings or {}) do
			if not (a.keep and a.keep[key]) then saved[key] = value end
		end
		profile.data[a.name] = nil
	end
	Store().live[a.name] = name ~= GLOBAL and name or nil
end

local function Pour(a)
	local want, has = P.Current(), Holds(a)
	if want == has then return end
	Take(a, has)
	Give(a, want)
end

-- Runs fn(settings) once per account, on the current settings and on every profile's copy. For migrating saved
-- settings. `flag` is the saved key that records it. Name it in `keep`, or a reset would run it again.
function Addon:Once(flag, fn)
	if not self.db or self.db[flag] then return end
	fn(self.db)
	if ShyCoreDB then
		for _, profile in pairs(Store().profiles) do
			local settings = profile.data and profile.data[self.name]
			if settings then fn(settings) end
		end
	end
	self.db[flag] = true
end

-- Creates a profile and switches to it. The current settings stay live and now belong to it; the old profile gets a
-- copy.
local function Start(name, kind)
	local store = Store()
	store.profiles[name] = { kind = kind, data = {} }
	for _, a in ipairs(Shy.order) do
		if a.savedVariables and a.db then
			Take(a, Holds(a))
			store.live[a.name] = name
		end
	end
	Used(store, name)
end

function P.List()
	local store, me, current = Store(), P.Character(), P.Current()
	local out = { { name = GLOBAL, kind = "global" }, { name = me, kind = "character", mine = true, new = store.profiles[me] == nil } }
	local rest = {}
	for name, profile in pairs(store.profiles) do
		if name ~= GLOBAL and name ~= me then rest[#rest + 1] = { name = name, kind = profile.kind } end
	end
	table.sort(rest, function(a, b)
		if a.kind ~= b.kind then return a.kind == "custom" end
		return a.name < b.name
	end)
	for _, entry in ipairs(rest) do out[#out + 1] = entry end
	for _, entry in ipairs(out) do entry.current = entry.name == current end
	return out
end

function P.Label(entry)
	if entry.kind == "global" then return "Global (all characters)" end
	if entry.mine then return "Only " .. (entry.name:match("^(.-) %- ") or entry.name) end
	if entry.kind == "character" then return entry.name .. " (own profile)" end
	return entry.name
end

function P.Free(name)
	name = strtrim(name or "")
	if name == "" then return nil, "empty" end
	if Store().profiles[name] or name:lower() == GLOBAL:lower() or name == P.Character() then return nil, "taken" end
	return name
end

function P.Create(name)
	local free, why = P.Free(name)
	if not free then return false, why end
	Start(free, "custom")
	return true
end

-- Nothing changes until the reload. Addons that hold this profile are marked NONE, so Give resets them when they
-- load.
function P.Fresh(name, kind)
	local store = Store()
	local profile = Profile(name)
	if not profile then
		profile = { kind = kind or "custom" }
		store.profiles[name] = profile
	end
	profile.data, profile.blank = {}, true
	for addon in pairs(store.seen) do
		if (store.live[addon] or GLOBAL) == name then store.live[addon] = NONE end
	end
	Used(store, name ~= GLOBAL and name or nil)
	return true
end

function P.Use(name)
	local store, me = Store(), P.Character()
	if name == P.Current() then return false end
	if name == me and not store.profiles[me] then
		Start(me, "character")
		return false
	end
	if not Profile(name) then return false end
	Used(store, name ~= GLOBAL and name or nil)
	return true
end

-- For Share.lua, which can apply settings to running addons. Each addon's current settings are saved to the profile
-- they belong to first. lay isn't called for an addon the new profile has no settings for.
function P.Wear(name, lay)
	local store, profile = Store(), Profile(name)
	if not profile or name == P.Current() then return false end
	for _, a in ipairs(Shy.order) do
		if a.savedVariables and a.db and Holds(a) ~= name then
			Take(a, Holds(a))
			local settings = profile.data[a.name]
			if settings then
				lay(a, settings)
				profile.data[a.name] = nil
			end
			store.live[a.name] = name ~= GLOBAL and name or nil
		end
	end
	Used(store, name ~= GLOBAL and name or nil)
	return true
end

function P.Held(name)
	local profile = Store().profiles[name]
	if not (profile and profile.data) then return nil end
	local out = {}
	for _, a in ipairs(Shy.order) do
		local settings = a.db and profile.data[a.name]
		if settings then out[a.name] = Shy.CopyTable(settings) end
	end
	return out
end

-- The copied settings load at the reload. NONE makes Give load them although the profile's name stays the same.
function P.CopyFrom(name)
	local store, current = Store(), P.Current()
	local from = name ~= current and Profile(name)
	if not from then return false end
	local to = Profile(current)
	for addon, settings in pairs(from.data) do
		to.data[addon] = Shy.CopyTable(settings)
		store.live[addon] = NONE
	end
	-- Tells Editor.lua that the places in it are meant for this character too.
	local core = to.data[Shy.core.name]
	if core then core.copied = true end
	return true
end

-- Characters that used it switch to Global.
function P.Delete(name)
	local store = Store()
	if name == GLOBAL or name == P.Current() or not store.profiles[name] then return false end
	store.profiles[name] = nil
	for character, used in pairs(store.uses) do
		if used == name then store.uses[character] = nil end
	end
	return true
end

local function SafeCall(obj, method, ...)
	if not obj[method] then return end
	local ok, err = pcall(obj[method], obj, ...)
	if not ok then geterrorhandler()(err) end
end

-- Runs work that needs another of our addons, whether that one is already loaded, loads at login, or is turned on
-- later. `name` must be in this addon's OptionalDeps.
--   T:With(name, load, login)
--     load()    once the other addon has loaded and its OnLoad is done (now, if it has)
--     login()   once both addons' OnLogin are done
-- Each runs once, and either may be nil. It also tells Shy.Bring that this addon needs no reload when `name` is
-- turned on.
local joining = {}   -- waiting With calls. Each returns true when it's finished.
local function Joined()
	for i = #joining, 1, -1 do
		if joining[i]() then table.remove(joining, i) end
	end
end
Shy:On("SHY_ADDON_LOADED", Joined)

function Addon:With(name, load, login)
	self.takes = self.takes or {}
	self.takes[name] = true
	local loaded = false
	local function Try()
		local other = byName[name]
		if not (other and other.adopted) then return false end
		if not loaded then
			loaded = true
			if load then
				local ok, err = pcall(load)
				if not ok then geterrorhandler()(err) end
			end
		end
		if not login then return true end
		if not (self.loggedIn and other.loggedIn) then return false end
		local ok, err = pcall(login)
		if not ok then geterrorhandler()(err) end
		return true
	end
	if not Try() then joining[#joining + 1] = Try end
end

local function LogIn(a)
	SafeCall(a, "OnLogin")
	a.loggedIn = true
	if #joining > 0 then Joined() end
end

-- Addon messages
--
-- All our addons share one prefix, and the message starts with the addon's suffix. The game allows a prefix a few
-- messages at once, then about one a second, and drops the rest. So one addon sending too much blocks the others.
-- It also drops messages while they're locked in combat, and ones to players who are offline.
--   T:SendComm and T:SendBNComm return an Enum.SendAddonMessageResult. This says what it means:
--   Shy.CommSaid(result) -> "sent"
--                           "later", why: dropped, send it again soon. "fast": too many at once; "locked": combat
--                           "lost": it can't be delivered
--   Shy.commDeaf            true when the game refused our prefix (it allows only so many), so no addon messages
--                           arrive this session
do
	local Took = Enum.RegisterAddonMessagePrefixResult
	local took = C_ChatInfo.RegisterAddonMessagePrefix(Shy.COMM_PREFIX)
	Shy.commDeaf = took ~= Took.Success and took ~= Took.DuplicatePrefix

	local Said = Enum.SendAddonMessageResult
	local LATER = { [Said.AddonMessageThrottle] = "fast", [Said.ChannelThrottle] = "fast", [Said.AddOnMessageLockdown] = "locked" }
	function Shy.CommSaid(result)
		if result == Said.Success then return "sent" end
		local why = LATER[result]
		if why then return "later", why end
		return "lost"
	end
end

function Addon:SendComm(msg, channel, target)
	return C_ChatInfo.SendAddonMessage(Shy.COMM_PREFIX, self.suffix .. "\t" .. tostring(msg), channel, target)
end

-- To a Battle.net friend's game account, on any realm. Their addon gets it in OnBNComm.
function Addon:SendBNComm(msg, gameAccountID)
	return C_BattleNet.SendGameData(gameAccountID, Shy.COMM_PREFIX, self.suffix .. "\t" .. tostring(msg))
end

-- nil without a group or guild.
function Shy.GroupChannel()
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
	if IsInGuild() then return "GUILD" end
end

-- Character names. Characters have a first name and a surname. UnitName returns the two separately. Chat, Who, the
-- friends list and addon messages give one string, with "-Realm" at the end when it isn't yours. Always show both
-- parts, using these.
--   Shy.Name.Full(first, surname)   joins the two. surname may be nil. nil without a first name, or if either is
--                                   secret (use Write for those)
--   Shy.Name.Unit(unit)             a unit's full name, or nil: no such unit, or a secret name
--   Shy.Name.Write(text, unit, pattern)   sets a font string to a unit's full name, even a secret one. pattern:
--                                   text with one %s for the name (default "%s"). Returns false and changes
--                                   nothing when there's no such unit.
--   Shy.Name.Said(name)             a name from chat, without the realm if it's yours. A secret one is returned
--                                   unchanged, so it can still be displayed.
--   Shy.Name.Split(name)            a name from chat -> first name, surname, realm. The last two may be nil.
--   Shy.Name.SEPARATOR              what the game puts between the two parts
do
	local Name = {}
	Shy.Name = Name
	local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
	Name.SEPARATOR = SEPARATOR
	local ONE = "%s"
	-- pattern -> the same with "%s" replaced by one %s for each part, so secret names never have to be joined.
	local both = setmetatable({}, { __index = function(made, pattern)
		local two = pattern:gsub("%%s", function() return ONE .. SEPARATOR:gsub("%%", "%%%%") .. ONE end, 1)
		made[pattern] = two
		return two
	end })

	function Name.Full(first, surname)
		if issecretvalue(first) or issecretvalue(surname) then return nil end
		if type(first) ~= "string" or first == "" then return nil end
		if type(surname) ~= "string" or surname == "" then return first end
		return first .. SEPARATOR .. surname
	end

	function Name.Unit(unit)
		return Name.Full(UnitName(unit))
	end

	function Name.Write(text, unit, pattern)
		local first, surname = UnitName(unit)
		pattern = pattern or ONE
		if issecretvalue(first) or issecretvalue(surname) then
			-- A secret surname can't be tested for "", so it's always written.
			if issecretvalue(surname) or surname ~= nil then
				text:SetFormattedText(both[pattern], first, surname)
			else
				text:SetFormattedText(pattern, first)
			end
			return true
		end
		local whole = Name.Full(first, surname)
		if not whole then return false end
		text:SetFormattedText(pattern, whole)
		return true
	end

	function Name.Said(name)
		if issecretvalue(name) or type(name) ~= "string" then return name end
		return Ambiguate(name, "none")
	end

	function Name.Split(name)
		if issecretvalue(name) or type(name) ~= "string" or name == "" then return nil end
		local who, realm = name, nil
		local dash = name:find("-", 1, true)
		if dash then who, realm = name:sub(1, dash - 1), name:sub(dash + 1) end
		local at = who:find(SEPARATOR, 1, true)
		if at and at > 1 then return who:sub(1, at - 1), who:sub(at + #SEPARATOR), realm end
		return who, nil, realm
	end
end

-- Whether a name from chat or an addon message is yours. False for a secret one.
function Shy.IsMe(sender)
	if sender == nil or issecretvalue(sender) then return false end
	local name, surname = UnitNameUnmodified("player")
	if surname and surname ~= "" then
		name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return Ambiguate(sender, "none") == name
end

-- Your role.
--   Shy.Role()              "tank", "healer" or "dps", then where it comes from: "group" (your group role), else
--                           "build" (your talent build), else "layout" (a tank or healer layout in use, if your class
--                           can play that). nil if none of them says.
--   Shy.CanFill(class, role) whether a class ("DRUID") can play a role. True for a class it doesn't know.
--   Shy.Classes()           every class in the game: { { id, class, name }, ... }, class as "DRUID"
--   Shy.SetLayoutRole(role) called by ShyDock: the layout's role, "tank", "healer" or nil
--   Shy.RoleSays()          the role and its source in words ("Tank, from your Protection build"), or nil
-- Bus SHY_ROLE (role) when the build or layout changes it. A change of group role only fires the game's
-- PLAYER_ROLES_ASSIGNED, so listen to both.
do
	local ASSIGNED = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
	local BUILT = { tank = "tank", healer = "healer", damage = "dps" }
	local NAMED = { tank = "Tank", healer = "Healer", dps = "Damage" }
	local CLASS_ROLES = {
		WARRIOR = { tank = true, dps = true },
		PALADIN = { tank = true, healer = true, dps = true },
		DRUID   = { tank = true, healer = true, dps = true },
		PRIEST  = { healer = true, dps = true },
		SHAMAN  = { healer = true, dps = true },
		HUNTER  = { dps = true },
		ROGUE   = { dps = true },
		MAGE    = { dps = true },
		WARLOCK = { dps = true },
	}
	local layoutRole
	local last               -- the role SHY_ROLE last fired with

	function Shy.CanFill(class, role)
		local roles = class and CLASS_ROLES[class]
		return not roles or roles[role] or false
	end

	-- Class IDs have gaps (Druid is 11 of 9 classes), so don't loop from 1 to the class count.
	local classes
	function Shy.Classes()
		if not classes then
			classes = {}
			for _, id in ipairs(C_SpecializationInfo.GetAllClassIDs()) do
				local name, class = GetClassInfo(id)
				if class then classes[#classes + 1] = { id = id, class = class, name = name or class } end
			end
		end
		return classes
	end

	local function Built()
		local build = Shy.Build and Shy.Build.Played()
		if build and BUILT[build.role] then return BUILT[build.role], build.name end
	end

	-- Your role without a group: the role, its source, and the build's name if that's the source.
	local function Own()
		local role, name = Built()
		if role then return role, "build", name end
		if layoutRole and Shy.CanFill(select(2, UnitClass("player")), layoutRole) then return layoutRole, "layout" end
	end

	function Shy.Role()
		local role = UnitGroupRolesAssigned("player")
		if not issecretvalue(role) and ASSIGNED[role] then return ASSIGNED[role], "group" end
		return Own()
	end

	function Shy.RoleSays()
		local role, from, name = Shy.Role()
		if not role then return nil end
		if from == "group" then return NAMED[role] .. ", your role in this group" end
		if from == "build" then return ("%s, from your %s build"):format(NAMED[role], name) end
		return NAMED[role] .. ", from your layout"
	end

	local function Changed()
		local role = Own()
		if role == last then return end
		last = role
		Shy:Fire("SHY_ROLE", role)
	end

	function Shy.SetLayoutRole(role)
		if role ~= "tank" and role ~= "healer" then role = nil end
		if role == layoutRole then return end
		layoutRole = role
		Changed()
	end

	Shy:On("SHY_BUILD", Changed)
	Shy:On("SHY_LOGIN", Changed)
end

-- Whether threat is shown to you as a tank or not. One setting for the threat meter, nameplates and class addons.
--   Shy.ThreatRole()           "tank" or "dps": your pick, else your role (Shy.Role; a healer is "dps"), else "tank"
--                              if a class addon hints it, else "dps"
--   Shy.ThreatRolePick()       "auto", "tank" or "dps"
--   Shy.SetThreatRole(pick)    saves it. Bus SHY_THREAT_ROLE (pick)
--   Shy.TankHint(fn)           for class addons. fn() returns true while you're set up to tank, like a warrior in
--                              Defensive Stance. Only used when you have no role.
--   Shy.AdoptThreatRole(pick)  for an addon's old setting: saves it unless you've already picked here
--   Shy.ThreatSound()          whether losing or pulling aggro plays a sound (Shy.Aggro)
--   Shy.SetThreatSound(on)     saves it. Bus SHY_THREAT_SOUND (on)
do
	local hints = {}
	local function Saved() return Shy.core and Shy.core.db and Shy.core.db.threat end

	function Shy.ThreatRolePick()
		local saved = Saved()
		local pick = saved and saved.role
		if pick == "tank" or pick == "dps" then return pick end
		return "auto"
	end

	function Shy.ThreatRole()
		local pick = Shy.ThreatRolePick()
		if pick ~= "auto" then return pick end
		local role = Shy.Role()
		if role then return role == "tank" and "tank" or "dps" end
		for _, hint in ipairs(hints) do
			if hint() then return "tank" end
		end
		return "dps"
	end

	function Shy.SetThreatRole(pick)
		local saved = Saved()
		if not saved then return end
		if pick ~= "tank" and pick ~= "dps" then pick = "auto" end
		if saved.role == pick then return end
		saved.role = pick
		Shy:Fire("SHY_THREAT_ROLE", pick)
	end

	function Shy.AdoptThreatRole(pick)
		if (pick == "tank" or pick == "dps") and Shy.ThreatRolePick() == "auto" then Shy.SetThreatRole(pick) end
	end

	function Shy.TankHint(fn) hints[#hints + 1] = fn end

	function Shy.ThreatSound()
		local saved = Saved()
		return not (saved and saved.sound == false)
	end

	function Shy.SetThreatSound(on)
		local saved = Saved()
		if not saved then return end
		on = on and true or false
		if saved.sound == on then return end
		saved.sound = on
		Shy:Fire("SHY_THREAT_SOUND", on)
	end
end

-- Your threat on a unit. Only means something in a group.
-- Shy.Threat(unit, mode) returns `margin, fighting, tanking, flip`:
--   mode      "tank", "dps", "auto" (uses Shy.ThreatRole) or "off"
--   margin    how safe your threat is, from 1 (safe) to 0 (a tank lost the mob, or anyone else pulled it).
--             "theirs": you're a tank, and another tank or your pet has it
--             nil: solo, not in combat with it, mode "off", or the numbers are secret
--   fighting  the unit is in combat with you
--   tanking   only when the numbers are secret: whether you're tanking it. It can be secret too, so only pass it to
--             a function that takes a secret boolean.
--   flip      true when you're not a tank, so having the mob (`tanking`) means trouble instead of safety. Only in a group
do
	-- For a tank: your threat as a percent of the next player's (UnitThreatPercentageOfLead). Melee pull at 110 and
	-- ranged at 130, so from 130 up nobody can take the mob.
	local LEAD_SAFE, LEAD_LEVEL = 130, 100
	-- For others: UnitDetailedThreatSituation's scaled percent, where 100 pulls. Up to 60 counts as safe.
	local PULL_FAR, PULL = 60, 100
	local LEAD_STEPS = { [0] = 1, 0.66, 0.33, 0.1 }   -- margin for UnitThreatLeadSituation: none, yellow, orange, red

	local function IsTank(mode)
		if mode == "tank" then return true end
		if mode == "dps" then return false end
		return Shy.ThreatRole() == "tank"
	end

	local function Clamp(x)
		if x < 0 then return 0 elseif x > 1 then return 1 end
		return x
	end

	-- Whether the unit is attacking your pet or another player with the tank role.
	local function Theirs(unit)
		local target = unit .. "target"
		if not UnitExists(target) then return false end
		if target == "playertarget" then return false end
		local pet = UnitIsUnit(target, "pet")
		if not issecretvalue(pet) and pet then return true end
		local player = UnitIsPlayer(target)
		if issecretvalue(player) or not player then return false end
		local role = UnitGroupRolesAssigned(target)
		return not issecretvalue(role) and role == "TANK"
	end

	function Shy.Threat(unit, mode)
		if mode == "off" then return nil, false end
		local status = UnitThreatSituation("player", unit)
		if status == nil then return nil, false end
		if issecretvalue(status) then
			if not IsInGroup() then return nil, false end
			local tanking = UnitDetailedThreatSituation("player", unit)
			if not issecretvalue(tanking) and tanking == nil then return nil, false end
			if IsTank(mode) then return nil, true, tanking end
			return nil, true, tanking, true
		end
		if not IsInGroup() then return nil, true end
		if IsTank(mode) then
			if status >= 2 then
				local lead = UnitThreatPercentageOfLead("player", unit)
				if lead ~= nil and not issecretvalue(lead) then
					return Clamp((lead - LEAD_LEVEL) / (LEAD_SAFE - LEAD_LEVEL)), true
				end
				local step = UnitThreatLeadSituation("player", unit)
				if step ~= nil and not issecretvalue(step) and LEAD_STEPS[step] then return LEAD_STEPS[step], true end
				return status == 3 and 1 or 0.4, true
			end
			if status == 1 then return 0.15, true end
			if Theirs(unit) then return "theirs", true end
			return 0, true
		end
		if status >= 2 then return 0, true, nil, true end
		if status == 1 then return 0.1, true, nil, true end
		local _, _, share = UnitDetailedThreatSituation("player", unit)
		if share ~= nil and not issecretvalue(share) then
			return Clamp((PULL - share) / (PULL - PULL_FAR)), true, nil, true
		end
		return 1, true, nil, true
	end
end

-- Watches threat on your target and every nameplate, during combat in a group.
--   Shy.Aggro.Want(id, on)   turns it on or off for one addon (id: any unique name). It runs while anyone wants it.
--   Shy.Aggro.Watched()      whether anyone wants it. The aggro sound can't play otherwise.
--   Shy.Aggro.Worst()        the lowest margin (see Shy.Threat), or nil
--   Shy.Aggro.Loose()        as a tank: how many mobs are attacking someone who isn't a tank. nil otherwise.
-- Bus SHY_AGGRO (change) when something changed:
--   "lost"     as a tank: a mob you had is on someone who isn't a tank
--   "pulled"   not as a tank: a mob is now on you
--   "back"     you got a lost one back
--   nil        only Worst or Loose changed
-- The warning sound for "lost" and "pulled" plays here, so two addons showing the same warning don't both play it.
do
	local A = { wanted = {} }
	Shy.Aggro = A
	local EVERY = 0.2      -- seconds between checks
	local GAP = 3          -- at least this many seconds between two sounds
	local worst, loose
	local held = {}        -- mob -> true while it's on you, "lost" after a tank lost it
	local soundAt = 0
	local driver

	local function Readable(v) return not issecretvalue(v) and v ~= nil end

	-- units: the unit tokens to check. marks: what identifies each mob when its GUID is secret (in dungeons): its
	-- nameplate, or "target". seen: the mobs met in this check.
	local units, marks, seen = {}, {}, {}
	local function Units()
		local n = 0
		for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
			if not plate:IsForbidden() and plate.unitToken then
				n = n + 1
				units[n], marks[n] = plate.unitToken, plate
			end
		end
		if UnitExists("target") and not C_NamePlate.GetNamePlateForUnit("target") then
			n = n + 1
			units[n], marks[n] = "target", "target"
		end
		return n
	end

	-- When one check finds several changes, only the highest is reported.
	local RANK = { lost = 3, pulled = 2, back = 1 }
	local change
	local function Note(what)
		if not change or RANK[what] > RANK[change] then change = what end
	end

	local Look = Shy.Clocked("aggro: a look in a fight", function()
		local tank = Shy.ThreatRole() == "tank"
		local mode = tank and "tank" or "dps"
		local least, count = nil, 0
		change = nil
		wipe(seen)
		local n = IsInGroup() and Units() or 0
		for i = 1, n do
			local unit = units[i]
			local guid = UnitGUID(unit)
			local key = Readable(guid) and guid or marks[i]
			local can = UnitCanAttack("player", unit)
			if not seen[key] and Readable(can) and can then
				seen[key] = true
				local m = Shy.Threat(unit, mode)
				if type(m) == "number" then
					if least == nil or m < least then least = m end
					if tank and m == 0 then count = count + 1 end
				end
				local status = UnitThreatSituation("player", unit)
				if Readable(status) then
					if status >= 2 then
						if held[key] == "lost" then Note("back")
						elseif held[key] == nil and not tank then Note("pulled") end
						held[key] = true
					elseif held[key] == true then
						if tank and m ~= "theirs" then
							held[key] = "lost"
							Note("lost")
						else
							held[key] = nil
						end
					end
				end
			end
		end
		for key in pairs(held) do
			if not seen[key] then held[key] = nil end
		end
		for i = 1, n do units[i], marks[i] = nil, nil end
		if not tank or not IsInGroup() then count = nil end
		local moved = change ~= nil or least ~= worst or count ~= loose
		worst, loose = least, count
		if (change == "lost" or change == "pulled") and Shy.ThreatSound() and GetTime() - soundAt > GAP then
			soundAt = GetTime()
			PlaySound(SOUNDKIT.UI_RAID_BOSS_WHISPER_WARNING, "Master")
		end
		if moved then Shy:Fire("SHY_AGGRO", change) end
	end)

	local function Wake()
		local on = next(A.wanted) ~= nil and UnitAffectingCombat("player") == true
		driver:SetShown(on)
		if on then
			Look()
			return
		end
		wipe(held)
		wipe(seen)
		if worst ~= nil or loose ~= nil then
			worst, loose = nil, nil
			Shy:Fire("SHY_AGGRO", nil)
		end
	end

	function A.Want(id, on)
		A.wanted[id] = on and true or nil
		Wake()
	end
	function A.Watched() return next(A.wanted) ~= nil end
	function A.Worst() return worst end
	function A.Loose() return loose end

	driver = CreateFrame("Frame")
	driver:Hide()
	local wait = 0
	driver:SetScript("OnUpdate", function(_, dt)
		wait = wait - dt
		if wait > 0 then return end
		wait = EVERY
		Look()
	end)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", Wake)
	Shy:On("SHY_THREAT_ROLE", function()
		wipe(held)
		Wake()
	end)
end

-- Game settings an addon holds
--
--   Shy.Hold(setting, value)   keeps a game setting (CVar) at `value`, even if something else changes it. Call it on
--                              every load, by login at the latest. nil lets go and puts the old value back.
--   Shy.Holding()              whether this character has old values saved
--   Shy.Unhold()               puts every old value back. Nothing is held again this session.
--
-- The old value is saved per character in ShyCoreDB.held. It's put back at the first login where no addon holds the
-- setting, say because that addon was turned off. A value you changed yourself meanwhile is left alone.
-- When something changes a held setting, it's set back a frame later. Doing it inside CVAR_UPDATE would let the
-- event's later listeners act on the wrong value.
-- Some settings, like the nameplate ones, can't be set in combat, so all of them wait for it to end.

local holds = {}      -- setting -> its held value, as text
local refused = {}    -- setting -> true: the game wouldn't accept it, so it isn't tried again this session
local loggedIn, putting = false, false

-- CVars are text: "0" and "0.000000" are the same value.
local function Same(a, b)
	if a == b then return true end
	local x, y = tonumber(a), tonumber(b)
	return x ~= nil and x == y
end

-- This character's old values: setting -> { old value, held value }. nil if there are none, unless `make`.
local function Had(make)
	local all = ShyCoreDB.held
	if not all then
		if not make then return nil end
		all = {}
		ShyCoreDB.held = all
	end
	local me = P.Character()
	if not all[me] and make then all[me] = {} end
	return all[me]
end

local function Put(setting)
	local value = holds[setting]
	local now = C_CVar.GetCVar(setting)
	if now == nil or refused[setting] or Same(now, value) or InCombatLockdown() then return end
	C_CVar.SetCVar(setting, value)
	-- The game can refuse a change without an error, so read it back.
	if not Same(C_CVar.GetCVar(setting), value) then
		refused[setting] = true
		return
	end
	local had = Had(true)
	if had[setting] == nil then had[setting] = { now, value } else had[setting][2] = value end
end

local function PutAll()
	for setting in pairs(holds) do Put(setting) end
end

local watch = CreateFrame("Frame")

-- Sets the held settings, and puts back the old value of those nothing holds any more. First runs at login, after
-- every addon had its chance to call Hold.
local function Settle()
	loggedIn = true
	PutAll()
	local had = Had()
	if not had then return end
	if InCombatLockdown() then
		watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	for setting, kept in pairs(had) do
		if holds[setting] == nil then
			if Same(C_CVar.GetCVar(setting), kept[2]) then C_CVar.SetCVar(setting, kept[1]) end
			had[setting] = nil
		end
	end
	if next(had) == nil then ShyCoreDB.held[P.Character()] = nil end
end

watch:SetScript("OnEvent", function(_, event, setting, value)
	if event ~= "CVAR_UPDATE" then
		if loggedIn then Settle() else PutAll() end
	elseif holds[setting] ~= nil and not putting and not Same(value, holds[setting]) then
		putting = true
		C_Timer.After(0, function()
			putting = false
			PutAll()
		end)
	end
end)

local released = false   -- set by Shy.Unhold

function Shy.Hold(setting, value)
	if released then return end
	if value == nil then
		if holds[setting] == nil then return end
		holds[setting] = nil
		if InCombatLockdown() then return end   -- Settle puts it back after combat
		local had = Had()
		local kept = had and had[setting]
		if kept then
			if Same(C_CVar.GetCVar(setting), kept[2]) then C_CVar.SetCVar(setting, kept[1]) end
			had[setting] = nil
		end
		return
	end
	holds[setting] = tostring(value)
	watch:RegisterEvent("CVAR_UPDATE")
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	if loggedIn then Put(setting) end
end

function Shy.Holding()
	local had = Had()
	return had ~= nil and next(had) ~= nil
end

-- For Shy.Leave, when you go back to the standard UI.
function Shy.Unhold()
	released = true
	wipe(holds)
	local had = Had()
	if not had then return end
	for setting, kept in pairs(had) do
		if Same(C_CVar.GetCVar(setting), kept[2]) then C_CVar.SetCVar(setting, kept[1]) end
	end
	ShyCoreDB.held[P.Character()] = nil
end

-- Game settings that hold several switches
--
-- Some CVars pack several on/off switches into one value, like which nameplates stack. `index` is the one
-- C_CVar.GetCVarBitfield takes.
--
--   Shy.Flag(setting, index)          whether that switch is on; nil if there's no such setting
--   Shy.SetFlags(setting, switches)   sets the switches in { [index] = true or false } and leaves the others alone.
--                                     Returns false if any didn't take. CVAR_UPDATE fires after each one, so
--                                     listeners can see the setting half changed. Don't call it in combat for
--                                     nameplate settings: they're locked.
do
	function Shy.Flag(setting, index)
		if C_CVar.GetCVar(setting) == nil then return nil end
		return C_CVar.GetCVarBitfield(setting, index) == true
	end

	-- The game can refuse a change without an error, so read them back.
	local function Reads(setting, switches)
		for index, on in pairs(switches) do
			if (C_CVar.GetCVarBitfield(setting, index) == true) ~= (on == true) then return false end
		end
		return true
	end

	function Shy.SetFlags(setting, switches)
		if C_CVar.GetCVar(setting) == nil then return false end
		for index, on in pairs(switches) do
			if (C_CVar.GetCVarBitfield(setting, index) == true) ~= (on == true) then
				C_CVar.SetCVarBitfield(setting, index, on == true)
			end
		end
		return Reads(setting, switches)
	end
end

-- Whether the game shows nameplates at all
--
--   Shy.PlatesShown()              false when both enemy and friendly player nameplates are off, which is what the
--                                  game's key for all nameplates does. Any we turned on should hide too then.
--   bus SHY_PLATES_SHOWN (shown)   a frame after it changes, and after the first of those settings to change

local PLATE_SWITCHES = { nameplateShowEnemies = true, nameplateShowFriendlyPlayers = true }

function Shy.PlatesShown()
	return C_CVar.GetCVar("nameplateShowEnemies") == "1" or C_CVar.GetCVar("nameplateShowFriendlyPlayers") == "1"
end

do
	local shown, telling
	local switches = CreateFrame("Frame")
	switches:RegisterEvent("CVAR_UPDATE")
	switches:SetScript("OnEvent", function(_, _, setting)
		if not PLATE_SWITCHES[setting] or telling then return end
		-- The key changes both settings, so wait a frame and fire once.
		telling = true
		C_Timer.After(0, function()
			telling = false
			local now = Shy.PlatesShown()
			if now == shown then return end
			shown = now
			Shy:Fire("SHY_PLATES_SHOWN", now)
		end)
	end)
end

-- Lifecycle

-- Runs when an addon's files are done: loads the right profile's settings, sets a.db and calls OnLoad.
local fresh = {}   -- addons LoadAddOn was just called for, until Adopt has run for them
local function Adopt(a)
	fresh[a.name] = nil
	if a.savedVariables then
		a.isNew = _G[a.savedVariables] == nil   -- it has never saved settings on this account
		_G[a.savedVariables] = _G[a.savedVariables] or {}
		if ShyCoreDB then Store().seen[a.name] = true end
		-- Before Pour, which looks up this character's profile.
		if a == Shy.core then
			local folded, why = pcall(P.Fold)
			if not folded then geterrorhandler()(why) end
		end
		-- pcall so a broken profile can't stop the addon from loading.
		local ok, err = pcall(Pour, a)
		if not ok then geterrorhandler()(err) end
		a.db = Shy.MergeDefaults(_G[a.savedVariables], a.defaults or {})
	elseif ShyCoreDB then
		Store().seen[a.name] = true   -- Carried.Met needs these too
	end
	-- Shy.SetCensus asked for it before the reload. Started here so it covers every addon that loads after.
	if a == Shy.core and a.db and a.db.census then
		a.db.census = nil
		census.Start()
	end
	SafeCall(a, "OnLoad")
	a.adopted = true
	Shy:Fire("SHY_ADDON_LOADED", a)
end

-- Loads your class's addon (X-Shy-Class in its .toc) at login. The other classes' never load. If it's off in the
-- game's addon list, it's turned on once per character; turn it off after that and it stays off. ShyCoreDB.woken
-- remembers: { [character] = { [addon] = true } }.
local function Classed()
	local class, guid = UnitClassBase("player"), UnitGUID("player")
	local me = P.Character()
	ShyCoreDB.woken = ShyCoreDB.woken or {}
	local woken = ShyCoreDB.woken[me] or {}
	local late = {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Class") == class and not C_AddOns.IsAddOnLoaded(name) then
			local on = C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None
			if not on and not woken[name] then
				C_AddOns.EnableAddOn(name, guid)
				C_AddOns.SaveAddOns()
				woken[name] = true
				on = true
			end
			if on then
				fresh[name] = true
				local loaded = C_AddOns.LoadAddOn(name)
				-- ADDON_LOADED normally fires inside LoadAddOn and runs Adopt. This is for when it didn't.
				local a = byName[name]
				if loaded and a and fresh[name] then Adopt(a) end
				fresh[name] = nil
				if not loaded then late[#late + 1] = name end
			end
		end
	end
	if next(woken) then ShyCoreDB.woken[me] = woken end
	-- The game can refuse to load an addon that was just turned on. A reload loads it.
	if #late > 0 then
		Shy.Reload(("%s was off for this character. Reload to turn it on."):format(table.concat(late, ", ")), true)
	end
end

-- The other addons ("parts": X-Shy-Load: setup in their .toc) load at login, once this character has started setup.
-- Until then only ShyCore runs and the game looks unchanged. A part loads after those in its OptionalDeps.
--   Shy.Bare()    true when parts are installed but weren't loaded, because this character hasn't started setup
--   Shy.Begin()   marks setup as started: parts load from the next login or reload
--   Shy.Join()    marks it as started and carries on without a reload
--   Shy.Unbegin() takes that back, when setup is closed without ever being finished
--   Shy.OnStarted(fn)   runs fn once: at login if setup was started, else when it starts. For anything in ShyCore
--                       that changes how the game looks.
-- It's saved in ShyCoreDB.setup.chars[character].started. A finished setup (done or settled) counts as started.
local bare = false
function Shy.Bare() return bare end

function Shy.OnStarted(fn)
	local ran = false
	local function Run()
		if ran then return end
		ran = true
		fn()
	end
	Shy:On("SHY_LOGIN", function()
		if not bare then Run() end
	end)
	Shy:On("SHY_JOINED", Run)
end

local function Records()
	local db = ShyCoreDB
	db.setup = db.setup or {}
	db.setup.chars = db.setup.chars or {}
	return db.setup
end

-- Carried over: setup once had no choice of parts and turned every one on. A character set up back then keeps that:
-- at one login, every part is turned on again, and each addon's `before` settings (see NewAddon) are applied.
-- ShyCoreDB.setup.chars[character].carried records that it's done.
--   Shy.Carrying()   true during that login
--
-- Carried holds this and the other login fixes below. `mine` is always this character's record in setup.chars.
--   SetUp(mine)      whether the character has finished setup
--   Carry()          turns the parts on, before they load
--   Before()         applies the `before` settings, after every OnLogin
local Carried = { on = false }
function Shy.Carrying() return Carried.on end

function Carried.SetUp(mine) return mine ~= nil and (mine.done ~= nil or mine.settled == true) end

local function Started()
	local mine = Records().chars[P.Character()]
	return mine ~= nil and (mine.started == true or Carried.SetUp(mine))
end

function Carried.Carry()
	local mine = Records().chars[P.Character()]
	if not Carried.SetUp(mine) or mine.carried then return end
	mine.carried, Carried.on = true, true
	local guid = UnitGUID("player")
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then
			C_AddOns.EnableAddOn(name, guid)
		end
	end
	C_AddOns.SaveAddOns()
end

function Carried.Before()
	local settings = Shy.Settings
	if not (Carried.on and settings and settings.Batch and settings.Change) then return end
	settings.Batch(function()
		for _, a in ipairs(Shy.order) do
			if a.before and a.db and not a.asleep then
				for key, value in pairs(a.before) do settings.Change(a.suffix, key, value) end
			end
		end
	end)
end

-- Newly installed parts. The game turns a new addon on for every character, but a character should only get it if its
-- setup choice would have included it (Carried.Held). If not, it's turned off here, once.
-- mine.parts lists the parts a character already knows. Those are never touched again: they're the player's choice.
-- A character without that list knows every part that has ever loaded on the account (ShyCoreDB.seen).
-- `seen` used to leave out parts without saved settings, so QUIET names the ones every older character knows.
Carried.QUIET = { ShyWay = true }

-- Whether a character's setup choice (mine.start) includes a part. "all": Everything. "game": Choose your own, which
-- adds nothing by itself. "default", or nil on older records: Recommended, the parts with X-Shy-Default.
function Carried.Held(mine, name)
	if mine.start == "game" then return false end
	return mine.start == "all" or GetMeta(name, "X-Shy-Default") == "1"
end

-- names: the parts about to load; wanted: the same as a set, updated here. Returns the names that still should.
function Carried.Met(names, wanted, guid)
	local mine = Records().chars[P.Character()]
	if not mine then return names end
	local known, seen = mine.parts, Store().seen
	local kept, dropped = {}, false
	for _, name in ipairs(names) do
		local met
		if known then met = known[name] == true else met = seen[name] == true or Carried.QUIET[name] == true end
		if met or Carried.on or GetMeta(name, "X-Shy-Always") == "1" then
			kept[#kept + 1] = name
		elseif Carried.Held(mine, name) then
			kept[#kept + 1] = name
			Carried.Add(mine, name)
		else
			wanted[name], dropped = nil, true
			C_AddOns.DisableAddOn(name, guid)
			Carried.Mark(mine, name)
		end
	end
	if dropped then C_AddOns.SaveAddOns() end
	Carried.Meet(mine)
	return kept
end

-- Marks every installed part as known. A list made here is complete, so it doesn't need Carried.Mend.
function Carried.Meet(mine)
	if not mine.parts then mine.parts, mine.mended = {}, true end
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" then mine.parts[name] = true end
	end
end

-- New parts that were left off (mine.new). They're offered on the card after an update and marked in the /shy window,
-- until you turn them on or off, answer the card or save setup.
--   Shy.IsNew(name)    whether a part still waits for an answer
--   Shy.NewParts()     -> { name, ... } all of those that are still installed and off
--   Shy.Unnew(name)    marks one as answered; nil: all of them
-- Parts that were turned on for you (mine.added), which the card tells you about once.
--   Shy.Added()        -> { name, ... } those still installed and on      Shy.Unadd()   forgets them, once told
-- Parts you turned off yourself (mine.off), so nothing turns them on again by itself. Shy.Bring clears it.
--   Shy.Refuse(name)   remembers one; nil: forgets all, when you pick Recommended or Everything again
function Carried.Mark(mine, name)
	mine.new = mine.new or {}
	mine.new[name] = true
end

function Carried.Add(mine, name)
	mine.added = mine.added or {}
	mine.added[name] = true
end

local function Mine()
	return ShyCoreDB and ShyCoreDB.setup and ShyCoreDB.setup.chars and ShyCoreDB.setup.chars[P.Character()]
end

function Shy.IsNew(name)
	local mine = Mine()
	return mine ~= nil and mine.new ~= nil and mine.new[name] ~= nil
		and C_AddOns.GetAddOnEnableState(name, UnitGUID("player")) == Enum.AddOnEnableState.None
end

function Shy.Refuse(name)
	local mine = Mine()
	if not mine then return end
	if not name then
		mine.off = nil
		return
	end
	mine.off = mine.off or {}
	mine.off[name] = true
end

function Shy.NewParts()
	local mine = ShyCoreDB and Records().chars[P.Character()]
	local out = {}
	if not (mine and mine.new) then return out end
	local guid = UnitGUID("player")
	for name in pairs(mine.new) do
		-- Uninstalled, or turned on some other way.
		if not C_AddOns.DoesAddOnExist(name) or C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None then
			mine.new[name] = nil
		else
			out[#out + 1] = name
		end
	end
	if next(mine.new) == nil then mine.new = nil end
	table.sort(out)
	return out
end

function Shy.Unnew(name)
	local mine = Mine()
	if not (mine and mine.new) then return end
	if name then mine.new[name] = nil end
	if name == nil or next(mine.new) == nil then mine.new = nil end
end

function Shy.Added()
	local mine, out = Mine(), {}
	if not (mine and mine.added) then return out end
	local guid = UnitGUID("player")
	for name in pairs(mine.added) do
		if C_AddOns.DoesAddOnExist(name) and C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None then
			out[#out + 1] = name
		end
	end
	table.sort(out)
	return out
end

function Shy.Unadd()
	local mine = Mine()
	if mine then mine.added = nil end
end

-- Parts that became recommended after a character was set up. If it chose Recommended, they're turned on once
-- (Carried.Rounds), unless the player turned them off (mine.off).
-- mine.defaults lists the recommended parts a character already got. Without that list, they're the ones that were
-- recommended when it was set up (mine.done).
-- RECOMMENDED: the time() each part became recommended. One that isn't listed always was.
-- NAMED: parts that were always in Recommended, though their .toc said so only later. Never counted as new.
Carried.RECOMMENDED = { ShyPanel = 1797567906, ShyTip = 1797567906, ShyGear = 1797786000,
	ShyRecap = 1797887400, ShyDots = 1797887400, ShyHots = 1797887400 }
Carried.NAMED = { ShyQuest = true }

-- Setup used to save Choose your own as Recommended. So a Recommended record without `sure` is checked once: if most
-- of the parts recommended back then are off, it was really Choose your own. With fewer than FEW such parts
-- there's too little to go on, and the record is kept.
Carried.FEW = 3
function Carried.Own(guid)
	local mine = Records().chars[P.Character()]
	if not (mine and Carried.SetUp(mine)) or mine.sure or Carried.on then return end
	mine.sure = true
	if mine.start ~= nil and mine.start ~= "default" then return end
	local since, all, off = mine.done or 0, 0, 0
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and GetMeta(name, "X-Shy-Default") == "1"
			and GetMeta(name, "X-Shy-Always") ~= "1" and (Carried.RECOMMENDED[name] or 0) <= since
			and (not mine.parts or mine.parts[name]) then
			all = all + 1
			if C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then off = off + 1 end
		end
	end
	if all >= Carried.FEW and off * 2 > all then mine.start = "game" end
end

function Carried.Rounds(guid)
	local mine = Records().chars[P.Character()]
	if not (mine and Carried.SetUp(mine)) then return end
	local fresh = mine.defaults == nil
	mine.defaults = mine.defaults or {}
	local since, brings = mine.done or 0, mine.start ~= "game" and mine.start ~= "all" and not Carried.on
	local brought = false
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and GetMeta(name, "X-Shy-Default") == "1" then
			-- An older version offered these on the card and saved them as "recommended". Those come on too.
			local waited = mine.new ~= nil and mine.new[name] == "recommended"
			local newer = not mine.defaults[name] and not Carried.NAMED[name]
				and (not fresh or (Carried.RECOMMENDED[name] or 0) > since)
			mine.defaults[name] = true
			if waited then Shy.Unnew(name) end
			if (newer or waited) and brings and not (mine.off and mine.off[name])
				and C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then
				C_AddOns.EnableAddOn(name, guid)
				Carried.Add(mine, name)
				brought = true
			end
		end
	end
	if brought then C_AddOns.SaveAddOns() end
end

-- Setup showed every part, so there's nothing left to offer or tell.
Shy:On("SHY_SETUP_SAVED", function()
	local mine = Mine()
	if mine then mine.new, mine.added, mine.defaults = nil, nil, nil end
end)

-- Repairs a mistake in the first version that kept mine.parts: it took the QUIET parts for new ones and turned them
-- off on characters that already used them. For a character set up before then (COUNTED, as a time()), a TAKEN part
-- that is off is turned on again if its setup choice includes it, else offered as new. Once (mine.mended).
Carried.COUNTED = 1797297640
Carried.TAKEN = { ShyWay = true }
function Carried.Mend(guid)
	local mine = Records().chars[P.Character()]
	if not (mine and mine.parts) or mine.mended then return end
	mine.mended = true
	local before = (mine.done ~= nil and mine.done < Carried.COUNTED) or (mine.done == nil and mine.settled == true)
	if not before then return end
	local back = false
	for name in pairs(Carried.TAKEN) do
		if C_AddOns.DoesAddOnExist(name) and C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then
			if Carried.Held(mine, name) then
				C_AddOns.EnableAddOn(name, guid)
				back = true
			else
				Carried.Mark(mine, name)
			end
		end
	end
	if back then C_AddOns.SaveAddOns() end
end

-- Parts with X-Shy-Always aren't a choice. If one is off, it's turned on once per character (mine.ours), without
-- saying so. Turn it off in the game's addon list after that and it stays off.
function Carried.Ours(guid)
	local mine = Records().chars[P.Character()]
	if not (mine and Started()) then return end
	local brought = false
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and GetMeta(name, "X-Shy-Always") == "1"
			and not (mine.ours and mine.ours[name]) then
			mine.ours = mine.ours or {}
			mine.ours[name] = true
			-- Take it off the card too.
			Shy.Unnew(name)
			if mine.added then mine.added[name] = nil end
			if mine.off then mine.off[name] = nil end
			if C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then
				C_AddOns.EnableAddOn(name, guid)
				brought = true
			end
		end
	end
	if brought then C_AddOns.SaveAddOns() end
end

function Shy.Begin()
	local chars, me = Records().chars, P.Character()
	chars[me] = chars[me] or {}
	chars[me].started = true
	-- Or the next login would take it for an old character and turn every part on.
	chars[me].carried = true
	-- Setup shows every installed part, so they're all known now.
	Carried.Meet(chars[me])
end

-- Parts that are loaded stay so until a reload. Does nothing once setup was finished.
function Shy.Unbegin()
	local mine = Records().chars[P.Character()]
	if not mine or Carried.SetUp(mine) then return end
	mine.started = nil
end

-- Loads the parts that are on, or sets `bare`. login: at login, which also runs the Carried fixes. Returns true if
-- all loaded, false if the game refused one, nil if there were none to load.
local function Family(login)
	Carried.Carry()
	local guid = UnitGUID("player")
	if login then
		Carried.Ours(guid)
		Carried.Own(guid)
		Carried.Mend(guid)
		Carried.Rounds(guid)
	end
	local names, wanted = {}, {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and not C_AddOns.IsAddOnLoaded(name)
			and C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None then
			names[#names + 1], wanted[name] = name, true
		end
	end
	if #names == 0 then
		if login and Started() then Carried.Met(names, wanted, guid) end
		return
	end
	if not Started() then
		bare = true
		return
	end
	if login then
		names = Carried.Met(names, wanted, guid)
		if #names == 0 then return end
	end
	local asked, late = {}, {}
	local function Load(name)
		if asked[name] then return end
		asked[name] = true   -- before the loop, since two addons can name each other in OptionalDeps
		for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(name) }) do
			if wanted[dep] then Load(dep) end
		end
		fresh[name] = true
		local loaded = C_AddOns.LoadAddOn(name)
		local a = byName[name]
		if loaded and a and fresh[name] then Adopt(a) end   -- as in Classed
		fresh[name] = nil
		if not loaded then late[#late + 1] = name end
	end
	for _, name in ipairs(names) do Load(name) end
	if #late > 0 and Shy.Reload then
		Shy.Reload(("%s didn't load. Reload to try again."):format(table.concat(late, ", ")), true)
	end
	return #late == 0
end

-- An addon loaded after login has missed PLAYER_LOGIN and PLAYER_ENTERING_WORLD. A frame that registers for either
-- must also call Shy.Entered(frame) right after registering. Its OnEvent is then called with the missed events once
-- its addon has loaded.
-- Parts normally load inside ShyCore's PLAYER_LOGIN handler. It isn't certain the game still sends that event to
-- frames registered during it, so a probe frame finds out, and the event is only passed on if the game didn't.
local MISSED = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }
local entering   -- the frames passed to Shy.Entered while addons are loading; nil otherwise

function Shy.Entered(frame)
	if entering then entering[#entering + 1] = frame end
end

-- frames is nil when a nested login already handled them.
local function Tell(frames, events)
	if not frames then return end
	for _, frame in ipairs(frames) do
		local script = frame:GetScript("OnEvent")
		for _, event in ipairs(events) do
			if script and frame:IsEventRegistered(event) then
				local ok, err = pcall(script, frame, event, false, false)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
end

-- Calls load() to load addons after login, then gives them what they missed: OnLogin, their SHY_LOGIN listeners, and
-- their frames' events. Returns what load() returned, or false if it failed.
local function LateIn(load)
	local had = #Shy.order
	-- This can run during login, or inside itself, so the outer lists are put back afterwards.
	local outerHeard, outerFrames = lateLogin, entering
	lateLogin, entering = {}, {}
	local ok, result = pcall(load)
	if not ok then geterrorhandler()(result) end
	for i = had + 1, #Shy.order do LogIn(Shy.order[i]) end
	local heard, frames = lateLogin, entering
	lateLogin, entering = outerHeard, outerFrames
	for _, fn in ipairs(heard) do
		local called, why = pcall(fn)
		if not called then geterrorhandler()(why) end
	end
	Tell(frames, MISSED)
	return ok and result
end

-- Starts setup without a reload. Every part is turned off first, so the game still looks unchanged; setup's first page
-- then turns on the ones you pick (Shy.Bring). Only your class's addon loads here. Returns false when the game
-- refused to load something, which a reload fixes.
function Shy.Join()
	Shy.Begin()
	if not bare then return true end
	bare = false
	local guid = UnitGUID("player")
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" and not C_AddOns.IsAddOnLoaded(name) then
			C_AddOns.DisableAddOn(name, guid)
		end
	end
	C_AddOns.SaveAddOns()
	local whole = LateIn(function()
		local ok, all = pcall(Family)
		if not ok then geterrorhandler()(all) end
		local fine, err = pcall(Classed)
		if not fine then geterrorhandler()(err) end
		return { ok and all ~= false }   -- nil means there was nothing to load
	end)
	Shy:Fire("SHY_JOINED")
	return type(whole) == "table" and whole[1] == true
end

-- Asleep: a part turned off without a reload. It stays loaded, but does nothing you can see. An addon supports this
-- with either of these; one without them turns off at the next reload.
--   rest = { [key] = value }   in its NewAddon info, or a function that returns it: the settings (paths in T.db)
--                              that turn everything off. They're set while it sleeps and put back when it wakes.
--   T:OnSleep(), T:OnWake()    anything else it must do. T.asleep is already set in OnSleep, and cleared in OnWake.
-- The settings from before it slept are the ones saved, so other characters on the same profile aren't affected.
-- A sleeping addon isn't in Shy.addons and gets no addon messages.
-- Bus: SHY_SLEPT (addon) once it sleeps, SHY_JOINED once it wakes.
local function Restful(a) return a ~= nil and (a.rest ~= nil or a.OnSleep ~= nil) end

local function Rest(a)
	local rest = a.rest
	if type(rest) == "function" then rest = rest() end
	return rest or {}
end

local resting = false   -- true while the code below changes settings, so SHY_SETTING can tell that from the player

-- Deep comparison of two saved values.
local function Alike(x, y)
	if type(x) ~= "table" or type(y) ~= "table" then return x == y end
	for k, v in pairs(x) do
		if not Alike(v, y[k]) then return false end
	end
	for k in pairs(y) do
		if x[k] == nil then return false end
	end
	return true
end

local function Sleep(a)
	if a.asleep then return end
	local kept, saved = {}, {}
	-- kept: the rest settings' old values, for Wake. saved: every T.db field that changed, for logout.
	a.asleep = { kept = kept, saved = saved }
	local before = a.db and Shy.CopyTable(a.db) or {}
	resting = true
	Shy.Settings.Batch(function()
		for key, value in pairs(Rest(a)) do
			kept[key] = Shy.Settings.Value(a.suffix, key)
			Shy.Settings.Change(a.suffix, key, value)
		end
	end)
	resting = false
	for key, was in pairs(before) do
		if a.db and not Alike(was, a.db[key]) then saved[key] = was end
	end
	SafeCall(a, "OnSleep")
	if Shy.addons[a.suffix] == a then Shy.addons[a.suffix] = nil end
	Shy:Fire("SHY_SLEPT", a)
end

-- For a part that is on although all its settings still have their `rest` values, so nothing of it would show. That
-- can be left over from before a reload. Sets them to their defaults. If even one differs, the player has changed
-- it, and nothing is touched.
local function Unrest(a)
	local rest = Rest(a)
	if next(rest) == nil or not (Shy.Settings and Shy.Settings.Entry) then return end
	for key, value in pairs(rest) do
		local m = Shy.Settings.Entry(a.suffix, key)
		if not m or not Alike(Shy.Settings.Get(m), value) then return end
	end
	resting = true
	Shy.Settings.Batch(function()
		for key in pairs(rest) do
			local default = Shy.Settings.Default(Shy.Settings.Entry(a.suffix, key))
			if default ~= nil then Shy.Settings.Change(a.suffix, key, default) end
		end
	end)
	resting = false
end

local function Wake(a)
	local was = a.asleep
	if not was then return end
	a.asleep = nil
	Shy.addons[a.suffix] = a
	SafeCall(a, "OnWake")
	resting = true
	Shy.Settings.Batch(function()
		for key, value in pairs(was.kept) do Shy.Settings.Change(a.suffix, key, value) end
	end)
	resting = false
	Unrest(a)
	Shy:Fire("SHY_JOINED")
end

-- Whether an addon is loaded but turned off (Shy.Drop).
function Shy.Asleep(a) return a ~= nil and a.asleep ~= nil end

-- Turning on one of a sleeping part's `rest` settings yourself wakes the part. That setting keeps your new value; the
-- others go back to their old ones. Changes made by code (setup, a theme, another addon) don't wake it.
Shy:On("SHY_SETTING", function(a, key, value)
	if resting or not (a and a.asleep) or value == nil then return end
	if Shy.Settings.ByCode and Shy.Settings.ByCode() then return end
	local rest = Rest(a)
	if rest[key] == nil or rest[key] == value then return end
	a.asleep.kept[key] = nil
	Shy.Bring(a.name)
end)

-- Before the game saves (logout or reload), sleeping parts get their old settings back.
do
	local out = CreateFrame("Frame")
	out:RegisterEvent("PLAYER_LOGOUT")
	out:SetScript("OnEvent", function()
		for _, a in ipairs(Shy.order) do
			if a.asleep and a.db then
				for key, was in pairs(a.asleep.saved) do a.db[key] = was end
			end
		end
	end)
end

-- A choice made for a part that hasn't loaded yet, which the part picks up when it logs in.
--   Shy.Pend(name, value)   saves it; nil removes it
--   Shy.Pended(name)        returns it and removes it
-- Saved in ShyCoreDB.pendingBy[character][name]. That's kept account-wide, so it survives a change of profile. Older
-- versions saved it in db.pending, inside the profile, which is still read.
local function Picks(make)
	local db = Shy.core and Shy.core.db
	if not db then return nil, nil end
	local me = P.Character()
	if make then
		db.pendingBy = db.pendingBy or {}
		db.pendingBy[me] = db.pendingBy[me] or {}
	end
	return db.pendingBy and db.pendingBy[me], db
end

function Shy.Pend(name, value)
	local mine, db = Picks(value ~= nil)
	if mine then mine[name] = value end
	if db and db.pending then db.pending[name] = nil end
end

function Shy.Pended(name)
	local mine, db = Picks()
	local value = mine and mine[name]
	if mine then mine[name] = nil end
	if value == nil and db and db.pending then value = db.pending[name] end
	if db and db.pending then db.pending[name] = nil end
	return value
end

-- Every installed part, in the game's addon list order. Each is a table:
--   name, title    its folder; its short name (X-Shy-Feature)
--   words, group   its description (the .toc's Notes); its group, a key of Shy.CATEGORIES
--   on             turned on for this character, and not asleep
--   loaded         its code is loaded, asleep or not
--   asleep         loaded, but turned off without a reload
--   live           it can turn off without a reload
--   with           names of the parts that get turned on with it (X-Shy-With)
--   default        it's in setup's Recommended (X-Shy-Default: 1)
--   always         always on, so never show it as a choice (X-Shy-Always: 1)
--   addon          its addon table, once loaded
function Shy.Features()
	local guid, out = UnitGUID("player"), {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name, _, notes = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" then
			local with = {}
			for part in (GetMeta(name, "X-Shy-With") or ""):gmatch("[^,%s]+") do with[#with + 1] = part end
			local loaded, a = C_AddOns.IsAddOnLoaded(name), byName[name]
			local asleep = loaded and Shy.Asleep(a)
			out[#out + 1] = {
				name = name, title = GetMeta(name, "X-Shy-Feature") or (name:gsub("^Shy", "")),
				words = Tagline(notes) or "", group = GetMeta(name, "X-Shy-Group") or "more", with = with,
				loaded = loaded, asleep = asleep, live = not loaded or Restful(a), addon = loaded and a or nil,
				default = GetMeta(name, "X-Shy-Default") == "1", always = GetMeta(name, "X-Shy-Always") == "1",
				on = not asleep and C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None,
			}
		end
	end
	return out
end

-- Turns a part off for this character. Returns true if it needs a reload to go away.
function Shy.Drop(name)
	Shy.Unnew(name)
	if Shy.Unreload then Shy.Unreload("part:" .. name) end   -- cancels the reload Shy.Bring may have asked for
	C_AddOns.DisableAddOn(name, UnitGUID("player"))
	C_AddOns.SaveAddOns()
	if not C_AddOns.IsAddOnLoaded(name) then return false end
	local a = byName[name]
	if not Restful(a) then return true end
	Sleep(a)
	return false
end

-- Puts every part to sleep, for Shy.Leave. Each then undoes what it changed in the game before the reload. Their
-- settings are kept.
function Shy.RestAll()
	for _, a in ipairs(Shy.order) do
		if a ~= Shy.core and Restful(a) and not a.asleep then
			local done, why = pcall(Sleep, a)
			if not done then geterrorhandler()(why) end
		end
	end
end

-- Returns the name of a loaded addon that needs a reload to notice `name`: one that has it in OptionalDeps, which are
-- only looked at while loading, and doesn't use T:With for it. nil if there's none.
local function WaitingFor(name)
	for i = 1, C_AddOns.GetNumAddOns() do
		local other = C_AddOns.GetAddOnInfo(i)
		local a = other and byName[other]
		if other and other ~= name and C_AddOns.IsAddOnLoaded(other) and not (a and a.takes and a.takes[name]) then
			for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(other) }) do
				if dep == name then return other end
			end
		end
	end
end

-- Turns a part on for this character: wakes it, or loads and logs it in, then fires SHY_JOINED. Returns false when it
-- will only load at the next reload: setup hasn't started (Shy.Bare), or the game refused to load it now.
function Shy.Bring(name)
	Shy.Unnew(name)
	local mine = Mine()
	if mine and mine.off then mine.off[name] = nil end
	if Shy.Unreload then Shy.Unreload("part:" .. name) end   -- cancels the reload asked for when it was turned off
	local guid = UnitGUID("player")
	C_AddOns.EnableAddOn(name, guid)
	C_AddOns.SaveAddOns()
	local woken = byName[name]
	if woken and woken.asleep then
		Wake(woken)
		return true
	end
	if bare then return false end
	local loaded = LateIn(function()
		fresh[name] = true
		local done = C_AddOns.LoadAddOn(name)
		local a = byName[name]
		if done and a and fresh[name] then Adopt(a) end
		fresh[name] = nil
		if done and a and not a.asleep then Unrest(a) end
		return done
	end)
	if loaded then
		Shy:Fire("SHY_JOINED")
		if WaitingFor(name) and Shy.Reload then
			local title = C_AddOns.GetAddOnMetadata(name, "X-Shy-Feature") or name
			Shy.Reload(title .. " is ready after a quick reload.", true, "part:" .. name)
		end
	end
	return loaded and true or false
end

local unrested   -- Unrest has run for every addon this session
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- the realm's name is known by now, so P.Fold runs again
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("BN_CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local a = byName[...]
		if a then Adopt(a) end
	elseif event == "PLAYER_LOGIN" then
		-- Everything loads here, before the first OnLogin.
		entering = {}
		local probe = CreateFrame("Frame")
		probe:RegisterEvent("PLAYER_LOGIN")
		probe:SetScript("OnEvent", function(self) self.heard = true end)
		local ok, err = pcall(Family, true)
		if not ok then geterrorhandler()(err) end
		if not bare then
			ok, err = pcall(Classed)
			if not ok then geterrorhandler()(err) end
		end
		for _, a in ipairs(Shy.order) do LogIn(a) end
		ok, err = pcall(Carried.Before)
		if not ok then geterrorhandler()(err) end
		local frames = entering
		entering = nil
		-- By the next frame the probe knows whether the game sent the event to new frames too (see Shy.Entered).
		C_Timer.After(0, function()
			probe:UnregisterAllEvents()
			if not probe.heard then Tell(frames, { "PLAYER_LOGIN" }) end
		end)
		Shy:Fire("SHY_LOGIN")
		ok, err = pcall(Settle)
		if not ok then geterrorhandler()(err) end
		-- Not in the next frame: after a reload in combat, the lockdown starts once this event is over.
		if Shy.Housings then Shy.Housings.Groups.Lay() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		local ok, err = pcall(P.Fold)
		if not ok then geterrorhandler()(err) end
		if not unrested then
			unrested = true
			C_Timer.After(0, function()
				for _, a in ipairs(Shy.order) do
					if Restful(a) and a.db and not a.asleep then
						local done, why = pcall(Unrest, a)
						if not done then geterrorhandler()(why) end
					end
				end
			end)
		end
	elseif event == "CHAT_MSG_ADDON" then
		local prefix, text, channel, sender = ...
		if prefix ~= Shy.COMM_PREFIX then return end
		local suffix, body = text:match("^([^\t]*)\t(.*)$")
		local a = suffix and Shy.addons[suffix]
		if not a then return end
		SafeCall(a, "OnComm", body, sender, channel)
		Shy:Fire("SHY_COMM", a, body, sender, channel)
	elseif event == "BN_CHAT_MSG_ADDON" then
		local prefix, text, _, senderID = ...
		if prefix ~= Shy.COMM_PREFIX then return end
		local suffix, body = text:match("^([^\t]*)\t(.*)$")
		local a = suffix and Shy.addons[suffix]
		if not a then return end
		SafeCall(a, "OnBNComm", body, senderID)
		Shy:Fire("SHY_BN_COMM", a, body, senderID)
	end
end)

-- `internal` keeps ShyCore out of the lists of addons.
Shy.core = Shy:NewAddon(CORE, {
	suffix = "Core",
	icon = Shy.ICON,
	smallIcon = Shy.SMALL_ICON,
	internal = true,
	savedVariables = "ShyCoreDB",
	-- strength: the Background setting, how solid panels are, in percent (Theme.lua).
	defaults = { splash = true, minimap = true, minimapAngle = 200, hud = {}, theme = { mode = "class", hue = 212 },
		strength = 55, immersion = { immersive = false, fade = false },
		headRest = true,   -- the plate at the top always shows your level and zone (Notices.lua)
		edgeArt = false,   -- draw a look's corner art along the screen's edge too (Meet.lua)
		-- groupStyle: backgrounds of docked groups, "preset" (the look's), "joined" or "separate" (Housings.lua).
		groupStyle = "preset",
		threat = { role = "auto", sound = true },   -- Shy.ThreatRole, Shy.ThreatSound
		grid = { shown = false, step = 32, snap = true, see = true },   -- Edit Mode's grid (Grid.lua)
		-- alerts: spell alerts (AlertRules.lua). cost: the mark on your power bar for a spell's cost (Cost.lua).
		alerts = { on = false, fight = true, early = 3 }, cost = { on = true, pick = {} },
		regen = true,   -- the five-second rule's spark on your mana bar (Regen.lua)
		editMode = "ours",   -- which Edit Mode opens: "ours" or "game" (HUD.Ours)
		moments = {} },   -- moment ("raid", "party"...) -> the layout to switch to (Moments.lua)
	keep = { profiles = true, uses = true, live = true, seen = true, held = true, pendingBy = true, woken = true, realms = true,
		builds = true, lineups = true, lineupMarks = true,   -- by character, whatever its profile
		lookTerminal = true, slotSquare = true,
		oneBackground = true, npcTopLeftSync = true, galleryFolds = true, galleryOpened = true,
		retailLook = true, gameTint = true, roadLook = true, fox = true },
	-- See Share.lua for the groups. `mine` is never shared.
	share = { look = "theme strength bar slotStyle slotGround wellArt health healthHSL", places = "hud minimapAngle",
		settings = "splash minimap gather rest immersion threat grid shows alerts cost regen editMode edgeArt groupStyle headRest",
		mine = "threat.role layouts layoutKey unkeyed layoutBar cost.pick moments locked lockHints",
		range = { minimapAngle = { 0, 360 }, ["alerts.early"] = { 1, 5 } } },
})
