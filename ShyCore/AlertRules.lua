-- Shy.Alerts' rules: which of your spells tell you something, when, and how. A rule goes by the spell's name,
-- so it follows every rank. It tells with a light on the spell's own icon, a sound, the screen's edge, or any of
-- them (Alerts.lua makes all three).
--
-- Only what the game answers in a fight is asked:
--   ready    the cooldown is over. Three ways, the first to say so wins: a cooldown clock of our own fed the
--            game's own duration (it ends when the cooldown does, whatever the game keeps secret), a timer
--            where the times can be read, and the spell no longer cooling at the next cooldown event (whether a
--            spell is cooling is never secret)
--   early    a few seconds before: only where the times can be read. Where they can't, it comes when ready
--   usable   while the spell can be pressed: usable, off cooldown, and you're in a fight or have an enemy targeted
--   proc     while the game lights the spell up (its proc events). A spell seen lit once is listed as a proc
-- A buff of yours dropping isn't here: nothing about an aura can be read in a fight.
--
-- Without a pick of yours, the first few spells of your build's cooldown rows that are worth a light get one
-- when ready (Defaults): nothing is written, so they follow your level and your build.
--
--   Alerts.Rule(name) -> rule, own      { when, light, sound, edge }; own: you set it
--   Alerts.Set(name, rule)              false: none, even where one would come by itself. nil: as it comes
--   Alerts.List() -> { { name, id, icon, group, rule, own, seconds } }, in the order shown (Alerts.GROUPS)
--   Alerts.Says(rule)                   a rule in a few words
--   Alerts.Try(name)                    it tells now, as it would
--   Alerts.Show(name, on)               its icon lit while you look at it in a list
--   Alerts.On()                         whether alerts tell at all
--   Alerts.Lights(item)                 whether one lights this cooldown icon as it comes ready (a piece with a
--                                       ready light of its own stands down for it)
--   bus SHY_ALERTS                      the rules or your spells changed
-- The switches are the core's (db.alerts: on, fight, early; off as it ships, on with your first pick in the list); your
-- picks are the character's (ShyCoreCharDB.alerts).

local Shy = Shy
local A = Shy.Alerts
local max = math.max

A.WHEN = {
	{ key = "ready", text = "When it's ready", says = "when ready" },
	{ key = "early", text = "A little before", says = "a little early" },
	{ key = "usable", text = "While you can use it", says = "while you can use it" },
	{ key = "proc", text = "While it procs", says = "while it procs" },
}
A.GROUPS = {
	{ key = "procs", title = "Procs" },
	{ key = "rotation", title = "Your rotation" },
	{ key = "defensive", title = "Defensives" },
	{ key = "cooldowns", title = "Cooldowns" },
	{ key = "rest", title = "The rest of your book" },
}

local HOLD = 1.6             -- seconds an icon stays lit for something that is over at once (ready)
local DEFAULTS = 3           -- how many spells get a light without being asked
local QUICK, SLOW = 8, 180   -- seconds: a cooldown shorter is the rotation's own beat, a longer one you plan for
local LONG = 30              -- seconds: from here a spell off the rows is a cooldown, not just a button
local GCD = 1.5              -- seconds: the longest the global cooldown can stand in for a cooldown's end
local NAMES = 512            -- spell names kept
local ORDER, SHOWN = 30, 5   -- lamps: an alert's light after a class's own; one you're looking at before all
local OPEN = { look = "open" }
local DEFAULT = { when = "ready", light = true }
local KINDS = { "essential", "utility" }

local book = {}              -- name -> { id, icon } for every spell you can cast
local rows = { essential = {}, utility = {}, at = {}, place = {} }   -- your build's cooldown rows, by name
local defaults = {}          -- name -> DEFAULT
local watch = {}             -- spell ID -> its state
local byName = {}            -- name -> state
local lamp, shown, events, holder
local spare = {}             -- cooldown clocks to use again
local fighting, started, dirty = false, false, false
local names, named = {}, 0

local function Opt()
	local db = Shy.core.db
	local o = db.alerts
	if not o then
		o = {}
		db.alerts = o
	end
	if o.on == nil then o.on = false end
	if o.fight == nil then o.fight = true end
	o.early = o.early or 3
	return o
end

local function Own()
	ShyCoreCharDB = ShyCoreCharDB or {}
	local own = ShyCoreCharDB.alerts
	if not own then
		own = { rules = {}, procs = {} }
		ShyCoreCharDB.alerts = own
	end
	return own
end

local function Cool(id)
	local data = Shy.AlertData
	return data and data.cooldown[id] or nil
end

-- A spell's name, kept: the lamp asks for every icon at every paint.
local function Name(id)
	local name = names[id]
	if name == nil then
		name = C_Spell.GetSpellName(id)
		if issecretvalue(name) then return nil end
		if named >= NAMES then
			wipe(names)
			named = 0
		end
		names[id] = name or false
		named = named + 1
	end
	return name or nil
end
if Shy.Memory then
	Shy.Memory.Cache("alert spell names", function()
		wipe(names)
		named = 0
	end, function() return named end)
end

local function Flush()
	if not dirty then return end
	dirty = false
	A.Paint()
end

---------------------------------------------------------------------------
-- Telling
---------------------------------------------------------------------------

local function Dark(st)
	if not st.lit then return end
	st.lit = false
	lamp.lit[st.name] = nil
	dirty = true
end

local function Lit(st, held)
	lamp = lamp or A.Lamp({ order = ORDER, key = Name })
	-- (One held up stays held: a look at it by hand doesn't put it on the clock.)
	if st.lit and st.held and not held then return end
	st.lit, st.held = true, held
	lamp.lit[st.name] = OPEN
	dirty = true
	st.shine = (st.shine or 0) + 1
	if held then return end
	local shine = st.shine
	C_Timer.After(HOLD, function()
		if st.shine ~= shine or not st.lit then return end
		Dark(st)
		Flush()
	end)
end

-- always: asked for by hand (Try), so it tells whatever the switches say.
local function Tell(st, held, always)
	if not always then
		local o = Opt()
		if not o.on or (o.fight and not fighting) then return end
	end
	local rule = st.rule
	if rule.light then Lit(st, held) end
	if rule.sound then A.Play(rule.sound, not always) end
	if rule.edge then A.Pulse() end
end

---------------------------------------------------------------------------
-- Ready, and a little before
---------------------------------------------------------------------------

local function Ready(st)
	st.told = true
	Tell(st, false)
end

local function Done(self)
	local st = self.st
	if st and st.cooling and not st.told then
		Ready(st)
		Flush()
	end
end

-- A cooldown frame nobody sees: the game runs it and says when it is over.
local function Clock(st)
	local clock = st.clock
	if clock then return clock end
	if not holder then
		holder = CreateFrame("Frame", nil, UIParent)
		holder:SetSize(1, 1)
		holder:SetPoint("BOTTOMLEFT")
		holder:SetAlpha(0)
		holder:EnableMouse(false)
	end
	clock = table.remove(spare)
	if not clock then
		clock = CreateFrame("Cooldown", nil, holder)
		clock:SetAllPoints()
		clock:SetDrawSwipe(false)
		clock:SetDrawEdge(false)
		clock:SetDrawBling(false)
		clock:SetHideCountdownNumbers(true)
		clock:SetScript("OnCooldownDone", Done)
	end
	clock.st, st.clock = st, clock
	return clock
end

local function Unclock(st)
	local clock = st.clock
	if not clock then return end
	clock.st, st.clock = nil, nil
	clock:Clear()
	spare[#spare + 1] = clock
end

-- The game's own clock, where it takes one: refused once, the cooldown event alone tells from then on.
local clocks = true
local function Arm(st, info)
	local start, length = info.startTime, info.duration
	local plain = start ~= nil and length ~= nil and not issecretvalue(start) and not issecretvalue(length)
	local ends = plain and start + length or nil
	if ends and st.ends == ends then return end
	local duration = clocks and C_Spell.GetSpellCooldownDuration(st.id, true)
	if duration then
		local clock = Clock(st)
		local ok, err = pcall(clock.SetCooldownFromDurationObject, clock, duration)
		if not ok then
			clocks = false
			geterrorhandler()(err)
		end
	end
	if not ends then return end
	st.ends = ends
	local early = st.rule.when == "early" and Opt().early or 0
	C_Timer.After(max(0, ends - early - GetTime()), function()
		if st.ends ~= ends or not st.cooling or st.told then return end
		Ready(st)
		Flush()
	end)
end

-- Whether a spell is cooling, as the game says at a cooldown event. tells: its end is an alert.
local function Cooled(st, tells)
	local info = C_Spell.GetSpellCooldown(st.id)
	if not info then return false end
	local active, gcd = info.isActive, info.isOnGCD
	if issecretvalue(active) or issecretvalue(gcd) then return st.cooling == true end
	local cooling = active == true and gcd ~= true
	-- (The global cooldown showing in a cooldown's place, well before its end: still cooling.)
	if not cooling and gcd == true and st.cooling and st.ends and GetTime() < st.ends - GCD then cooling = true end
	if cooling then
		if not st.cooling then st.cooling, st.told, st.ends = true, not tells, nil end
		if not st.told then Arm(st, info) end
	elseif st.cooling then
		st.cooling = false
		if not st.told then Ready(st) end
	end
	return cooling
end

---------------------------------------------------------------------------
-- While it can be used, while it procs
---------------------------------------------------------------------------

local function Enemy()
	return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
end

local function Held(st, up)
	if up == st.up then return end
	st.up = up
	if up then
		Tell(st, true)
	else
		Dark(st)
	end
end

local function Usable(st)
	local can = C_Spell.IsSpellUsable(st.id)
	local cooling = Cooled(st, false)
	Held(st, not issecretvalue(can) and can == true and not cooling and (fighting or Enemy()))
end

local function Proc(st)
	Held(st, st.over == true)
end

local function Look()
	for _, st in pairs(watch) do
		local when = st.rule.when
		if when == "usable" then
			Usable(st)
		elseif when == "proc" then
			Proc(st)
		else
			Cooled(st, true)
		end
	end
	Flush()
end

---------------------------------------------------------------------------
-- Your spells, your build's rows, and what alerts by itself
---------------------------------------------------------------------------

local function ReadBook()
	for _, have in pairs(book) do have.id = nil end
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and not info.isGuild and not info.offSpecID then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				if item and not issecretvalue(item.name) and not issecretvalue(item.spellID)
					and item.itemType == Enum.SpellBookItemType.Spell and item.spellID and not item.isPassive then
					local have = book[item.name]
					if not have then
						have = {}
						book[item.name] = have
					end
					have.id, have.icon = item.spellID, item.iconID
				end
			end
		end
	end
	for name, have in pairs(book) do
		if not have.id then book[name] = nil end
	end
end

local function Rows()
	wipe(rows.essential)
	wipe(rows.utility)
	wipe(rows.at)
	wipe(rows.place)
	local class = UnitClassBase("player")
	local all = Shy.CooldownLineups and class and Shy.CooldownLineups[class]
	local build = Shy.Build and Shy.Build.Played()
	local lineup = all and build and all[build.id]
	if not lineup then return end
	local place = 0
	for _, kind in ipairs(KINDS) do
		for _, cooldown in ipairs(lineup[kind] or {}) do
			local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldown)
			local spell = info and info.spellID
			local name = spell and not issecretvalue(spell) and Name(spell)
			if name and not rows.at[name] then
				place = place + 1
				rows.at[name], rows.place[name] = kind, place
				table.insert(rows[kind], name)
			end
		end
	end
end

local function Defaults()
	wipe(defaults)
	local n = 0
	for _, kind in ipairs(KINDS) do
		for _, name in ipairs(rows[kind]) do
			local have = book[name]
			local seconds = have and Cool(have.id)
			if seconds and seconds >= QUICK and seconds <= SLOW then
				defaults[name] = DEFAULT
				n = n + 1
				if n == DEFAULTS then return end
			end
		end
	end
end

function A.Rule(name)
	local own = Own().rules[name]
	if own == false then return nil, true end
	if own then return own, true end
	return defaults[name], false
end

local EVENTS = {
	always = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
		"SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" },
	any = { "SPELL_UPDATE_COOLDOWN" },
	usable = { "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED" },
}

local function Listen(on, any, usable)
	for _, event in ipairs(EVENTS.always) do
		if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
	end
	for _, event in ipairs(EVENTS.any) do
		if on and any then events:RegisterEvent(event) else events:UnregisterEvent(event) end
	end
	for _, event in ipairs(EVENTS.usable) do
		if on and usable then events:RegisterEvent(event) else events:UnregisterEvent(event) end
	end
end

local function Drop(st)
	Dark(st)
	Unclock(st)
end

local function Rebuild()
	if not started then return end
	ReadBook()
	Rows()
	Defaults()
	local on = Opt().on
	-- (Switched on in a fight: the fight's start wasn't heard.)
	fighting = InCombatLockdown() and true or false
	local keep, any, usable = {}, false, false
	wipe(byName)
	if on then
		for name, have in pairs(book) do
			local rule = A.Rule(name)
			if rule then
				local st = watch[have.id]
				if not st or st.name ~= name then st = { id = have.id, name = name } end
				-- (What it waits for may have changed: it is asked again.)
				if st.rule ~= rule then st.up, st.ends = nil, nil end
				st.rule = rule
				keep[have.id], byName[name] = st, st
				any = true
				usable = usable or rule.when == "usable"
			end
		end
	end
	for id, st in pairs(watch) do
		if keep[id] ~= st then Drop(st) end
	end
	watch = keep
	Listen(on, any, usable)
	Look()
	Shy:Fire("SHY_ALERTS")
end
A.Rebuild = Rebuild

function A.Set(name, rule)
	if rule and not (rule.light or rule.sound or rule.edge) then rule = false end
	if rule then
		rule = { when = rule.when or "ready", light = rule.light and true or nil, sound = rule.sound or nil,
			edge = rule.edge and true or nil }
	end
	Own().rules[name] = rule
	Rebuild()
	if Shy.Settings then Shy.Settings.Refresh() end
end

---------------------------------------------------------------------------
-- For a list
---------------------------------------------------------------------------

local SAYS = {}
for _, when in ipairs(A.WHEN) do SAYS[when.key] = when.says end

function A.Says(rule)
	if not rule then return "Off" end
	local tells = {}
	if rule.light then tells[#tells + 1] = "light" end
	for _, sound in ipairs(A.SOUNDS) do
		if sound.key == rule.sound then tells[#tells + 1] = sound.text:lower() end
	end
	if rule.edge then tells[#tells + 1] = "screen edge" end
	local when = rule.when == "early" and (Opt().early .. " sec early") or SAYS[rule.when] or SAYS.ready
	return (table.concat(tells, " + "):gsub("^%l", string.upper)) .. ", " .. when
end

local GROUP = {}
for index, group in ipairs(A.GROUPS) do GROUP[group.key] = index end

function A.List()
	local out = {}
	local procs = Own().procs
	local defensive = Shy.AlertData and Shy.AlertData.defensive or {}
	for name, have in pairs(book) do
		local rule, own = A.Rule(name)
		local seconds = Cool(have.id)
		local at = rows.at[name]
		local group
		if procs[name] then
			group = "procs"
		elseif at == "essential" then
			group = "rotation"
		elseif defensive[have.id] then
			group = "defensive"
		elseif at == "utility" or (seconds and seconds >= LONG) then
			group = "cooldowns"
		elseif seconds or rule or own then
			group = "rest"
		end
		if group then
			out[#out + 1] = { name = name, id = have.id, icon = have.icon, group = group, rule = rule, own = own,
				seconds = seconds, place = rows.place[name] }
		end
	end
	table.sort(out, function(a, b)
		if a.group ~= b.group then return GROUP[a.group] < GROUP[b.group] end
		if a.place ~= b.place then return (a.place or math.huge) < (b.place or math.huge) end
		return a.name < b.name
	end)
	return out
end

function A.Try(name)
	local have = book[name]
	local rule = have and A.Rule(name)
	if not rule then return false end
	local st = byName[name] or { id = have.id, name = name, rule = rule }
	Tell(st, false, true)
	Flush()
	return true
end

function A.Show(name, on)
	shown = shown or A.Lamp({ order = SHOWN, key = Name })
	wipe(shown.lit)
	if on then shown.lit[name] = OPEN end
	A.Paint()
end

-- Whether alerts tell at all now: started, and switched on.
function A.On() return started and Opt().on == true end

-- Whether an alert of yours lights this cooldown icon as its spell comes ready, here and now.
function A.Lights(item)
	local o = Opt()
	if not started or not o.on or (o.fight and not fighting) then return false end
	local ok, id = pcall(item.GetSpellID, item)
	if not ok or issecretvalue(id) then id = nil end
	local st = id and watch[id]
	if not st and item.GetBaseSpellID then
		local base = item:GetBaseSpellID()
		if base ~= nil and not issecretvalue(base) then st = watch[base] end
	end
	local rule = st and st.rule
	return rule ~= nil and rule.light == true and (rule.when == "ready" or rule.when == "early")
end

-- What is watched now, for the tests: spell ID -> its state.
function A.Watched() return watch end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function OnEvent(_, event, spell)
	if event == "PLAYER_REGEN_DISABLED" then
		fighting = true
		-- What is already up is told as the fight starts.
		for _, st in pairs(watch) do st.up = nil end
	elseif event == "PLAYER_REGEN_ENABLED" then
		fighting = false
		if Opt().fight then
			for _, st in pairs(watch) do
				Dark(st)
				st.up = nil
			end
		end
	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		if spell == nil or issecretvalue(spell) then return end
		local name = Name(spell)
		if not name or not book[name] then return end
		local up = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
		local procs = Own().procs
		if up and not procs[name] then
			procs[name] = true
			Shy:Fire("SHY_ALERTS")
		end
		local st = byName[name]
		if not st then return end
		st.over = up
	end
	Look()
end

local function Start()
	if started then return end
	started = true
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", Shy.Clocked("alerts: what the game says", OnEvent))
	Shy:On("SHY_SPELLS", Rebuild)
	Shy:On("SHY_BUILD", Rebuild)
	Rebuild()
end
Shy.OnStarted(Start)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

do
	local function None() end
	local function On() return Opt().on end
	Shy.core:Settings({
		{ section = "Tell me when" },
		{ id = "alerts", label = "Spell alerts", default = false, words = "cooldown ready proc glow sound ping light",
			get = On,
			set = function(v)
				Opt().on = v and true or false
				Rebuild()
			end,
			apply = None, desc = "Spells you pick light up, ping or light your screen's edge when they're ready." },
		{ id = "alertsFight", label = "Only in a fight", default = true, sub = true, enabled = On, words = "combat quiet",
			get = function() return Opt().fight end,
			set = function(v)
				Opt().fight = v and true or false
				Rebuild()
			end,
			apply = None, desc = "Your alerts stay quiet until a fight starts." },
		{ id = "alertsEarly", label = "Early by", min = 1, max = 5, step = 1, default = 3, sub = true, enabled = On,
			words = "before seconds",
			format = function(v) return v .. " sec" end,
			get = function() return Opt().early end,
			set = function(v)
				Opt().early = v
				for _, st in pairs(watch) do st.ends = nil end
				Rebuild()
			end,
			apply = None, desc = "How long before a spell is ready its early alert comes." },
	})
	Shy.Settings.Door("play", "Your alerts", "Pick which spells tell you, when and how.",
		"spell alerts cooldown ready proc sound light edge", "Alerts")
end
