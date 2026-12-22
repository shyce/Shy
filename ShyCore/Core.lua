-- ShyCore: addon registration, the message bus, profiles and addon comms.
--
-- In an addon's .toc:   ## Dependencies: ShyCore
--
--   local T = Shy:NewAddon(..., {
--       suffix = "Tip",                         -- shown as "Shy" + "Tip"
--       icon = "Interface\\AddOns\\ShyTip\\Media\\ShyTip",            -- where its pictures are, by name
--       smallIcon = "Interface\\AddOns\\ShyTip\\Media\\ShyTipSmall",  -- round, for a minimap button or a notice
--       mark = ...,                             -- what stands for it wherever it is shown (icon .. "Mark" if nil)
--       category = "interface",                 -- where it's listed with no X-Shy-Group in its .toc (Shy.GroupOf)
--       tagline = "...",                        -- optional; the .toc's Notes (without its slash command) if nil
--       savedVariables = "ShyTipDB",            -- optional; becomes T.db with defaults merged in
--       defaults = { ... },
--       keep = { key = true },                  -- optional; saved keys that are account-wide, not per profile
--       share = { settings = "size look", mine = "names" },   -- optional; which settings a code carries (Share.lua).
--                                               -- One not named stays yours
--       rest = { enabled = false },             -- optional; turned off with no reload (see "Asleep" below)
--       before = { enabled = true },            -- optional; on for a character set up before (see "Carried over")
--       recommend = function() return { ... } end,   -- optional; settings it started recommending later, in
--                                               -- rounds, offered to profiles from before (Recommend.lua)
--   })
--   function T:OnSleep() end  T:OnWake()        -- optional; more to do as it's turned off or on with no reload
--   function T:OnLoad() end                     -- ADDON_LOADED; T.db is ready
--   function T:OnLogin() end                    -- PLAYER_LOGIN
--   function T:OnComm(msg, sender, channel) end -- from another player's copy of this addon
--   function T:OnBNComm(msg, gameAccountID) end -- the same over Battle.net, from that game account
--   function T:OpenWindow() end                 -- optional; opened from the minimap menu and the hub
--
--   T:Print(msg)   T:ResetDB()   T:SendComm(msg, channel, target)   T:SendBNComm(msg, gameAccountID)
--   T:Once(flag, fn)                            -- fn(settings) once per account, on T.db and every profile's copy;
--                                               -- `flag` must be named in `keep`
--   T:With(name, load, login)                   -- work that needs another part, done whenever it comes in (below)
--   T:Settings(list)   T:Command(word, help, fn)   T:OpenOptions()   -- its settings and its words after /shy (Hub.lua)
--   Shy:On(event, fn)   Shy:Off(event, fn)   Shy:Fire(event, ...)
--   Shy:OnFor(event, key, fn)   Shy:OffFor(event, key, fn)   -- only when the event's first value is `key`
--   Shy:After(event, fn)                        -- once every listener of a fire has had its turn
--   Shy.WhenSeen(region, key, fn)   Shy.EachSeen(set, fn)   -- see "Out of sight" below
--   Shy.Profiles                               -- see "Profiles" below
--   Shy.Hold(setting, value)                    -- see "Game settings an addon holds" below
--   Shy.Plural(noun)   Shy.Count(n, noun)       -- "Stranglethorn Tigresses", "3 wolves"
--
-- Bus events: SHY_ADDON_LOADED (addon), SHY_LOGIN, SHY_COMM (addon, msg, sender, channel),
-- SHY_BN_COMM (addon, msg, gameAccountID), SHY_THEME (accent changed, Theme.lua), SHY_SLEPT (addon turned off with no reload), SHY_JOINED (a part came on)

local CORE = ...
Shy = {}
local Shy = Shy

local GetMeta = C_AddOns.GetAddOnMetadata

Shy.MEDIA = "Interface\\AddOns\\ShyCore\\Media\\"
Shy.FONT = Shy.MEDIA .. "LilitaOne.ttf"             -- display font (Latin only)
-- The rounded and text fonts hold every alphabet but Chinese and Korean (Latin, Cyrillic, Greek, Thai),
-- symbols, arrows, box drawing and one-color emoji, so anything a player types draws in one face.
Shy.FONT_ROUNDED = Shy.MEDIA .. "NunitoExtraBold.ttf" -- player-made text (names) and numbers
Shy.FONT_TEXT = Shy.MEDIA .. "NunitoSansText.ttf"   -- running text (chat); Shy.UI.TextFont picks the cut
Shy.FONT_TEXT_LARGE = Shy.MEDIA .. "NunitoSansTextLarge.ttf" -- lighter cut for sizes 16 and up
-- Small numbers on icons (an aura's time and stacks, a slot's count, a button's key): wide-open counters and
-- distinct glyphs (1, 3, 6, 8, 9, 0) built for small-size legibility. Latin only.
Shy.FONT_NUMBER = Shy.MEDIA .. "AtkinsonHyperlegibleNext-Bold.ttf"
Shy.ICON = Shy.MEDIA .. "ShyCore"
Shy.SMALL_ICON = Shy.MEDIA .. "ShyRound"
Shy.COMM_PREFIX = "Shy"
-- Shy.wings.chat / .meter / .tracker = { left, top, right, bottom }: how far a skinned wing's art
-- reaches past its Blizzard frame (negative when inside); nil while unskinned. Set by the addon that
-- skins it, read by ShyDock. The tracker's top is inverted: how far its art starts below the frame's top.
Shy.wings = {}
Shy.addons = {}   -- by suffix
Shy.order = {}    -- in load order
local byName = {}

-- Words

-- English plurals, by the last word of a name, or the one before "of" ("Sister of Pain").
local PLURAL = {
	-- One the rules get wrong.
	irregular = { man = "men", woman = "women", child = "children", person = "people", foot = "feet", tooth = "teeth",
		goose = "geese", mouse = "mice", louse = "lice", ox = "oxen", die = "dice", leaf = "leaves", loaf = "loaves",
		thief = "thieves", wolf = "wolves", elf = "elves", dwarf = "dwarves", half = "halves", calf = "calves",
		self = "selves", shelf = "shelves", sheaf = "sheaves", scarf = "scarves", knife = "knives", wife = "wives",
		life = "lives", hoof = "hooves", staff = "staves", cactus = "cacti", fungus = "fungi", larva = "larvae" },
	-- The same for one and many.
	same = { deer = true, sheep = true, fish = true, moose = true, bison = true, swine = true, trout = true,
		salmon = true, cod = true, species = true, series = true, aircraft = true, offspring = true },
	-- Ends in "man" but isn't one ("Shamans", not "Shamen").
	mans = { human = true, shaman = true, talisman = true, caiman = true, cayman = true, german = true },
	-- Ends in "ch" said as "k" ("Matriarchs").
	harsh = { monarch = true, matriarch = true, patriarch = true, stomach = true, epoch = true, eunuch = true },
	-- Ends in "o" and takes "es".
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
	-- As it was written: "Watchman" is "Watchmen", "WOLF" is "WOLVES".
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

-- "1 wolf", "3 wolves". `many` stands in for a plural the rules don't know.
function Shy.Count(n, noun, many)
	return n .. " " .. (n == 1 and noun or many or Shy.Plural(noun))
end

-- Pixels a unit where a region stands, or nil while that can't be told (its scale is secret, or not laid out yet).
-- The one measure the theme and the UI lay art on (UI.Per).
function Shy.Per(region)
	local scale = region and region:GetEffectiveScale()
	if not scale or issecretvalue(scale) or scale <= 0 then return nil end
	return scale / PixelUtil.GetPixelToUIUnitFactor()
end

-- How see-through a frame is drawn, its parents' fade counted. nil when the game won't say: a secret, or none yet.
function Shy.Alpha(frame)
	local alpha = frame:GetEffectiveAlpha()
	if alpha == nil or issecretvalue(alpha) then return nil end
	return alpha
end

-- Tables

-- Tables used again (Shy.Pool). A table taken from a pool counts as a new one: its turn goes up. So a cache
-- that knows a table by the table itself (the card a frame laid last) keeps its turn too, and sees when the
-- table now holds something else. A table put back twice is kept once, so it is never handed to two owners.
--   local pool = Shy.Pool.New(most[, reset])   reset(t) readies a table taken again (wipe if nil)
--   pool:Get() -> t    pool:Put(t) -> whether it was kept    pool:Size()    pool:Clear()
--   Shy.Pool.Turn(t)          how many times t was handed out again (0: never)
--   Shy.Pool.Touch(t)         t was changed where it stands: its turn goes up as if handed out again
--   Shy.Pool.Same(t, turn)    whether t still holds what it held at that turn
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

-- What an addon's work costs, piece by piece: every handler the game calls into it is timed under a name,
-- with whatever it calls in other addons. Nothing here reads, formats or prints; the monitor does.
--   Shy.Clocked(name, fn) -> fn, timed:  calls, ms, the worst call and when, and while detail is on the
--                            KB each run made (a run the game cleaned up inside counts as a collection)
--   Shy.Clock(name[, addon]) -> the entry;  clock:Lap(ms[, kb]) adds a lap timed by hand
--   Shy.Clocks() -> every entry by name (Shy.clocks);  Shy.ClocksSince() -> when they were last reset
--   Shy.ResetClocks()
--   Shy.ClockDetail(on) -> on:  the monitor's switch; closed, a clocked call costs two reads of the
--                            stopwatch and one call, as ever; detail adds two reads of the heap to each
--   Shy.ClockMeasure(name, runs, done) -> true: the clock's next `runs` calls go through the game's own
--                            measure (exact time, bytes made and freed); done(results) once they have
--   Shy.AddonOf(level) -> the Shy addon whose file is `level` calls up (1: the caller), "ShyCore" else
-- An entry: { name, addon, group, calls, ms, most, mostAt, kb, collected }: the addon whose file registered
-- it, and the words before the first colon of its name (its subsystem).
local clocks, clockedAt = {}, GetTime()
Shy.clocks = clocks
local detail = false
local slots = setmetatable({}, { __mode = "k" })   -- each wrapper's slot { clock, fn, run }, while it lives

-- Whose file a call came from (`level` calls up from the caller of Caller), and its file:line.
local function Caller(level)
	local line = debugstack(level + 1, 1, 0)
	-- (Read from tainted code in a fight, the stack is secret: nobody's, then.)
	if issecretvalue(line) or not line then return "ShyCore", nil end
	-- (The game writes `[...File.lua]:12:`, a string chunk `File.lua"]:12:`.)
	local file, at = line:match("([%w_]+%.lua)[%]\"]*:(%d+)")
	return line:match("AddOns[/\\](Shy[%w_]*)[/\\]") or "ShyCore", file and (file .. ":" .. at) or nil
end
function Shy.AddonOf(level)
	return (Caller((level or 1) + 1))
end
local Entry = {}
Entry.__index = Entry
-- (addon: given, or read from the stack: Clock, the API function, then the addon's own file, whose
-- file:line the entry keeps as `where`.)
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
-- Hitches: a clocked call of HITCH.item ms or more, and a frame that came HITCH.frame ms or more after the
-- one before (all the game spent, drawing too), each written down with what can tell its cause: the largest
-- clocked call of the frame (the outermost, where calls nest) and the change in the game's memory over it. A
-- drop in memory with no big call is the game cleaning up, which no clock shows.
--   Shy.Spike(what, ms[, note])   write one down      Shy.ResetSpikes()
--   Shy.Spikes() -> list, total   newest first, each { at, what, ms, note }; total: all ever written
--   Shy.HITCH = { item, frame, keep }   the limits in ms, and how many are kept
local HITCH = { item = 8, frame = 50, keep = 40 }
Shy.HITCH = HITCH
local spikes, spiked, spikeTotal = {}, 0, 0
local worst, worstMs = nil, 0   -- the largest clocked call since the last frame began
-- A measurement's own cost (the task manager's walk of every addon's memory, which the game makes in one go) is
-- no hitch of the game's: Shy.Excuse() from inside it, and neither the call nor the frame it ran in is written down.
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
	-- (A loading screen is no hitch: the frame after one is not looked at.)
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
local timed = setmetatable({}, { __mode = "k" })   -- every handler a clock times (the census leaves them be)
function Shy.Clocked(name, fn)
	local clock = Clock(name)
	local slot = { clock = clock, fn = fn }
	slot.run = detail and Detailed(slot) or fn
	slots[slot] = true
	local run = function(...) return Took(clock, debugprofilestop(), slot.run(...)) end
	timed[run] = true
	return run
end

-- The census: what the clocks miss. While it is on, every OnUpdate and OnEvent a Shy addon sets with no clock
-- round it is timed under where it was set ("unclocked: ShyDock/Move.lua:295 OnUpdate"), so the monitor lists
-- it with the rest. It looks at every script set in the game (a post-hook on the widgets' own SetScript) and
-- takes only those set from a Shy file, so it is off unless asked for, and runs for one session: asked for, it
-- starts with the next reload and is off again at the one after (whatever it did, logging in again ends it).
--   Shy.SetCensus(on)   asked for (ShyCoreDB.census) or taken back      Shy.Census() -> on now
-- What ShyCore's own files set as they load is set before it starts, and is not in it.
-- (No edit box among the widgets asked for their methods: one made, even unseen, takes the keyboard.)
-- (The mouse's scripts too: a click on an option runs its handler and whatever that applies, in no clock.)
local census = { on = false, SCRIPTS = { OnUpdate = true, OnEvent = true, OnClick = true, OnMouseUp = true, OnMouseDown = true,
	OnValueChanged = true, OnEnter = true, OnLeave = true }, DEEP = 6, KEPT = 12,
	WIDGETS = { "Frame", "Button", "CheckButton", "StatusBar", "ScrollFrame", "Slider" } }
function Shy.Census() return census.on end
function Shy.SetCensus(on)
	if not ShyCoreDB then return end
	ShyCoreDB.census = on and true or nil
	if not on then ShyCoreDB.censusUnread = nil end
end
-- Whose line set a script: the nearest file on the stack above the hook (the game's own functions between have
-- none), DEEP calls up at most. A Shy addon's: the addon, the file, the line. Any other file's, the game's
-- included: nil, and the script is never touched.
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
-- A script just set: one of ours with no clock is set again, timed.
function census.Set(frame, script, fn)
	if census.setting or not census.SCRIPTS[script] or type(fn) ~= "function" or timed[fn] then return end
	local run = census.runs[fn]
	if not run then
		local stack = debugstack(2, census.DEEP, 0)
		-- (Set from tainted code in a fight, the stack is secret and can't be read: the script is left alone.)
		if issecretvalue(stack) or not stack then return end
		local addon, file, line = census.Setter(stack)
		if not addon then
			-- (One that names no file at all, or a Shy file behind another's, was not taken: the first few are
			-- kept, to see why.)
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
	-- (Weak both ways: a run holds the function it times, and the game's Lua would keep the pair for ever by a weak
	-- key alone. The frame whose script it is holds the run; once that is set anew, both go.)
	census.on, census.runs = true, setmetatable({}, { __mode = "kv" })
	census.unread = {}
	if ShyCoreDB then ShyCoreDB.censusUnread = census.unread end
	local seen = {}
	for _, kind in ipairs(census.WIDGETS) do
		-- (One of each kind, made only to be asked for its methods: hidden, taking no mouse.)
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
	local clock = Clock(name, addon)   -- (not a tail call: the owner is read from this frame's caller)
	return clock
end

-- Lines an addon adds to the game's tooltips (TooltipDataProcessor's post-call), each on a clock of its own named
-- for whose they are: a hover runs them all, and the monitor says which of them cost it what.
--   Shy.OnTip(kind, name, fn)   kind: an Enum.TooltipDataType, or TooltipDataProcessor.AllTypes
function Shy.OnTip(kind, name, fn)
	local label = "tip lines: " .. name
	Clock(label, Shy.AddonOf(2))   -- (named for the addon asking; Clocked takes the clock as it stands)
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

-- Whether a clock has a handler to route through a measure (a lap clock, or the bus's, has none).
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

-- An event's list is never changed in place: On and Off put a new one in its stead, so a Fire under way
-- goes on through the list it began with, and firing copies nothing.
local listeners = {}
local owners = setmetatable({}, { __mode = "k" })   -- a listener's addon, for the detail clocks
local sites = setmetatable({}, { __mode = "k" })    -- and its file:line
local afters = {}   -- event -> what runs once every listener has had its turn (Shy:After)

-- (lateLogin: while the family joins after you logged in, what its addons ask to hear at login. Shy.Join calls them.)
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

-- A listener for one subject of an event: called only when the event's first value is `key` (a box for the
-- SHY_HUD_* events, an id, a kind of change), so a piece that cares about its own box isn't called for every
-- box on the screen. Kept as the plain lists are (a new list in place of the old), and run after them.
local keyed = {}   -- event -> key -> { fn, ... }
function Shy:OnFor(event, key, fn)
	if key == nil then return Shy:On(event, fn) end
	local byKey = keyed[event]
	if not byKey then
		byKey = setmetatable({}, { __mode = "k" })   -- a box gone is a key gone
		keyed[event] = byKey
	end
	local list = { unpack(byKey[key] or {}) }
	list[#list + 1] = fn
	byKey[key] = list
	owners[fn], sites[fn] = Caller(2)
	if not listeners[event] then listeners[event] = {} end   -- so Fire looks
	return fn
end

-- A pass over what an event's listeners left undone: run once they all have had their turn, each fire.
function Shy:After(event, fn)
	local list = { unpack(afters[event] or {}) }
	list[#list + 1] = fn
	afters[event] = list
	owners[fn], sites[fn] = Caller(2)
	if not listeners[event] then listeners[event] = {} end   -- so Fire looks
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

-- One listener's error never stops the others. Each event's listeners are timed together as "bus EVENT"
-- (ShyCore's, since the game charges it with them); in detail, each listener also as "bus EVENT → Addon File.lua
-- line", so the monitor can show whose work it was and where.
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

-- Out of sight
--
-- Work a change asks of what can't be seen (a housing in a shut window, its slots) waits until it shows: a theme
-- change dresses what you see at once, and a window the moment it opens.
--   Shy.WhenSeen(region, key, fn) -> true when it waits, false when the region is in sight (do it now); a font object
--                                     stands on no frame, so false
-- fn(key) runs once, as the nearest of the region's frame and its parents that is hidden shows (a window opened, a
-- page in it turned to), before anything else waiting there that was asked for later. A job is its fn and its key: asked again it waits
-- once, and found in sight its wait is let go. fn takes the key, so a job holds nothing of its own. Nothing waits on
-- a protected frame, in a fight or out of one: false there. The game refuses to show or hide its own secure frame in
-- a fight while it carries a script of ours (an action button the game hides when empty).
--   Shy.EachSeen(set, fn)   fn(region) for every region `set` holds as a key: now for one in sight, else as it shows
--
-- A texture's gradient, from one color to another, with nothing made: the game takes the two colors' numbers as
-- it is called, so one pair kept here serves every texture. (A color made anew is a table of every method it has.)
--   Shy.Gradient(texture, "HORIZONTAL" or "VERTICAL", r, g, b, a, r2, g2, b2, a2)
do
	local from, to = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)
	function Shy.Gradient(texture, way, r, g, b, a, r2, g2, b2, a2)
		from.r, from.g, from.b, from.a = r, g, b, a or 1
		to.r, to.g, to.b, to.a = r2, g2, b2, a2 or 1
		texture:SetGradient(way, from, to)
	end
end

-- Cached class color from C_ClassColor.GetClassColor (which allocates a fresh table per call).
--   Shy.ClassColor(class) -> color object ({ r, g, b, ... }) or nil; safe for secret values.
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

-- A frame the game shows and hides with a value it keeps from us (an aura button of its own container) takes no
-- script: with one on it the game's own SetShown is refused. Whoever is handed such a frame says so once. Nothing
-- waits on it to show: what a change asks of it is done now, or waits on a hidden frame of ours above it.
-- The game also shuts such a frame to us while it keeps auras secret: any call into it is then refused as
-- forbidden. Ask Shy.Sealed before calling into one. Shy.WhenSeen asks for you: a job for a sealed frame waits
-- until auras are told again.
--   Shy.Scriptless(frame)   it takes no script of ours       Shy.IsScriptless(frame) -> true for one
--   Shy.Sealed(frame) -> true while no call into it is allowed
--   Shy.AnyScriptless() -> true once any frame was said to be one (until then nobody need ask)
do
	local scriptless = setmetatable({}, { __mode = "k" })
	local any = false
	function Shy.Scriptless(frame) scriptless[frame], any = true, true end
	function Shy.IsScriptless(frame) return scriptless[frame] == true end
	function Shy.AnyScriptless() return any end
	function Shy.Sealed(frame) return scriptless[frame] == true and C_Secrets.ShouldAurasBeSecret() end
	-- Jobs for sealed frames, in order: { fn, key, fn, key, ... }, each once.
	local kept = setmetatable({}, { __mode = "k" })     -- fn -> key -> true while it waits
	local queue = {}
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
	-- (The next frame: the game says a restriction ended while it still holds.)
	free:SetScript("OnEvent", function() if #queue > 0 then C_Timer.After(0, Freed) end end)
	local waits = setmetatable({}, { __mode = "k" })    -- fn -> key -> the frame it waits on last
	local at = setmetatable({}, { __mode = "k" })       -- hidden frame -> { fn, key, fn, key, ... } in order
	local hooked = setmetatable({}, { __mode = "k" })   -- frames whose OnShow runs them (false: one that can't take it)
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
	-- The nearest of the frame and its parents not shown: it shows before the frame can be seen.
	-- A look change asks this for a window's hundred parts in a row. The hidden frame found is kept for the asked frame
	-- and every parent passed on the way up. It is used only in the same frame (foundAt) and while still hidden.
	-- The tables are never wiped: refilling a wiped table allocates.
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
		-- (Waiting already on a frame still hidden: nothing more to ask.)
		local was = waiting and waiting[key]
		if was then
			local shown = was:IsShown()
			if not issecretvalue(shown) and not shown then return true end
		end
		-- (A texture or words: the frame it is on. A font object is on none: nothing to wait for.)
		local frame = region
		local hidden = C_Secrets.ShouldAurasBeSecret()   -- the game keeps auras from us now
		if frame and not frame.HookScript then
			local up = frame.GetParent
			if not up then return false end
			if hidden then
				-- (A region on a sealed frame may be shut as its frame is: it waits with it.)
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
		-- (One that takes no script: the nearest hidden frame above it that does.)
		while shut and scriptless[shut] do shut = Shut(shut:GetParent()) end
		if not shut then return false end
		local can = hooked[shut]
		-- (One found unable to tell us stays so: the work is done now, as the first time, and nothing is asked again.)
		if can == false then return false end
		if not can then
			-- (A protected frame never takes our OnShow: see the header.)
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
		if waiting[key] == shut then return true end   -- (listed there already)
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
-- What the game says of you, read once for the whole family and kept. Ask here, and listen on the bus, instead
-- of the game's own events: the game sends those for every coin looted and every glance at the spellbook. The bus
-- speaks only when something really changed.
--   Shy.Money() -> the copper you carry           bus SHY_MONEY (now, was): it changed, for whoever shows every coin
--   Shy.MoneyEdges(owner, crossed) -> the owner's list of prices, emptied: fill it as you weigh the gold. crossed
--                                  (now, was) runs only when the gold crosses one (enough is >= a price). Gold
--                                  between two prices, or above them all, wakes nobody: a coin is one compare.
--   Shy.Ruleset([realm]) -> "PvP", "RP", "Normal" or "Hardcore": the ruleset you play under, as your realm's name says
--                                  it ("... Realm 4 PvP"); with a realm's name, that one's. nil while the name is empty
--                                  (the game says it a moment into a session). Hardcore can't be told from a name alone.
--   Shy.RealmOf(guid) -> the realm a character's GUID says it lives on ("Player-6930-..." -> "6930"), readable at once
--   Shy.SameServer(guid, c, ruleset) -> whether a character ({ faction }) plays where you do: on your realm, and on a
--                                  PvP one your side too. ruleset: your realm's, where the game hasn't said it yet.
--   Shy.Spells() -> how many times your spellbook has changed (0: not read yet)
--                                                 bus SHY_SPELLS: a spell learned or lost, or one to come or gone.
--                                                 Said once as the book is first read, too.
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

	-- Your realm's name ("CAMWOW US2 Realm 4 PvP"; normalized: as a full name writes it, "CAMWOWUS2Realm4PvP").
	-- A moment into a session the game may still give an empty one. Then it's the name the game gave before
	-- for this realm, to any character of yours, kept for the account (ShyCoreDB.realms). nil until either is known.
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

	-- The book, item by item: its kind and its base spell. Learning turns one to come into one known. A level
	-- adds ones to come. True when anything moved. The last read is written over, so nothing new is made.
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

	-- The prices gold is weighed against: owner -> { copper, ..., crossed = fn }. The band is the nearest price at
	-- or below the gold and the nearest above it, worked out again only after a list or the gold changed.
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

	-- Who a coin woke: each owner with a price between the gold it had and the gold it has.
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
	events:RegisterEvent("PLAYER_LOGIN")   -- (the gold as the game first knows it, if anyone asked before)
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
-- The game says when its loading screen goes up and when it comes down, just before the world is seen. Work nobody
-- needs to watch is served under it, and what is left is done as it comes down. It is up while the family loads
-- (a login, a reload), so it is taken for up until the game has said you are logged in and it has come down.
--   Shy.Loading() -> true while the screen is up
--   Shy.AfterLoading(fn)    fn() as the screen next comes down, before the first frame seen; at once where none is up
--   bus "SHY_LOADING", up   as it goes up (true) and as it has come down (false, after the jobs above)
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
		-- (A job that asks for another runs it at once: the screen is down.)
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
-- The game says where the player stands on a map as a vector, and where that is in the world as another: each a
-- table with every method of a vector written into it, made anew at each asking (two a reading: 3.6 KB, by the
-- monitor's count of a reading four times a second). UnitPosition says the same place in plain numbers, which
-- make nothing. Once it has been seen to agree with the game's vectors (which of its two is north is learned by
-- comparing them) it is read instead, and held against them again every CHECK seconds on the move, every STILL
-- seconds standing, and at once when the zone changes. Where it says nothing (an instance) or does not agree,
-- the vectors are read as before.
--   Shy.Here([fresh]) -> continent, north, west   nil where the game says nothing (an instance, a loading screen)
--   Shy.Stand() -> north, west, up | nil          where the player stands by UnitPosition alone, on whatever map
--                                                 (an instance's too, should the game say it there): nil where it
--                                                 says nothing, withholds it, or which of its two is north has
--                                                 not been learned yet this session (it is, out of doors)
--   Shy.HereOn([fresh]) -> map, x, y              the map the game puts the player on, and where on it (0 to 1);
--                                                 x nil where it says nothing
--   Shy.MapInfo(map) -> the game's table for a map (name, mapType, parentMapID), asked once and kept: read only
--   Shy.MapFrame(map) -> { continent, north, west, north across, west across } | false
--                                                 how a map lies on its continent: its top left corner and how
--                                                 far it runs each way (asked once a map); false for one with no
--                                                 place in the world
-- A reading by vectors is kept for the frame (the minimap, the arrows and the card ask in one); `fresh` reads again
-- whatever was read this frame (a ticker, an event: where the player is now).
do
	local here = { CHECK = 1, STILL = 5, FLIGHT = 5, NEAR = 1, SAME = 0.0005, at = -1, checked = -math.huge, loose = {} }
	Shy.here = here   -- (for a test of how the place is read)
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

	-- What the game says of a map (its name, kind, parent): a new table at every asking, and the same all session.
	-- Asked once a map and kept. Shared by all who ask: read it, never write into it.
	local infos = {}
	function Shy.MapInfo(map)
		if not map then return nil end
		local info = infos[map]
		if info == nil then
			info = C_Map.GetMapInfo(map)
			-- (Nothing said: asked again next time.)
			if info == nil then return nil end
			infos[map] = info
		end
		return info
	end

	-- Which of UnitPosition's two is north: 1 the first, 2 the second; nil where neither way is the place.
	local function Agree(a, b, north, west)
		if abs(a - north) < here.NEAR and abs(b - west) < here.NEAR then return 1 end
		if abs(b - north) < here.NEAR and abs(a - west) < here.NEAR then return 2 end
	end

	-- The game's own answer, by its vectors; and UnitPosition (a, b on `instance`) held against it.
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
			-- (Which of the two is north is the game's own way, the same on every map: kept once learned.)
			here.north1 = here.order or here.north1
			-- (Where they agree, the place said is UnitPosition's, as at every other frame. The vectors' differs by a
			-- little, and what slides by it would hop there and back once a check.)
			if here.order == 1 then
				here.north, here.west = a, b
			elseif here.order == 2 then
				here.north, here.west = b, a
			end
			-- (A map that does not lie on its continent as one rectangle: where on it is the game's to say each time.)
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

	-- (Another zone, another floor of one, a loading screen: what agreed a moment ago is asked again.)
	local zones = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
		zones:RegisterEvent(event)
	end
	zones:SetScript("OnEvent", function() here.checked = -math.huge end)
end

-- Motion and drivers
--
-- What follows you (an arrow, a distance, a pin on the minimap) has nothing to do while you stand: your place and
-- the way you face can't change. The game says when a key or the mouse starts and stops moving, turning or looking
-- round. What moves you with no key held (a flight, a boat, a lift, a fall, a knock, the rest of a jump) is seen by
-- a slow look at where you stand, and that look is also what ends it: you are still once nothing is held and two
-- looks agree.
--   Shy.Moving() -> true while your place or your facing can be changing
--   bus SHY_MOVING (moving)   it began, or it ended
-- A flight moves you along a line the data already holds: where you will stand is known from take-off, so what
-- follows your own feet (a route, an arrow, a distance) has nothing to work out until you land.
--   Shy.Carried() -> true while a flight carries you
--   bus SHY_CARRIED (carried)   it took off, or it landed
--
-- A driver is a frame's OnUpdate that rests: set while there is something to do, taken off while there isn't.
--   Shy.Driver(frame, name, fn[, follows[, every]]) -> driver
--       fn(elapsed) -> true to run again next frame;  name: its clock;  follows: it also runs while you move
--       (true: however you move, as what shows the world does; "afoot": not while a flight carries you)
--       every: run by a timer every `every` seconds instead of each frame. fn gets the seconds since its last run, 0
--       on the first after a rest. Waking it never runs it sooner than `every` after the last run.
--   driver:Wake([seconds])   something changed: fn runs from the next frame, for at least `seconds`
--   driver:Rest()            off now, whatever fn said
--   driver:Awake() -> whether it runs
--   driver:Pace(every)       another pace for one made with `every` (the timer already pending keeps its time)
-- It starts awake, and wakes as its frame shows (hidden, a frame runs no OnUpdate: what changed meanwhile was not
-- seen). Whoever changes what fn reads wakes it. Nothing else may set the frame's OnUpdate.
do
	local motion = { on = false, held = 0, LOOK = 0.3, SAME = 0.0005,
		EVENTS = { PLAYER_STARTED_MOVING = 1, PLAYER_STARTED_TURNING = 1, PLAYER_STARTED_LOOKING = 1,
			PLAYER_STOPPED_MOVING = -1, PLAYER_STOPPED_TURNING = -1, PLAYER_STOPPED_LOOKING = -1 } }
	Shy.motion = motion   -- (for a test of how it is read)
	local followers = setmetatable({}, { __mode = "k" })
	local abs = math.abs

	function Shy.Moving() return motion.on end
	function Shy.Carried() return motion.carried == true end

	-- Followers woken: all of them, or those that follow your own feet (as a flight ends).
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

	-- A flight carries you: seen at the slow look, as it begins and as it ends.
	local function Carry()
		local carried = UnitOnTaxi("player") == true
		if carried == (motion.carried == true) then return end
		motion.carried = carried
		if not carried and motion.on then Wake(true) end
		Shy:Fire("SHY_CARRIED", carried)
	end

	-- Whether the place or the facing differs from the last look's. Where the game says neither (an instance),
	-- nothing can be seen to differ: the keys alone say.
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
			-- (A loading screen lets every key go, and puts you somewhere else.)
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

	-- A driver with a pace. One timer is pending at a time (`planned`). It survives Rest, so waking again can't run fn
	-- sooner than `every` seconds after the last run.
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
			-- Hidden, it stops, as an OnUpdate would. OnShow wakes it.
			if not frame:IsVisible() then
				driver.on = false
				return
			end
			local now = GetTime()
			local elapsed = driver.from and now - driver.from or 0
			driver.last, driver.from = now, now
			-- The next run is planned first, so an error in fn doesn't stop the driver for good.
			driver:Plan()
			run(frame, elapsed)
		end
	end

	function Shy.Driver(frame, name, fn, follows, every)
		local driver = setmetatable({ frame = frame, on = false, till = 0, woken = false }, every and Paced or Driver)
		Clock(name, Shy.AddonOf(2))   -- (named for the addon asking; Clocked takes the clock as it stands)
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

-- What an addon does, in a line: its .toc's Notes, without the slash command they end on. The one place
-- it is written; the game's addon list shows the Notes whole.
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
	a.smallIcon = a.smallIcon or a.icon   -- no mini icon yet
	a.mark = a.mark or (a.icon or Shy.ICON) .. "Mark"   -- (one with no art of its own wears the fox)
	if not Shy.addons[a.suffix] then table.insert(Shy.order, a) end
	Shy.addons[a.suffix] = a
	byName[name] = a
	return a
end

-- Where addons are listed (the /shy window, the minimap's menu, setup's Turn on) they stand under these, in this
-- order, and by name within each: where each shows, its TOC's X-Shy-Group. One with none (your class's) goes by
-- its `category`: FROM says where that stands.
Shy.CATEGORIES = {
	{ key = "screen", title = "On your screen" },
	{ key = "fight", title = "In a fight" },
	{ key = "windows", title = "Windows" },
	{ key = "leveling", title = "Questing and leveling" },
	{ key = "helpers", title = "Helpers" },
	{ key = "more", title = "More" },
}
local FROM = { combat = "fight", leveling = "leveling", items = "windows", social = "windows", interface = "more" }

-- Where an addon stands in a list: a key of Shy.CATEGORIES.
function Shy.GroupOf(a)
	return a.group or FROM[a.category] or "more"
end

-- The addons a list shows (none internal; only those `keep(a)` is true of, if given), by category:
-- { { key, title, addons }, ... }, only the categories that hold one.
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

-- Keys named in `keep` are account-wide and survive a reset.
function Addon:ResetDB()
	if not self.db then return end
	for key in pairs(self.db) do
		if not (self.keep and self.keep[key]) then self.db[key] = nil end
	end
	Shy.MergeDefaults(self.db, self.defaults or {})
end

-- Profiles
--
-- A profile is every addon's settings (T.db) together, the core's included (box positions, accent).
-- A character uses Global (the default), its own, or a custom named one.
--
-- Each addon's saved table stays one flat account-wide table holding one profile's settings at a
-- time (named in `live`); the others are copies in ShyCoreDB.profiles. Settings are swapped as an
-- addon loads, before it sees T.db, so a switch takes effect on reload: P.Use, P.CopyFrom and
-- P.Fresh return true when a reload is needed. A new profile is a copy of the current settings
-- and needs none.
--
--   ShyCoreDB.profiles[name] = { kind = "global" | "character" | "custom", data = { [addon] = settings } }
--   ShyCoreDB.uses[character] = name     nil: Global
--   ShyCoreDB.live[addon] = name         nil: Global. NONE: no profile's (P.CopyFrom, P.Fresh)
--   ShyCoreDB.seen[addon] = true         every addon that ever saved settings, loaded or not, and every one with
--                                        no settings that ever loaded
--
--   P.Current()          profile this character uses
--   P.Character()        name of this character's own profile ("First Surname - Realm")
--   P.List()             { name, kind, current, mine, new } each: Global, own, then the rest
--   P.Create(name)       custom copy of the current settings, now in use: ok, why ("empty" | "taken")
--   P.Use(name)          switch to it: true when a reload is needed
--   P.CopyFrom(name)     copy its settings into the current profile: true when a reload is needed
--   P.Delete(name)       true when deleted (never Global or the one in use)
--   P.Free(name)         the trimmed name if it is available, else nil, why ("empty" | "taken")
--   P.Fresh(name, kind)  create or empty a profile on default settings and switch to it: needs a reload
--   P.Wear(name, lay)    switch to it now, with no reload: lay(addon, settings) lays its settings over the live ones
--   P.Held(name)         a copy of what a profile keeps for each loaded addon, by addon name (nil: none kept)
--   P.Label(entry)       display text for a List entry

local GLOBAL, NONE = "Global", ""
local P = { GLOBAL = GLOBAL }
Shy.Profiles = P

local function Store()
	local db = ShyCoreDB
	db.profiles, db.uses, db.live, db.seen = db.profiles or {}, db.uses or {}, db.live or {}, db.seen or {}
	return db
end

-- nil for a deleted profile; Global always exists.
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

-- Kept under this character's name with the realm left off (a session's first moment, before the game said it,
-- with no name of it kept yet): moved under the whole name. Where both are kept, the whole name's stands.
local NAMED = { { "uses" }, { "held" }, { "lineups" }, { "lineupMarks" }, { "voice", "heard" }, { "setup", "chars" } }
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

-- (The /shy window's rail says which profile is in use: told when that changes.)
local function Used(store, name)
	store.uses[P.Character()] = name
	if Shy.HubBriefStale then Shy.HubBriefStale("profiles") end
end

function P.Current()
	local store = Store()
	local name = store.uses[P.Character()]
	return name and store.profiles[name] and name or GLOBAL
end

-- The profile an addon's saved table holds now.
local function Holds(a)
	return Store().live[a.name] or GLOBAL
end

-- Stores a copy of an addon's current settings under a profile.
local function Take(a, name)
	local profile = Profile(name)
	if not profile then return end   -- deleted since
	local copy = {}
	for key, value in pairs(_G[a.savedVariables]) do
		if not (a.keep and a.keep[key]) then copy[key] = type(value) == "table" and Shy.CopyTable(value) or value end
	end
	profile.data[a.name] = copy
end

-- Loads a profile's settings into an addon's saved table. A profile with none for this addon keeps
-- what is there, unless it is `blank` (P.Fresh): then the addon starts from its defaults.
local function Give(a, name)
	local profile, saved = Profile(name), _G[a.savedVariables]
	local settings = profile.data[a.name]
	if settings or profile.blank then
		for key in pairs(saved) do
			if not (a.keep and a.keep[key]) then saved[key] = nil end
		end
		-- (A copy saved before a key was the account's may hold it: the account's stands.)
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

-- A change to saved settings made once per account: on the settings in use and on every profile's copy,
-- so switching profiles doesn't bring the old value back. `flag` is account-wide (named in `keep`), so a
-- reset doesn't run it again and a later change by the player stands.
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

-- A new profile takes over the loaded addons' current settings; the old profile keeps a copy.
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
	-- Custom profiles first, then other characters', each by name.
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

-- Nothing changes before the reload: addons holding this profile are marked NONE so Give resets them
-- as they next load. Loaded addons are not reset here: what they show would not follow until the reload.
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

-- Switched to now, for a caller that can lay settings over the live ones in place (Share.lua). Each loaded addon's
-- settings are kept under the profile it held. Then `lay(addon, settings)` makes its table hold the wanted
-- profile's. One the profile keeps nothing of stays as it is, as at a load.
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

-- What a profile keeps for the addons loaded now, each a copy. The one in use keeps none: its settings are live.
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

-- Applied as the addons next load; until then their tables are marked NONE.
function P.CopyFrom(name)
	local store, current = Store(), P.Current()
	local from = name ~= current and Profile(name)
	if not from then return false end
	local to = Profile(current)
	for addon, settings in pairs(from.data) do
		to.data[addon] = Shy.CopyTable(settings)
		store.live[addon] = NONE
	end
	return true
end

-- Characters that used it go back to Global.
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

-- Work that needs another part of the family (one in this addon's OptionalDeps), done whenever that part comes in:
-- at once when it's here already, else as it loads, at login or when it's turned on later in the session.
--   T:With(name, load, login)
--     load()    once both are here (that part's files have all run and its OnLoad is done)
--     login()   once both are here and both have logged in, right after the later of the two OnLogins
-- Each runs once. Shy.Bring asks for no reload on this addon's account when `name` comes in.
local joining = {}   -- the waits not done yet: each returns true once it's done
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

-- An addon's OnLogin, then the work that waited for it (T:With).
local function LogIn(a)
	SafeCall(a, "OnLogin")
	a.loggedIn = true
	if #joining > 0 then Joined() end
end

-- Addon messages: one shared prefix, routed by suffix
--
-- The game answers every send (Enum.SendAddonMessageResult). It lets a prefix say a few messages at once and about
-- one a second after that, and drops the rest; it sends none while a fight locks addons' messages, and none to
-- someone offline. The prefix is the whole family's, so that allowance is too. Both sends hand the answer back:
--   Shy.CommSaid(result) -> "sent" | "later" (dropped for now: say it again in a moment) | "lost" (it will never go);
--                           with "later", why: "fast" (too many at once: say less) or "locked" (a fight's lockdown)
--   Shy.commDeaf            the game took no prefix of ours (it keeps only so many): no copy is heard this session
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

-- To a Battle.net friend's game account (any realm): heard there as OnBNComm.
function Addon:SendBNComm(msg, gameAccountID)
	return C_BattleNet.SendGameData(gameAccountID, Shy.COMM_PREFIX, self.suffix .. "\t" .. tostring(msg))
end

-- nil when solo and guildless.
function Shy.GroupChannel()
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
	if IsInGuild() then return "GUILD" end
end

-- Names. A character has a first name and a surname. A unit gives the two apart; chat, Who, the friends list and
-- addon messages give them as one string, the realm after a dash where it is not yours. Shown, a name is whole:
-- both parts, joined as the game joins them. Everything of ours that shows a character's name asks here.
--   Shy.Name.Full(first, surname)   the two joined; the first alone where there is no surname. nil with no first
--                                   name, or where the game keeps either secret (Write shows those)
--   Shy.Name.Unit(unit)             a unit's whole name, or nil (no such unit, or its name is kept secret)
--   Shy.Name.Write(text, unit, pattern)   a unit's whole name set on a font string, secret or not. pattern: the
--                                   words round it, one %s where the name goes (the name alone unless told).
--                                   False with no such unit: the font string is left as it is
--   Shy.Name.Said(name)             a name as chat gave it, as it is shown: whole, your own realm left off. A
--                                   secret one comes back as it came, for a setter
--   Shy.Name.Split(name)            a name as chat gave it, apart: first name, surname, realm (nil where it has none)
--   Shy.Name.SEPARATOR              what the game writes between the two
do
	local Name = {}
	Shy.Name = Name
	local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
	Name.SEPARATOR = SEPARATOR
	local ONE = "%s"
	-- A pattern with room for both parts where it had room for one, made once.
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
			-- (Not read: a surname kept secret is written as one that is there.)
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

-- Chat and addon messages give "First Surname" as one string; a unit gives them apart.
-- False for a secret name.
function Shy.IsMe(sender)
	if sender == nil or issecretvalue(sender) then return false end
	local name, surname = UnitNameUnmodified("player")
	if surname and surname ~= "" then
		name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return Ambiguate(sender, "none") == name
end

-- Your role, for what reads differently for a tank or a healer:
--   Shy.Role()              "tank", "healer" or "dps", and where it comes from ("group", "build", "layout"): the
--                           role your group gave you; else the one of the talent build you follow (the one picked
--                           in setup: Protection is a tank's, Holy a healer's); else the one the layout in use was
--                           made for (ShyDock's tank and healer layouts), when your class can play it. nil when
--                           none says
--   Shy.CanFill(class, role) whether a class can play a role (an unlisted class counts as able to do anything)
--   Shy.Classes()           every class the game has, by class ID: { { id, class, name }, ... } (class: "DRUID")
--   Shy.SetLayoutRole(role) ShyDock: the layout in use's role, "tank" or "healer", nil for any other
--   Shy.RoleSays()          how your role is told, in words ("Tank, from your Protection build"), or nil
-- Bus SHY_ROLE when the answer changes by the build or the layout (the group's own change is the game's
-- PLAYER_ROLES_ASSIGNED).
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
	local last               -- the answer the build and the layout gave when last asked

	function Shy.CanFill(class, role)
		local roles = class and CLASS_ROLES[class]
		return not roles or roles[role] or false
	end

	-- Class IDs have gaps (Druid is 11 of 9 classes), so they come from the game's list, not a count.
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

	-- The build you play (Build.lua): its role, and its name.
	local function Built()
		local build = Shy.Build and Shy.Build.Played()
		if build and BUILT[build.role] then return BUILT[build.role], build.name end
	end

	-- What the build, then the layout, say: the role, where from, and the build's name.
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

	-- Said when the build or the layout changes the answer.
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
	Shy:On("SHY_TALENTS", Changed)
	Shy:On("SHY_LOGIN", Changed)
end

-- How threat is read for you: the family's one choice (the threat meter, the nameplates' threat colors, a class's
-- screen light all read it) and its one warning sound.
--   Shy.ThreatRole()           "tank" or "dps": the pick; else by your role (Shy.Role); else a class's hint (a
--                              warrior's Defensive Stance); else anyone else's
--   Shy.ThreatRolePick()       "auto", "tank" or "dps"            Shy.SetThreatRole(pick)   bus SHY_THREAT_ROLE
--   Shy.TankHint(fn)           a class addon: fn() says whether how you stand now is a tank's (asked only with no
--                              role from the group, the build or the layout)
--   Shy.AdoptThreatRole(pick)  an addon's own pick from before there was one: taken once, while the family's is "auto"
--   Shy.ThreatSound()          whether aggro changing hands plays the warning (Shy.Aggro)   Shy.SetThreatSound(on)
--                              bus SHY_THREAT_SOUND (on)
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

-- Your threat on a unit, in a group only. Shy.Threat(unit, mode) returns `margin, fighting, tanking, flip`:
--   mode      "tank", "dps", "auto" (as Shy.ThreatRole reads you) or "off"
--   margin    1 as it should be with room to spare (a tank holds it with a lead no one can pull through;
--             a damage dealer or healer is far from pulling), down through 0.5 (slipping) to 0 (a tank has
--             lost it; it is on you and you are no tank); "theirs" when another tank holds it; nil when
--             there is nothing to say (solo, not fighting you, the mode is off, or the game keeps it secret)
--   fighting  the unit is in combat with you
--   tanking   with no margin, when the game keeps the numbers secret but says whether you are tanking it:
--             a boolean, itself secret, for a boolean-evaluating setter (nil when even that is secret)
--   flip      true when that boolean means trouble (you are no tank): the setter wants the opposite
-- A tank's lead: UnitThreatPercentageOfLead is your threat as a share of the next player's (100 is level).
-- A melee attacker pulls at 110, a ranged one at 130: at 130 and over nothing can take it from you.
-- A damage dealer's share: UnitDetailedThreatSituation's scaled percentage, 100 being the pull.
do
	local LEAD_SAFE, LEAD_LEVEL = 130, 100   -- a tank's lead: held from here; lost at level with the next player
	local PULL_FAR, PULL = 60, 100           -- a damage dealer's share: held up to here; lost at the pull
	local LEAD_STEPS = { [0] = 1, 0.66, 0.33, 0.1 }   -- UnitThreatLeadSituation: none, yellow, orange, red

	local function IsTank(mode)
		if mode == "tank" then return true end
		if mode == "dps" then return false end
		return Shy.ThreatRole() == "tank"
	end

	local function Clamp(x)
		if x < 0 then return 0 elseif x > 1 then return 1 end
		return x
	end

	-- Whether the unit's own target is another player tanking it: a tank by role, or a pet.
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
			-- The state is secret: ask whether you are tanking it, and hand that on.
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
		if status >= 2 then return 0, true end
		if status == 1 then return 0.1, true end
		local _, _, share = UnitDetailedThreatSituation("player", unit)
		if share ~= nil and not issecretvalue(share) then return Clamp((PULL - share) / (PULL - PULL_FAR)), true end
		return 1, true
	end
end

-- Who has the mobs you fight: your target and every nameplate, in a group fight, each read by Shy.Threat as
-- Shy.ThreatRole has you. A mob is told apart by its GUID, or where that is secret (a dungeon) by its nameplate,
-- which stands for one mob while it shows, or as your target while it has none.
--   Shy.Aggro.Want(id, on)   an addon asks for it (the threat meter, a class's light); nothing runs while none does
--   Shy.Aggro.Watched()      whether any addon asks for it now (the aggro sound can only play while one does)
--   Shy.Aggro.Worst()        the worst margin over them now (Shy.Threat's), or nil
--   Shy.Aggro.Loose()        read as a tank: how many of the mobs you are fighting are on someone who is no tank
--                            (another tank's are theirs, not loose); nil when you read as no tank or nothing runs
-- Bus SHY_AGGRO(change) after a look that changed anything. change: "lost" (read as a tank: a mob you held went to
-- someone who is no tank), "pulled" (read as no tank: a mob came onto you), "back" (a lost one taken back), or nil
-- (the margin or the count moved). The family's warning sound plays here, and only here, at "lost" and "pulled",
-- once in a few seconds, while Shy.ThreatSound() says so: two addons warning of the same thing play it once.
do
	local A = { wanted = {} }
	Shy.Aggro = A
	local EVERY = 0.2      -- seconds between looks in a fight
	local GAP = 3          -- seconds at least between two warning sounds
	local worst, loose     -- the last look's answers
	local held = {}        -- mob -> true while it was on you, "lost" once a tank's turned
	local soundAt = 0
	local driver

	local function Readable(v) return not issecretvalue(v) and v ~= nil end

	-- The units to ask, each with what tells its mob apart when the GUID won't. (Filled anew at each look.)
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

	-- Of two changes in one look, the one to tell: a loss first, then a pull, then one taken back.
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
		-- (Solo there is no one to lose a mob to: nothing is read.)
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
		-- A mob no longer seen (gone from the screen, dead) is forgotten.
		for key in pairs(held) do
			if not seen[key] then held[key] = nil end
		end
		-- (The plates named are let go: a nameplate is the game's to give to another mob.)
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
--   Shy.Hold(setting, value)   a game setting (CVar) stays at `value` while the addon that asks is on,
--                              whatever else changes it. Asked at every load, no later than login.
--                              nil lets go now (a setting of the addon's switched off)
--   Shy.Holding()              whether this character has a setting to get back
--   Shy.Unhold()               each goes back now, and nothing is held again this session
--
-- What the character had is kept (ShyCoreDB.held, by character) the first time the setting is changed
-- for a hold, and given back at the first login where nothing holds it any more: the addon was
-- switched off. A setting changed while it is held is put back a frame later, not from inside the
-- game's own telling of the change: the game tells its listeners one after another, and one that came
-- after us would hear the old news last and act on it. The game keeps some settings (the nameplates')
-- from addons in a fight: none is set in one, and each waits for its end.

local holds = {}      -- setting -> the value it is held at, as text
local refused = {}    -- setting -> true: the game would not take it; not tried again before a reload
local loggedIn, putting = false, false

-- CVars come back as text: "0" and "0.000000" are the same value.
local function Same(a, b)
	if a == b then return true end
	local x, y = tonumber(a), tonumber(b)
	return x ~= nil and x == y
end

-- What this character had: setting -> { what it had, what it was held at }. make: for writing.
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
	-- The game keeps some settings from addons without a word, so the value is read back.
	if not Same(C_CVar.GetCVar(setting), value) then
		refused[setting] = true
		return
	end
	-- (What it had is kept once; what it was held at is the last value set.)
	local had = Had(true)
	if had[setting] == nil then had[setting] = { now, value } else had[setting][2] = value end
end

local function PutAll()
	for setting in pairs(holds) do Put(setting) end
end

-- At login, once every addon has asked: the held settings are set, and what nothing holds any more
-- goes back to what the character had, unless it was changed since it was last held.
local function Settle()
	loggedIn = true
	PutAll()
	local had = Had()
	if not had then return end
	for setting, kept in pairs(had) do
		if holds[setting] == nil then
			if Same(C_CVar.GetCVar(setting), kept[2]) then C_CVar.SetCVar(setting, kept[1]) end
			had[setting] = nil
		end
	end
	if next(had) == nil then ShyCoreDB.held[P.Character()] = nil end
end

local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, setting, value)
	if event ~= "CVAR_UPDATE" then
		PutAll()
	elseif holds[setting] ~= nil and not putting and not Same(value, holds[setting]) then
		putting = true
		C_Timer.After(0, function()
			putting = false
			PutAll()
		end)
	end
end)

local released = false   -- Shy.Unhold ran: nothing is held again this session

function Shy.Hold(setting, value)
	if released then return end
	-- (nil: let go now, as a setting switched off says, and what you had back unless you changed it since)
	if value == nil then
		if holds[setting] == nil then return end
		holds[setting] = nil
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

-- Whether this character has a setting to get back.
function Shy.Holding()
	local had = Had()
	return had ~= nil and next(had) ~= nil
end

-- Every held setting goes back to what this character had, and nothing is held again this session (Shy.Leave).
-- One changed since it was held stays as it is.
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
-- A few game settings hold one switch a kind in a single value (who stacks: enemies, friends). Each switch is
-- read and written by the game's own calls, so how the value is packed never matters here. What the game holds
-- afterwards is read back: it keeps some settings from addons without a word.
--
--   Shy.Flag(setting, index)          whether that switch is on (index as C_CVar.GetCVarBitfield takes it);
--                                     nil where the game has no such setting
--   Shy.SetFlags(setting, switches)   switches = { [index] = true or false }: those set, the rest left as they
--                                     are. Nothing is written when the game reads them so already. True when
--                                     each reads back as asked. The game tells of each switch as it changes
--                                     (CVAR_UPDATE), so a listener may see the setting half written. The caller
--                                     keeps out of a fight for a setting the game locks in one (the nameplates').
do
	function Shy.Flag(setting, index)
		if C_CVar.GetCVar(setting) == nil then return nil end
		return C_CVar.GetCVarBitfield(setting, index) == true
	end

	-- Whether the game reads every one of `switches` as asked.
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
--   Shy.PlatesShown()          false once enemies' and friendly players' are both off, as the game's key for
--                              all nameplates leaves them. Plates the family turned on go off with them.
--   SHY_PLATES_SHOWN (shown)   that changed (a frame after the game said so)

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
		-- (The key writes both settings one after the other: told once, when both are in.)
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

-- An addon's files have run: its saved settings are poured into its profile and it is told (OnLoad).
local fresh = {}   -- loaded on demand just now, by name, until taken in
local function Adopt(a)
	fresh[a.name] = nil
	if a.savedVariables then
		a.isNew = _G[a.savedVariables] == nil   -- nothing was ever saved for it on this account
		_G[a.savedVariables] = _G[a.savedVariables] or {}
		if ShyCoreDB then Store().seen[a.name] = true end
		-- (Before any profile is picked: what was kept under a name with no realm is this character's.)
		if a == Shy.core then
			local folded, why = pcall(P.Fold)
			if not folded then geterrorhandler()(why) end
		end
		-- Must run before a.db is set; under pcall so a profile error can't stop the addon loading.
		local ok, err = pcall(Pour, a)
		if not ok then geterrorhandler()(err) end
		a.db = Shy.MergeDefaults(_G[a.savedVariables], a.defaults or {})
	elseif ShyCoreDB then
		Store().seen[a.name] = true   -- (one with no settings has loaded too: a part met, Carried.Met)
	end
	-- (The census, asked for before this reload: on before the core's own OnLoad and every addon after it,
	-- for this session alone.)
	if a == Shy.core and a.db and a.db.census then
		a.db.census = nil
		census.Start()
	end
	SafeCall(a, "OnLoad")
	a.adopted = true
	Shy:Fire("SHY_ADDON_LOADED", a)
end

-- An addon for one class (its TOC's "X-Shy-Class: ROGUE") loads on demand. Yours is loaded here as you log in,
-- before any addon hears of the login; another class's never loads. Nothing reloads and the addon list is left
-- alone. Off for you in that list (a character the game had kept another list for), yours is switched on once;
-- switched off by you after that, it stays off (ShyCoreDB.woken).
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
				-- (The game tells of a load as it happens. Should it not have yet, the addon is taken in here.)
				local a = byName[name]
				if loaded and a and fresh[name] then Adopt(a) end
				fresh[name] = nil
				if not loaded then late[#late + 1] = name end
			end
		end
	end
	if next(woken) then ShyCoreDB.woken[me] = woken end
	-- Refused this session (one the game won't load until the interface does): a reload brings it.
	if #late > 0 then
		Shy.Reload(("%s was off for this character. Reload to turn it on."):format(table.concat(late, ", ")), true)
	end
end

-- The rest of the family loads on demand (its TOC's "X-Shy-Load: setup"), here as you log in, once this
-- character has started setup. Until then only the core runs and the game looks the way it ships: Shy.Bare().
-- Each loads after the addons it works with (its OptionalDeps), as the game would order them.
--   Shy.Bare()    the family is here and wasn't loaded: this character hasn't started setup
--   Shy.Begin()   this character starts setup: the family loads from its next login (a reload) on
--   Shy.Join()    started now, and the family loaded now with no reload (the invitation's "Set it up")
--   Shy.Unbegin() setup closed before it was ever finished: not started any more, so the next login is bare again
--   Shy.OnStarted(fn)   the core's own pieces that change the game's look: at login once started, else as it starts
-- ShyCoreDB.setup.chars[character].started says so. A character set up already (done or settled) counts as started.
local bare = false
function Shy.Bare() return bare end

-- Something of the core's own that changes how the game looks (the head and the column at the top, the countdown):
-- run as you log in once this character has started setup, else as it starts it (Shy.Join). Until then the game
-- looks as it ships. Once: a part loaded or woken later (SHY_JOINED again) makes nothing twice.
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

-- Carried over: a character set up before you picked the family's parts one by one had every part on. It keeps
-- that, once: each part switched on again in the game's list for it, whatever switched one off since, and each
-- addon's `before` (its NewAddon info: settings it had on then that are yours to switch on now) set as you log in.
-- A character not set up yet gets setup, as a new one does. ShyCoreDB.setup.chars[character].carried says it's done.
--   Shy.Carrying()   this login carries the character over
-- (One table: on, this login carries; SetUp(mine), whether a character's record says it was set up; Carry(), as the
-- family loads; Before(), once its login is done.)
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

-- Each addon's `before`, set as the Settings room would (its rows), once its login is done.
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

-- A part new to a character that has started goes the way the character's start would have taken it (Carried.Held).
-- The game switches a newly installed addon on for every character, so one the start leaves out is switched off for
-- this one, once. Each character keeps the parts it has met (ShyCoreDB.setup.chars[character].parts): every part
-- installed as it started setup and at each login. One that has no list yet has met every part that ever loaded on
-- the account (ShyCoreDB.seen). Once met, a part is the player's: it is never switched again. A part with no switch
-- (X-Shy-Always) always stays, and a carrying login keeps every part. Returns the names that stay.
-- QUIET: parts with no settings. The account's list long named only those that saved some, so it can't speak for
-- these: each is one a character set up before has met.
Carried.QUIET = { ShyWay = true }

-- Whether the character's start holds a part: Everything holds every one, Recommended the recommended ones
-- (X-Shy-Default). So does a start from before starts were kept. Choose your own holds none it didn't pick.
function Carried.Held(mine, name)
	if mine.start == "game" then return false end
	return mine.start == "all" or GetMeta(name, "X-Shy-Default") == "1"
end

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
			Carried.Add(mine, name)   -- (on for you as it came: the change card says so, Shy.Added)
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

-- (Every part installed now, met by the character. A list made here needs no mending: Carried.Mend.)
function Carried.Meet(mine)
	if not mine.parts then mine.parts, mine.mended = {}, true end
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and GetMeta(name, "X-Shy-Load") == "setup" then mine.parts[name] = true end
	end
end

-- A part the character hasn't said yes or no to yet, off: new to it and left off by its start. Home marks it and the
-- change card offers it (Features). Turning it on or off anywhere, answering the card, or saving setup is its answer,
-- and it is never asked about again.
--   Shy.IsNew(name)    whether a part waits for an answer on this character
--   Shy.NewParts()     -> { name, ... } those still installed and still off
--   Shy.Unnew(name)    one answered; nil: all of them
-- And one its start switched on (new to it, Carried.Met; or recommended since, Carried.Rounds): told once on
-- the card.
--   Shy.Added()        -> { name, ... } those still installed and on      Shy.Unadd()   told: forgotten
-- A part the player switched off by hand (mine.off): its start never switches it on. Bringing it in forgets that.
--   Shy.Refuse(name)   switched off by hand; nil: a start picked, all forgotten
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
		-- (Gone, or on by some other way: nothing left to ask.)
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

-- Recommended since the character was set up: a part that became recommended (X-Shy-Default) after it. On Recommended
-- (or a start from before starts were kept) it comes on by itself, once, and the card says so (Shy.Added).
-- One switched off by hand (Shy.Refuse) stays off. Everything has it on and Choose your own picks its own. Each
-- character keeps the recommended parts it has had (mine.defaults), so turned off after, it stays off. A character
-- with no list yet has those that were recommended when it was set up. RECOMMENDED: when each part became
-- recommended, for those that did after parts were first counted (as a time()); one not listed always was.
-- (Such a part was once offered on the card, marked "recommended". One never answered comes on too.)
-- NAMED: in the start before its TOC said so. A list without it says nothing: every character has had it.
Carried.RECOMMENDED = { ShyPanel = 1797567906, ShyTip = 1797567906, ShyGear = 1797786000,
	ShyRecap = 1797887400, ShyDots = 1797887400, ShyHots = 1797887400 }
Carried.NAMED = { ShyQuest = true }

-- Choose your own was once saved as Recommended. A record from then says Recommended or nothing, and isn't marked
-- `sure`. With most of the parts recommended when it was set up off, the character picked its own. Looked at once.
-- FEW: with fewer parts than this to go by, the record stands.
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

-- A setup just saved: every part was there to pick, and is answered.
Shy:On("SHY_SETUP_SAVED", function()
	local mine = Mine()
	if mine then mine.new, mine.added, mine.defaults = nil, nil, nil end
end)

-- When parts were first counted, every new one stayed off on a character set up before, whatever its start. A quiet
-- part was taken for new too. TAKEN: the parts that could go that way. A character that lost one has those its start
-- holds (Carried.Held) on again, once (mine.mended). It was set up before COUNTED, or found set up before there was a
-- window. One its start leaves out waits as a new part (Carried.Mark). A list the character has had since
-- (Carried.Meet) means nothing was taken from it.
Carried.COUNTED = 1797297640   -- (when parts were first counted, as a time())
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
				Carried.Mark(mine, name)   -- (Choose your own: offered, as a new part is)
			end
		end
	end
	if back then C_AddOns.SaveAddOns() end
end

-- A part always there (X-Shy-Always) that is off for a character that has started: switched on as it logs in, once,
-- with nothing asked or told. mine.ours keeps the ones seen to. One switched off in the game's addon list after
-- stays off.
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
			-- (Never a question and never news: what the card held of it is let go.)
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
	-- (Set up from here, part by part: there is nothing to carry over. Else the next login would switch every part on.)
	chars[me].carried = true
	-- (What setup offers now is the character's to pick; a part installed after is new to it.)
	Carried.Meet(chars[me])
end

-- (What loaded this session stays loaded until the reload. A character set up before keeps its start.)
function Shy.Unbegin()
	local mine = Records().chars[P.Character()]
	if not mine or Carried.SetUp(mine) then return end
	mine.started = nil
end

-- (login: as you log in, when a part new to the character is switched off; Carried.Met.)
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
		asked[name] = true   -- (addons that work with each other in a ring: each once, in the list's order)
		for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(name) }) do
			if wanted[dep] then Load(dep) end
		end
		fresh[name] = true
		local loaded = C_AddOns.LoadAddOn(name)
		-- (The game tells of a load as it happens. Should it not have yet, the addon is taken in here.)
		local a = byName[name]
		if loaded and a and fresh[name] then Adopt(a) end
		fresh[name] = nil
		if not loaded then late[#late + 1] = name end
	end
	for _, name in ipairs(names) do Load(name) end
	if #late > 0 and Shy.Reload then
		Shy.Reload(("%s didn't load. Reload to try again."):format(table.concat(late, ", ")), true)
	end
	return #late == 0
end

-- What an addon loaded after the game said you logged in never hears: PLAYER_LOGIN, and PLAYER_ENTERING_WORLD until
-- the next loading screen. A frame that waits on either says so after registering (Shy.Entered); it hears them once
-- its addon is in. As you log in the family loads inside the core's PLAYER_LOGIN: a frame then hears it from the
-- core only if the game didn't tell it (a probe registered alongside says whether the game does).
local MISSED = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }
local entering   -- frames told while addons load late, until they're in

function Shy.Entered(frame)
	if entering then entering[#entering + 1] = frame end
end

-- (frames nil: a login run inside another took the list first. It told them.)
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

-- Addons loaded now, after you logged in (load: what loads them), logged in as they would have been: each one's
-- OnLogin, what it asked to hear at login, then what its frames missed.
local function LateIn(load)
	local had = #Shy.order
	-- (One brought in while you log in keeps the login's own lists: they're put back after.)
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

-- Setup started in this session (the invitation's "Set it up"). Nothing of the family comes yet: each part is
-- switched off for this character in the game's addon list, so the game looks as it did. Setup's first page turns
-- on the ones you want (Shy.Bring), live. Your class's addon loads, logged in as it would have been: its OnLogin,
-- then what it asked to hear at login. True when everything wanted loaded; false when the game refused one (a
-- reload brings it).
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
		return { ok and all ~= false }   -- (nil: nothing was wanted)
	end)
	Shy:Fire("SHY_JOINED")
	return type(whole) == "table" and whole[1] == true
end

-- Asleep: a part turned off with no reload. Its code stays loaded but does nothing you can see, and the game's own
-- is back. An addon tells how in its NewAddon info:
--   rest = { [key] = value }   settings (paths in T.db) that leave the game as it ships. Set as the Settings room
--                              would while it sleeps; what they held comes back as it wakes. A function may return it
--   OnSleep(), OnWake()        anything more of its own (T.asleep is set before OnSleep and cleared before OnWake)
-- What the settings held is what gets saved: your other characters on the profile keep the part as it was.
-- While asleep, Shy.addons doesn't name it: the rest of the family goes on as if it weren't here (its comms too).
-- One that tells neither goes at the next reload. Bus: SHY_SLEPT (addon) once it sleeps; SHY_JOINED once it wakes.
local function Restful(a) return a ~= nil and (a.rest ~= nil or a.OnSleep ~= nil) end

local function Rest(a)
	local rest = a.rest
	if type(rest) == "function" then rest = rest() end
	return rest or {}
end

local resting = false   -- (the core is setting a part's rest: not the player turning one back on)

-- (Two saved values alike, tables by what they hold.)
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
	a.asleep = { kept = kept, saved = saved }
	-- (Every saved field going off changed, whatever setting wrote it, kept as it was: going out, those go back.)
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

-- A part turned on whose rest still stands whole: every setting its rest sets is at its rest value (kept so past a
-- reload, or across the reload that woke it, when nothing was left to give back). Each goes back to its default, so
-- the part on shows what it is for (ShyFrames: your frames, not the game's). One the player set by hand keeps it.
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

-- A setting of its rest turned on by hand (the Settings room, a command): the part is on again. That setting
-- keeps what was picked; the rest come back as they were.
-- (By hand only: what setup, a theme or another part changes never turns a part you switched off back on.)
Shy:On("SHY_SETTING", function(a, key, value)
	if resting or not (a and a.asleep) or value == nil then return end
	if Shy.Settings.ByCode and Shy.Settings.ByCode() then return end
	local rest = Rest(a)
	if rest[key] == nil or rest[key] == value then return end
	a.asleep.kept[key] = nil
	Shy.Bring(a.name)
end)

-- Going out (a reload too): a sleeping part's settings are saved as they were before it slept, each field going off
-- changed put back whole.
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

-- Every part of the family setup can turn on, in the game's list's order:
--   name, title    its folder; what it is in a word or two (its TOC's X-Shy-Feature)
--   words, group   what it does (its notes); where it stands in a list (X-Shy-Group, one of Shy.CATEGORIES)
--   on             switched on for this character, and not asleep
--   loaded         its code is here (asleep or not)
--   asleep         loaded, but turned off with no reload
--   live           turns off with no reload (not loaded, or it can sleep). False: off at the next reload
--   with           the parts it comes with (X-Shy-With), turned on beside it
--   default        on in setup's recommended start (X-Shy-Default: 1)
--   always         ours: there whatever is picked, never a choice and never told of (X-Shy-Always: 1). Switched on
--                  once for a character that has started (Carried.Ours): the console, our action bars
--   addon          its addon, while loaded
-- A pick for a part that isn't in yet (a start on the first page, a part switched on that loads at the next reload):
-- kept, and handed to it as it logs in. Shy.Pend(name, value) keeps it (nil lets it go); Shy.Pended(name) hands it
-- over once and forgets it.
-- (The account's, by character: a setup that ends on another profile still hands its picks over after the reload,
-- and no other character takes them. ShyCoreDB.pendingBy[character][name]; the profile's own pending, as it was kept
-- before, is still read once.)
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

-- One part switched off for this character. One that can sleep does so now. True while one is still here: the next
-- reload takes it away.
function Shy.Drop(name)
	Shy.Unnew(name)
	if Shy.Unreload then Shy.Unreload("part:" .. name) end   -- (one asked for as it came: it's gone again)
	C_AddOns.DisableAddOn(name, UnitGUID("player"))
	C_AddOns.SaveAddOns()
	if not C_AddOns.IsAddOnLoaded(name) then return false end
	local a = byName[name]
	if not Restful(a) then return true end
	Sleep(a)
	return false
end

-- Every part loaded put to sleep, as turning it off in setup does: the game's own chat, frames and windows back now,
-- before a reload leaves the game with whatever a part changed in it. Each keeps its settings (saved going out).
function Shy.RestAll()
	for _, a in ipairs(Shy.order) do
		if a ~= Shy.core and Restful(a) and not a.asleep then
			local done, why = pcall(Sleep, a)
			if not done then geterrorhandler()(why) end
		end
	end
end

-- One part brought online now: switched on for this character in the game's list and loaded, logged in as it would
-- have been as you logged in (its OnLogin, then what it asked to hear at login), and SHY_JOINED told. One asleep
-- wakes. True when it's on; false when it waits for a reload (on in the list, it loads then): a character not set
-- up yet loads the family with setup, and the game may refuse one this session.
-- An addon in already that looks for `name` as it loads (its TOC's OptionalDeps): it took up nothing of it then, and
-- does only after a reload. One that takes it up whenever it comes (T:With) waits for none. Its name, or nil for none.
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

function Shy.Bring(name)
	Shy.Unnew(name)
	local mine = Mine()
	if mine and mine.off then mine.off[name] = nil end
	if Shy.Unreload then Shy.Unreload("part:" .. name) end   -- (one asked for as it went: it's back)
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
		if done and a and not a.asleep then Unrest(a) end   -- (turned on: its rest, if it still stands, let go)
		return done
	end)
	if loaded then
		Shy:Fire("SHY_JOINED")
		-- (Another part took up nothing of it as it loaded: the reload that lets it, asked for. Setup's own is that one.)
		if WaitingFor(name) and Shy.Reload then
			local title = C_AddOns.GetAddOnMetadata(name, "X-Shy-Feature") or name
			Shy.Reload(title .. " is ready after a quick reload.", true, "part:" .. name)
		end
	end
	return loaded and true or false
end

local unrested   -- (the family's rests looked at once this session: PLAYER_ENTERING_WORLD)
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- (by now the game has said the realm's name: P.Fold)
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("BN_CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local a = byName[...]
		if a then Adopt(a) end
	elseif event == "PLAYER_LOGIN" then
		-- (The family first, then your class's addon: they log in with the core.)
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
		-- (Next frame the game has told whoever it tells; one it didn't hears it from the core.)
		C_Timer.After(0, function()
			probe:UnregisterAllEvents()
			if not probe.heard then Tell(frames, { "PLAYER_LOGIN" }) end
		end)
		Shy:Fire("SHY_LOGIN")
		ok, err = pcall(Settle)
		if not ok then geterrorhandler()(err) end
	elseif event == "PLAYER_ENTERING_WORLD" then
		local ok, err = pcall(P.Fold)
		if not ok then geterrorhandler()(err) end
		-- (Once, the family in: a part on whose rest was kept whole (turned off, and on again across a reload that left
		-- nothing to give back) shows what it is for again.)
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

-- `internal` keeps the core out of the hub list and menus.
Shy.core = Shy:NewAddon(CORE, {
	suffix = "Core",
	icon = Shy.ICON,
	smallIcon = Shy.SMALL_ICON,
	internal = true,
	savedVariables = "ShyCoreDB",
	-- strength: the Background, how solid the ground behind words is, in percent (Theme.lua). immersion:
	-- Immersion.lua.
	defaults = { splash = true, minimap = true, minimapAngle = 200, hud = {}, theme = { mode = "class", hue = 212 },
		strength = 55, immersion = { immersive = false, fade = false },
		-- edgeArt: a look's art on corners and sides on the screen's edge (Meet.lua). Off: none hangs past it.
		edgeArt = false,
		-- groupStyle: docked groups' backgrounds, "preset" (the look's), "joined" or "separate" (Housings.lua).
		groupStyle = "preset",
		-- threat: how it is read for you and whether aggro changing hands sounds (Shy.ThreatRole, Shy.ThreatSound).
		threat = { role = "auto", sound = true },
		-- grid: the grid under what you move or size (Grid.lua). Off until you ask for it.
		grid = { shown = false, step = 32, snap = true, see = true },
		-- alerts: your spell alerts' switches (AlertRules.lua). cost: the mark on your power bar (Cost.lua).
		alerts = { on = false, fight = true, early = 3 }, cost = { on = true, pick = {} },
		-- regen: the five-second spark on your mana bar (Regen.lua).
		regen = true,
		-- editMode: whose Edit Mode opens, "ours" or "game" (HUD.Ours).
		editMode = "ours",
		-- moments: the layout that comes up by itself in a raid, a party and so on, by moment (Moments.lua).
		moments = {} },
	keep = { profiles = true, uses = true, live = true, seen = true, held = true, pendingBy = true, lookTerminal = true, slotSquare = true,
		oneBackground = true, npcTopLeftSync = true, galleryFolds = true, galleryOpened = true },
	-- (The look, the places and when things show go their own way into a code: Share.lua. How you are read in a
	-- fight is yours, and so is what you placed for one of the game's layouts.)
	share = { look = "theme strength bar slotStyle slotGround wellArt health healthHSL", places = "hud minimapAngle",
		settings = "splash minimap gather rest immersion threat grid shows alerts cost regen editMode edgeArt groupStyle",
		mine = "threat.role layouts layoutKey layoutBar cost.pick moments",
		range = { minimapAngle = { 0, 360 }, ["alerts.early"] = { 1, 5 } } },
})
