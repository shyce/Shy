-- Decides which hits on nameplates are yours, for the choice "Only yours".
-- UNIT_COMBAT has no source, and the combat log is closed to addons. What addons do get is COMBAT_LOG_MESSAGE, one event
-- for each line of the combat log filter you picked. Its text is protected, but its time and color are readable.
-- The default filter, "My actions", sends a line for each damage and heal you deal, and none for a miss.
--
-- How the client orders the events of one frame (all have the same GetTime):
--   a tick or a heal       its UNIT_COMBAT, then its line right after it
--   a direct spell         its line, then its UNIT_COMBAT right after it. The hit can also come up to LOG.flight later
--   a wand or a shot       its line, then its UNIT_COMBAT up to LOG.shot later
--   a melee swing          PLAYER_SWING, then its line. The UNIT_COMBAT comes 0.1 to 1.5 seconds later
--   a killing blow         as above. The nameplate is usually removed 0.2 to 0.5 seconds after the mob's death, so a
--                          swing's hit can come after that. It's then reported for softinteract, softenemy or target
-- So hits are kept to the end of their frame (Settle) and paired there by their place in this order. A hit without a
-- line waits LOG.wait for a late one, and is then dropped as someone else's.
--
-- While no line can be used, a hit is judged when it's reported, by what you did just before (see "The guess").

local ADDON, ns = ...
local T, Where = ns.T, ns.Where
local Secret = issecretvalue

local W = {}
ns.Whose = W

local PHYSICAL = Enum.Damageclass.MaskPhysical
local RANGED = Enum.PlayerSwingType.Ranged

local LOG = {
	near = 0.02,     -- how far a color may be off, since it arrives in 8 bits
	flight = 0.2,    -- seconds from a spell's line to its hit
	shot = 0.35,     -- the same for a wand or a shot
	wait = 0.15,     -- how long a hit waits for its line
	aim = 4,         -- how long after a shot or a cast its hit can still come, on a unit that isn't your target anymore
	proc = 0.15,     -- a line without a hit this soon after a swing is an extra attack, whose hit comes late like a swing's
	resist = 0.1,    -- a spell that a mob dodged or parried is reported this soon after the cast
	doubts = 4,      -- the log isn't trusted after this many hits that follow your casts, if no line came for `quiet` seconds
	quiet = 10,
}
-- Seconds from PLAYER_SWING to its hit. Before `from`, a hit is rarely the swing's (see Early).
local SWING = { from = 0.25, till = 1.5, keep = 12, least = 4, near = 0.03, share = 0.7 }
-- What a spell of yours that didn't hit is reported as.
local MISSED = { MISS = true, RESIST = true, IMMUNE = true, REFLECT = true, EVADE = true, ABSORB = true, DODGE = true, PARRY = true,
	BLOCK = true, DEFLECT = true }
-- Of those, what only a spell can be. A spell with a flight time is resisted as it lands.
local SPELLS = { RESIST = true, IMMUNE = true, REFLECT = true }
-- The classes whose damage spells are never physical. They use wands, which aren't either. The other ranged weapons always are.
local CASTERS = { MAGE = true, PRIEST = true, WARLOCK = true }

local on = false           -- only your hits are wanted
local draw                 -- draw(spot, what, how, amount, school, at, sure, kills), set by Feed.lua. sure: a line of yours was
                           -- paired with it, so it isn't a guess. kills: it's your killing blow
local changed              -- called when W.Pets may have changed
local aimed, aimedAt       -- the nameplate life you last swung at, and when. Kept in every mode (W.Struck)
local shotAt = -math.huge   -- your last shot whose line hasn't come
local castAt = -math.huge  -- your last cast that hasn't been paired with a hit
local swungAt = -math.huge
local lineAt = -math.huge    -- your last line
local killAt, killed = -math.huge, nil   -- your last killing blow's line, and your target then
local mendedAt             -- the frame in which one of your heals landed
local aims = {}            -- nameplate life -> when you last fired a shot or finished a cast at it
local castOn               -- the nameplate life of your target when the current cast started

local function Physical(what, school)
	return what == "WOUND" and not (school == nil or Secret(school)) and school == PHYSICAL
end

local function IsCaster() return CASTERS[UnitClassBase("player")] == true end

---------------------------------------------------------------------------
-- The combat log filter
---------------------------------------------------------------------------

-- The filter's events that can be a hit, and what each is.
local KINDS = {
	SWING_DAMAGE = "swing", RANGE_DAMAGE = "shot", SPELL_DAMAGE = "direct", SPELL_PERIODIC_DAMAGE = "tick",
	SPELL_HEAL = "heal", SPELL_PERIODIC_HEAL = "heal", DAMAGE_SHIELD = "direct", DAMAGE_SPLIT = "direct",
	SWING_MISSED = "swingmiss", RANGE_MISSED = "miss", SPELL_MISSED = "miss", SPELL_PERIODIC_MISSED = "miss", DAMAGE_SHIELD_MISSED = "miss",
}
local NEEDED = { "SWING_DAMAGE", "RANGE_DAMAGE", "SPELL_DAMAGE", "SPELL_PERIODIC_DAMAGE" }
-- Events of the default filter that aren't hits. They are rare, and the first is highlighted.
local RARE = { PARTY_KILL = true, UNIT_DESTROYED = true, UNIT_DISSIPATES = true }
local NO_COLOR = { r = 0.5, g = 0.5, b = 0.5 }     -- an event the filter has no color for (CombatLogUtil.lua)
local WHITE = { r = 1, g = 1, b = 1 }              -- a line that isn't colored as a whole

-- What the active filter tells about a line. usable: its lines can be told from other players'. sure: it sends every kind of
-- damage you deal. heals: it sends your heals. noisy: it also sends lines that aren't hits, in the same color. pets: it sends your pet's too.
-- own: the color of your lines. palette: { r, g, b, kind }, if the color tells the kind of event instead.
-- bright: your lines can also have the highlighted color. kill: the color of a killing blow, if it's a different one.
local filter = { usable = false }

local function Near(a, r, g, b)
	return math.abs(a.r - r) <= LOG.near and math.abs(a.g - g) <= LOG.near and math.abs(a.b - b) <= LOG.near
end

-- The color of a highlighted line (CombatLogUtil.HighlightColor).
local function Bright(color)
	return { r = math.min(1, color.r * 1.5), g = math.min(1, color.g * 1.5), b = math.min(1, color.b * 1.5) }
end

-- Which units one side of a filter part asks for: you, your pet, anyone else. A part without flags asks for everyone, and
-- one with no flag set for nobody (CombatLogProcessor:ApplyFilterSettings).
local function Asks(flags)
	if type(flags) ~= "table" then return true, true, true end
	local you, pet, others = false, false, false
	for flag, set in pairs(flags) do
		if set then
			if flag == COMBATLOG_FILTER_MINE or flag == COMBATLOG_FILTER_ME then
				you = true
			elseif flag == COMBATLOG_FILTER_MY_PET then
				pet = true
			elseif flag == COMBATLOG_FILTER_EVERYTHING then
				you, pet, others = true, true, true
			else
				others = true
			end
		end
	end
	return you, pet, others
end

-- Reads the filter you picked above the Combat Log tab. Nothing of it is ever changed here.
local function ReadFilter()
	local all = Blizzard_CombatLog_Filters
	local picked = type(all) == "table" and type(all.filters) == "table" and all.filters[all.currentFilter]
	filter = { usable = false, id = type(all) == "table" and all.currentFilter or nil }
	if type(picked) ~= "table" or type(picked.filters) ~= "table" or type(picked.settings) ~= "table" or type(picked.colors) ~= "table" then return end
	-- Every part uses the first one's list of events.
	local first = picked.filters[1]
	local sends = type(first) == "table" and first.eventList
	if type(sends) ~= "table" then return end
	local others, mine = false, false
	for _, part in pairs(picked.filters) do
		local byYou, byPet, byOthers = Asks(part.sourceFlags)
		local onYou, onPet, onOthers = Asks(part.destFlags)
		if byOthers and (onYou or onPet or onOthers) then others = true end
		-- A part that only asks for what happens to you doesn't send your hits on mobs.
		if byYou and onOthers then mine = true end
		if byPet and onOthers then filter.pets = true end
	end
	if not mine then return end
	filter.sure = true
	for _, event in ipairs(NEEDED) do
		if sends[event] ~= true then filter.sure = false end
	end
	filter.misses = sends.SPELL_MISSED == true
	filter.heals = sends.SPELL_HEAL == true and sends.SPELL_PERIODIC_HEAL == true
	local settings, colors = picked.settings, picked.colors
	local lit = settings.lineHighlighting and colors.highlightedEvents or {}
	if settings.lineColoring and settings.lineColorPriority == 3 then
		-- Colored by event. Other units' lines have the same colors.
		if others then return end
		local palette, byEvent = {}, colors.eventColoring or {}
		for event, sent in pairs(sends) do
			if sent == true then
				local color, kind = byEvent[event] or NO_COLOR, KINDS[event] or "none"
				if lit[event] then color = Bright(color) end
				if event == "PARTY_KILL" then filter.kill = color end
				local known
				for _, entry in ipairs(palette) do
					if Near(entry, color.r, color.g, color.b) then known = entry end
				end
				if not known then
					palette[#palette + 1] = { r = color.r, g = color.g, b = color.b, kind = kind }
				elseif known.kind ~= kind then
					-- One color for several kinds tells only that something of yours happened.
					if (known.kind == "none" or kind == "none") and not RARE[event] then filter.noisy = true end
					known.kind = "any"
				end
			end
		end
		filter.palette, filter.usable = palette, true
		return
	end
	-- Colored by unit, or not at all.
	for event, sent in pairs(sends) do
		if sent == true and not KINDS[event] and not RARE[event] then filter.noisy = true end
		if sent == true and KINDS[event] and lit[event] then filter.bright = true end
	end
	local units = colors.unitColoring or {}
	if not settings.lineColoring then
		if others then return end
		filter.own = WHITE
	elseif settings.lineColorPriority == 2 then
		if others then return end   -- colored by who was hit, so any color is yours
	else
		local own = units[COMBATLOG_FILTER_MINE]
		if type(own) ~= "table" then return end
		for mask, color in pairs(units) do
			if others and mask ~= COMBATLOG_FILTER_MINE and mask ~= COMBATLOG_FILTER_MY_PET and Near(own, color.r, color.g, color.b) then return end
		end
		filter.own = own
	end
	if filter.own then
		filter.light = Bright(filter.own)
		if sends.PARTY_KILL == true and lit.PARTY_KILL and not filter.bright then filter.kill = filter.light end
	end
	if filter.pets then filter.noisy = true end   -- a pet's swing has a line, but no PLAYER_SWING
	filter.usable = true
end

-- Reads the filter again. A pet's hits can come from the game's numbers or from here now.
local function Reread()
	local had = filter.pets
	ReadFilter()
	if filter.pets ~= had and changed then changed() end
end

-- What a line in this color is: a kind (see KINDS), "any" for a hit or heal of yours of unknown kind, or nil if it isn't one.
local function Kind(r, g, b)
	if filter.palette then
		for _, entry in ipairs(filter.palette) do
			if Near(entry, r, g, b) then return entry.kind ~= "none" and entry.kind or nil end
		end
		return nil
	end
	if filter.own == nil or Near(filter.own, r, g, b) or (filter.bright and Near(filter.light, r, g, b)) then return "any" end
	return nil
end

-- The client sends lines only while the Combat Log tab is open: Blizzard_CombatLog switches them off as the tab hides.
-- They are switched on here while only your hits are wanted, and handed back to the tab after. It's not a saved setting.
local trusted = false      -- lines have come since they were last switched on
local doubts = 0
local kept = false         -- switched on here

local function Listen()
	if not on then return end
	local enabled = C_CombatLog.AreFilteredEventsEnabled()
	if Secret(enabled) or enabled then return end
	kept, trusted = true, false
	C_CombatLog.SetFilteredEventsEnabled(true)
end

-- Blizzard's combat log switches the lines off while the game hides a chat window, so the answer waits a frame.
hooksecurefunc(C_CombatLog, "SetFilteredEventsEnabled", function(enabled)
	if on and not Secret(enabled) and not enabled then
		trusted = false
		C_Timer.After(0, Listen)
	end
end)

---------------------------------------------------------------------------
-- The guess
---------------------------------------------------------------------------

-- A hit or heal counts as yours when it lands after you act. A swing's hit lands up to `swing` seconds after PLAYER_SWING,
-- and an extra attack up to `melee` seconds after that hit. Your shot allows `shot` seconds of flight. A spell allows `cast`
-- seconds on your target, and `wide` seconds on anyone for up to `most` hits, for area spells and clicked heals. A channel
-- counts one hit on your target every `channel` seconds.
-- Ticks follow no act. ShyDots knows each spell's rhythm on each mob, so a hit in its school on the beat counts, one per `beat`.
-- Someone else's hit in that instant counts as yours, and a tick of a spell ShyDots doesn't know is missed.
local MINE = { swing = 1.5, melee = 0.12, shot = 1.2, cast = 1.6, wide = 0.3, most = 6, late = 0.06, channel = 0.5, beat = 0.6, acts = 6, held = 4 }
local ticked = {}          -- nameplate -> when a hit on it last counted as your tick
local acts, actAt = {}, 0  -- a ring of recent acts: { till, left, wideTill, wideLeft, usedAt, blow, spell }.
                           -- blow: a melee swing. spell: a caster's, so its damage isn't physical
local channelling, channelAt = false, 0
-- Hits on your target reported just before the act they may belong to.
local late = { n = 0, spot = {}, what = {}, how = {}, amount = {}, school = {}, at = {} }

-- Whether what just landed came from something you did. One act covers everything reported in the instant it's first used.
local function Mine(onTarget, now, what, school)
	local physical = Physical(what, school)
	for i = 1, MINE.acts do
		local a = acts[i]
		if a and a.usedAt == now and not (a.spell and physical) then return true end
	end
	for i = 1, MINE.acts do
		local a = acts[i]
		if a and not (a.spell and physical) then
			-- A swing deals physical damage, or misses.
			local fits = not a.blow or what ~= "WOUND" or school == nil or Secret(school) or school == PHYSICAL
			if onTarget and fits and a.left > 0 and now <= a.till then
				a.left, a.usedAt = a.left - 1, now
				if a.blow then a.till = now + MINE.melee end
				return true
			elseif a.wideLeft > 0 and now <= a.wideTill then
				a.wideLeft, a.usedAt = a.wideLeft - 1, now
				return true
			end
		end
	end
	if onTarget and channelling and now - channelAt >= MINE.channel and not (physical and IsCaster()) then
		channelAt = now
		return true
	end
	return false
end

-- Whether a hit is your DoT's tick. ShyDots says it's on the beat of one of your spells in that school, and no other hit
-- has claimed that beat.
local function Tick(spot, unit, what, school, now)
	if what ~= "WOUND" then return false end
	local last = ticked[spot.nameplate]
	if last == now then return true end
	if last and now - last < MINE.beat then return false end
	local dots = Shy.addons.Dots
	if not (dots and dots.TickOn and dots:IsOn() and dots:TickOn(unit, school)) then return false end
	ticked[spot.nameplate] = now
	return true
end

local Held   -- defined below

-- You acted, so hits may follow. Hits reported just before it are drawn now. Returns whether there was one.
local function Act(till, left, wideTill, wideLeft, blow, spell)
	actAt = actAt % MINE.acts + 1
	local a = acts[actAt]
	if not a then
		a = {}
		acts[actAt] = a
	end
	a.till, a.left, a.wideTill, a.wideLeft, a.usedAt, a.blow, a.spell = till, left, wideTill, wideLeft, nil, blow, spell
	local now, any = GetTime(), false
	for i = 1, late.n do
		local spot = late.spot[i]
		if spot and now - late.at[i] <= MINE.late and Mine(true, now, late.what[i], late.school[i]) then
			draw(spot, late.what[i], late.how[i], late.amount[i], late.school[i], now)
			any = true
		end
		late.spot[i], late.amount[i] = nil, nil
	end
	late.n = 0
	return any
end

local function Guess(spot, unit, onTarget, what, how, amount, school, now)
	if Mine(onTarget, now, what, school) or Tick(spot, unit, what, school, now) then
		draw(spot, what, how, amount, school, now)
	elseif onTarget and what ~= "HEAL" then
		-- A hit on your target waits a moment for an act reported after it.
		local i = late.n % MINE.held + 1
		late.n = math.max(late.n, i)
		late.spot[i], late.what[i], late.how[i], late.amount[i], late.school[i], late.at[i] = spot, what, how, amount, school, now
	end
end

---------------------------------------------------------------------------
-- Pairing with the log
---------------------------------------------------------------------------

-- What happened in the frame `frameAt`, in order: a hit, a line, or a swing (a line's or swing's `kind`).
local events, count, frameAt = {}, 0, 0
local slew, slain = {}, 0  -- your kill lines of that frame: how many events came before each
local due = false          -- Settled runs at the end of this frame
-- From earlier frames: hits without a line yet, lines without a hit yet, and swings whose hit hasn't landed.
local hits, lines, blows = {}, {}, {}
local pool = {}

local function New()
	local e = table.remove(pool)
	if e then return e end
	return {}
end

local function Free(e)
	wipe(e)
	pool[#pool + 1] = e
end

-- Swings of yours that landed: how long each took. A weapon's hits mostly take the same time.
local took, tookAt = {}, 0
local prompt = 0           -- whether hits before SWING.from were your swings' lately (above 0) or others' (below)

local function Took(seconds)
	tookAt = tookAt % SWING.keep + 1
	took[tookAt] = seconds
end

-- The time your swings take, if most took the same, else nil.
local function Usual()
	local n = #took
	if n < SWING.least then return nil end
	local best, most = nil, 0
	for i = 1, n do
		local same = 0
		for k = 1, n do
			if math.abs(took[k] - took[i]) <= SWING.near then same = same + 1 end
		end
		if same > most then best, most = took[i], same end
	end
	return most >= n * SWING.share and best or nil
end

local function Give(hit, kills)
	hit.done = true
	if hit.what == "HEAL" then mendedAt = hit.at end
	if hit.spot then draw(hit.spot, hit.what, hit.how, hit.amount, hit.school, hit.at, true, kills) end
end

-- Whether a line of this kind can be the hit's.
local function Fits(kind, hit)
	if hit.done then return false end
	local what = hit.what
	if kind == "any" then return what == "WOUND" or what == "HEAL" or (filter.misses and MISSED[what] == true) end
	if kind == "heal" then return what == "HEAL" end
	if kind == "miss" then return MISSED[what] == true or (what == "WOUND" and MISSED[hit.how or ""] == true) end
	return what == "WOUND"
end

-- The line at `i` and the hit right after it (step 1) or right before it (step -1), if they fit.
local function Beside(i, step)
	local other = events[i + step]
	if other and other.what and Fits(events[i].kind, other) then return other end
end

-- Marks the lines of your killing blows. The client writes a kill line right before the line of the spell, tick or shot that
-- killed. After a swing's line it comes in the same frame or about 0.1 seconds later, before the swing's hit.
-- A tick is reported between the two lines, so a hit there is paired with the line at once.
local function MarkKills()
	for k = 1, slain do
		local line
		for i = slew[k] + 1, count do
			local e = events[i]
			if e.line and not e.kills and not e.swings and e.kind ~= "swing" then line = e break end
		end
		for i = line and 0 or slew[k], 1, -1 do
			local e = events[i]
			if e.line and not e.kills then line = e break end
		end
		local blow = blows[#blows]
		if line then
			line.kills = true
			if not (line.swings or line.kind == "swing") then blow = nil end
			local hit = events[slew[k] + 1]
			if line == events[slew[k] + 2] and hit.what and not line.done and Fits(line.kind, hit) then
				line.done = true
				killAt = -math.huge   -- the hit is found, so PairKill has none to look for
				Give(hit, true)
			end
		elseif blow and not blow.lined then
			blow = nil
		end
		if blow then blow.kills = true end
	end
	slain = 0
end

-- Whether a kill line came right before the frame's event `i`.
local function AfterKill(i)
	for k = 1, slain do
		if slew[k] == i - 1 then return true end
	end
	return false
end

-- Pairs the lines of the frame with the hit next to them.
local function PairFrame()
	for i = 1, count do
		local line = events[i]
		if line.line then
			local kind, before = line.kind, events[i - 1]
			-- A swing's line comes right after PLAYER_SWING. If the swing missed, the next line is another hit's. After a kill
			-- line it's the spell's that replaced the swing.
			if kind == "swing" then
				line.done = true
			elseif kind == "any" and before and before.swing and not before.lined and not AfterKill(i) then
				before.lined, line.swings = true, true
			end
			local blow = (kind == "swing" or line.swings) and blows[#blows]
			if blow then blow.lined = true end
		end
	end
	MarkKills()
	-- Lines with one hit beside them come first. Each takes a hit away from the lines around it, so the search starts over
	-- after each. Then one line between two hits is settled, and so on.
	local again = true
	while again do
		again = false
		for round = 1, 3 do
			for i = 1, count do
				local line = events[i]
				if line.line and not line.done and (round == 3 or not line.swings) then
					local ahead, behind = Beside(i, 1), Beside(i, -1)
					-- A shot's line has its hit later. What stands before it isn't a tick of yours if it's physical.
					if behind and line.kind == "any" and Physical(behind.what, behind.school) and line.at - shotAt <= MINE.shot then behind = nil end
					if line.swings then
						-- The swing may have missed, and the line be a spell's. A swing's hit is left to PairSwing.
						behind = nil
						if ahead and Physical(ahead.what, ahead.school) and ahead.at ~= castAt then ahead = nil end
					end
					local hit = ahead or behind
					if ahead and behind then
						hit = nil
						if line.kind == "tick" or line.kind == "heal" then
							hit = behind
						elseif line.kind ~= "any" then
							hit = ahead
						elseif round > 1 then
							-- A direct spell's hit follows its line. A tick or a heal comes before it. When it can be either,
							-- both are drawn: another player's hit too many is better than one of yours lost.
							local since = ahead.at - castAt
							local landed = since <= MINE.cast and ahead.onTarget and not Physical(ahead.what, ahead.school)
							hit = (landed or Physical(behind.what, behind.school)) and ahead or behind
							if landed and hit == ahead and since > LOG.near and not Physical(behind.what, behind.school) then Give(behind) end
						end
					end
					if hit then
						line.done, again = true, true
						if hit == ahead and hit.what == "WOUND" then castAt = -math.huge end
						Give(hit, line.kills)
						break
					end
				end
			end
			if again then break end
		end
	end
end

-- Your target as an event is handled, as a nameplate life. nil if it has no nameplate.
local function TargetLife() return Where.Life(C_NamePlate.GetNamePlateForUnit("target")) end

-- A shot or a finished cast is on its way to this unit. You can pick another target before it lands.
local function Aim(spot, now)
	for old, at in pairs(aims) do
		if now - at > LOG.aim then aims[old] = nil end
	end
	if spot then aims[spot] = now end
end

local function AimedAt(spot, now)
	local at = spot and (aims[spot] or (spot.was and aims[spot.was]))
	return at ~= nil and now - at <= LOG.aim
end

-- A hit of this frame that comes some time after its line: a shot's, or a spell's on a unit you aimed at.
local function PairLate(hit)
	if hit.what ~= "WOUND" and hit.what ~= "HEAL" then return false end
	local physical = Physical(hit.what, hit.school)
	for k, line in ipairs(lines) do
		local fits = not physical
		if line.shot then fits = physical ~= IsCaster() end
		-- Your target is cleared as it dies, so the line's target counts too.
		local near = fits and (hit.at == line.at or hit.onTarget or Where.Same(hit.spot, line.spot) or AimedAt(hit.spot, hit.at))
		if hit.at <= line.till and Fits(line.kind, hit) then
			if near then
				Give(hit, line.kills and not line.spare)
				Free(table.remove(lines, k))
				return true
			elseif fits and line.kills and not line.spare then
				-- A killing blow, perhaps on a unit you aimed at earlier. The line stays, for a hit on a unit you surely aimed at.
				line.spare = true
				Give(hit, true)
				return true
			end
		end
	end
	return false
end

-- A hit that can be a swing's: physical or a miss, on the unit you swung at. A swing with a line hit. One without missed.
local function PairSwing(hit)
	local what = hit.what
	if what == "HEAL" then return false end
	for k, blow in ipairs(blows) do
		local there = Where.Same(hit.spot, blow.spot) or (blow.spot == nil and hit.onTarget)
		local missed = what ~= "WOUND" or MISSED[hit.how or ""] == true
		local fits = (blow.lined or blow.extra) and what == "WOUND" or missed and not (blow.lined or blow.extra)
		if there and fits and hit.at <= blow.till and (what ~= "WOUND" or Physical(what, hit.school) or hit.school == nil or Secret(hit.school)) then
			local after = hit.at - blow.at
			if after < SWING.from and not blow.extra then
				-- Too soon for most weapons. It's shown while no second hit has shown such a one to be someone else's.
				if blow.early == nil then
					blow.early = prompt >= 0 and "shown" or "skipped"
					if blow.early == "shown" then
						Give(hit, blow.kills)
						return true
					end
				end
				return false
			end
			local usual = not blow.extra and what == "WOUND" and Usual()
			if usual and math.abs(after - usual) > SWING.near and hit.at < blow.at + usual then
				-- Your hits land later than this one. It's kept, in case yours doesn't come.
				if not blow.maybe then
					blow.maybe, hit.kept = hit, true
					return true
				end
				return false
			end
			if blow.early then prompt = math.max(-3, prompt - 1) end
			if what == "WOUND" and not blow.extra then Took(after) end
			Give(hit, blow.kills)
			table.remove(blows, k)
			if blow.maybe then Free(blow.maybe) end
			Free(blow)
			return true
		end
	end
	return false
end

-- Your spell that missed has no line in the default filter.
local function PairMiss(hit)
	local missed = MISSED[hit.what] or (hit.what == "WOUND" and MISSED[hit.how or ""])
	if not (hit.onTarget and missed) or hit.at - castAt > (SPELLS[hit.what] and MINE.cast or LOG.resist) then return false end
	castAt = -math.huge
	Give(hit)
	return true
end

-- A line whose hit isn't in its frame. A delayed line belongs to the hit of your last cast, if that still waits. Soon after
-- a swing it's the swing's, or an extra attack's.
local function LineAlone(line)
	for _, hit in ipairs(hits) do
		if not hit.done and hit.onTarget and math.abs(hit.at - castAt) <= LOG.near and line.at - hit.at <= LOG.wait and Fits(line.kind, hit) then
			Give(hit, line.kills)
			return true
		end
	end
	if line.kind == "shot" or line.at - shotAt <= MINE.shot then
		shotAt, line.shot = -math.huge, true
		return false
	end
	if line.at - swungAt > LOG.proc or line.kind == "tick" or line.kind == "heal" then return false end
	local last = blows[#blows]
	if last and not last.lined and not last.extra then
		last.lined, last.kills = true, line.kills
		return true
	end
	local blow = New()
	blow.at, blow.till, blow.extra, blow.spot, blow.kills = line.at, line.at + SWING.till, true, line.spot, line.kills
	blows[#blows + 1] = blow
	return true
end

-- A spell's hit on the unit you killed. Its line can have gone to another hit in that frame, and it must not be lost.
local function PairKill(hit)
	if hit.what ~= "WOUND" or not hit.spot or hit.at - killAt > LOG.flight or not Where.Same(hit.spot, killed) then return false end
	if Physical(hit.what, hit.school) then return false end
	Give(hit)
	return true
end

local Settled

-- Runs Settled once more when the first kept hit or line has waited long enough.
local waking
local function Wake(now)
	local first
	for _, hit in ipairs(hits) do
		if not first or hit.at + LOG.wait < first then first = hit.at + LOG.wait end
	end
	for _, line in ipairs(lines) do
		if not first or line.till < first then first = line.till end
	end
	for _, blow in ipairs(blows) do
		local usual = blow.maybe and (Usual() or 0)
		local till = usual and blow.at + usual + SWING.near or blow.till
		if not first or till < first then first = till end
	end
	if first and not (waking and waking <= first and waking > now) then
		waking = first
		C_Timer.After(math.max(0, first - now) + 0.01, Settled)
	end
end

-- Pairs what the frame brought, then drops what has waited too long.
local function Settle(now)
	PairFrame()
	for i = 1, count do
		local e = events[i]
		if e.what then
			if e.done or not (PairLate(e) or PairSwing(e) or PairMiss(e) or PairKill(e)) then
				if not e.done then hits[#hits + 1], e.kept = e, true end
			end
		elseif e.line and not e.done and not e.swings and not filter.noisy then
			if not LineAlone(e) then
				local line = New()
				line.at, line.kind, line.shot, line.spot, line.till = e.at, e.kind, e.shot, e.spot, e.at + (e.shot and LOG.shot or LOG.flight)
				line.kills = e.kills
				lines[#lines + 1] = line
			end
			mendedAt = e.at   -- maybe a heal on someone without a nameplate
		end
	end
	for i = 1, count do
		local e = events[i]
		events[i] = nil
		if not e.kept then Free(e) end
	end
	count = 0
	-- A line whose hit never came takes the nearest one that came before it.
	for k = #lines, 1, -1 do
		local line = lines[k]
		if now >= line.till then
			local best, gap
			for _, hit in ipairs(hits) do
				local d = math.abs(line.at - hit.at)
				if not hit.done and d <= LOG.wait and Fits(line.kind, hit) and hit.onTarget and not Physical(hit.what, hit.school) and (not gap or d < gap) then
					best, gap = hit, d
				end
			end
			if best then Give(best, line.kills) end
			Free(table.remove(lines, k))
		end
	end
	for k = #blows, 1, -1 do
		local blow = blows[k]
		local usual = blow.maybe and (Usual() or 0)
		if blow.maybe and now >= blow.at + usual + SWING.near then
			Give(blow.maybe, blow.kills)
			Free(blow.maybe)
			Free(table.remove(blows, k))
		elseif now > blow.till then
			if blow.early then prompt = math.min(3, prompt + 1) end
			Free(table.remove(blows, k))
		end
	end
	for k = #hits, 1, -1 do
		local hit = hits[k]
		if hit.done or now - hit.at >= LOG.wait then
			-- Your spell's hit without a line: after a few in a row, the log isn't what it seems.
			if not hit.done and hit.onTarget and hit.what == "WOUND" and hit.at - castAt <= MINE.cast and not Physical(hit.what, hit.school) then
				doubts = doubts + 1
				if doubts >= LOG.doubts and now - lineAt > LOG.quiet then trusted = false end
			end
			Free(table.remove(hits, k))
		end
	end
	Wake(now)
end

function Settled()
	due = false
	Settle(GetTime())
end

-- Starts a frame, if `now` is a new one.
local function Frame(now)
	if frameAt ~= now then
		if count > 0 then Settle(frameAt) end
		frameAt, slain = now, 0
	end
	if not due then
		due = true
		C_Timer.After(0, Settled)
	end
end

-- Adds an event to the frame.
local function Add(now)
	Frame(now)
	local e = New()
	count = count + 1
	events[count] = e
	e.at = now
	return e
end

---------------------------------------------------------------------------
-- For Feed.lua
---------------------------------------------------------------------------

-- A hit, miss or heal on a nameplate. spot: Where.Life. Yours are drawn, now or at the end of the frame.
function W.Hit(spot, unit, onTarget, what, how, amount, school)
	local now = GetTime()
	if not (trusted and filter.usable and filter.sure) or (what == "HEAL" and not filter.heals) then
		Guess(spot, unit, onTarget, what, how, amount, school, now)
		return
	end
	-- A swing that a special attack replaces is reported as a hit of 0 beside the real one.
	if what == "WOUND" and (how == nil or how == "") and not Secret(amount) and amount == 0 then return end
	local e = Add(now)
	e.spot, e.onTarget, e.what, e.how, e.amount, e.school = spot, onTarget, what, how, amount, school
end

-- A heal or a hit on you or your pet. It can have a line of yours too: some spells hurt their caster, or split damage.
function W.OnYou(what, school)
	if not (on and trusted) then return end
	local e = Add(GetTime())
	e.what, e.school = what, school
end

-- Whether a heal on a friend without a nameplate is yours. Returns nil if the frame's lines tell it later (W.Mended).
function W.Heal(onTarget, school)
	if trusted and filter.usable and filter.heals then
		Add(GetTime()).what = "HEAL"
		return nil
	end
	return Mine(onTarget, GetTime(), "HEAL", school)
end

-- Whether one of your heals landed in the frame `at`.
function W.Mended(at)
	if count > 0 and frameAt == at then Settle(at) end
	return mendedAt == at
end

-- A unit whose nameplate is gone was hit. Returns the spot of the swing that is still on its way to such a unit.
function W.Struck()
	for k = #blows, 1, -1 do
		local spot = blows[k].spot
		if spot and spot.gone then return spot end
	end
	if aimed and aimed.gone and GetTime() - aimedAt <= SWING.till then return aimed end
end

-- Whether your kill lines can be told from other lines. If so, only a hit drawn with `kills` is a killing blow of yours.
function W.Kills()
	local color = on and trusted and filter.usable and filter.kill
	return color and not Kind(color.r, color.g, color.b) or false
end

-- Whether your pet's hits are drawn here, since the filter sends them.
function W.Pets()
	return on and filter.usable and filter.sure and filter.pets == true
end

local function Reset()
	for i = 1, count do events[i] = nil end
	count, slain, late.n, doubts, castAt, swungAt = 0, 0, 0, 0, -math.huge, -math.huge
	shotAt, killAt, killed, castOn = -math.huge, -math.huge, nil, nil
	wipe(aims)
	wipe(hits)
	wipe(lines)
	wipe(blows)
end

-- Stops a frame after W.Set(false). A setting can go off and on again within a frame, and the hits of that frame are only
-- paired at its end.
local wants, leaving = false, false
local function Leave()
	leaving = false
	if wants then return end
	on, trusted = false, false
	Reset()
	if kept then
		kept = false
		if not ChatFrame2:IsShown() then C_CombatLog.SetFilteredEventsEnabled(false) end
	end
end

-- wanted: only your hits are drawn on nameplates. drawer: see `draw`. onChange: see `changed`.
function W.Set(wanted, drawer, onChange)
	draw, changed, wants = drawer, onChange, wanted
	if wanted then
		on = true
		ReadFilter()
		Listen()
	elseif on and not leaving then
		leaving = true
		C_Timer.After(0, Leave)
	end
end

local function Line(_, r, g, b, order)
	if not on or order == Enum.CombatLogMessageOrder.Oldest then return end   -- Oldest: the log is being refilled
	if Secret(r) or Secret(g) or Secret(b) then return end
	local all = Blizzard_CombatLog_Filters
	if all and all.currentFilter ~= filter.id then Reread() end
	if not filter.usable then return end
	local now, kind = GetTime(), Kind(r, g, b)
	if not kind then
		if filter.kill and Near(filter.kill, r, g, b) then
			killAt, killed = now, TargetLife()
			Frame(now)
			slain = slain + 1
			slew[slain] = count
		end
		return
	end
	doubts, lineAt = 0, now
	if not trusted then
		trusted = true
		-- The first line. A hit reported just before it may be the one it's about.
		local spell = IsCaster() and now - swungAt > SWING.till
		if kind ~= "swing" and kind ~= "swingmiss" and kind ~= "miss" and Act(now, 1, now, 1, nil, spell) then
			slain = 0   -- the kill was that hit's
			return
		end
	end
	if kind == "swingmiss" then return end   -- the miss is paired with its swing
	local e = Add(now)
	e.line, e.kind = true, kind
	e.spot = TargetLife()
end

local function Swing(_, swing)
	local now, shot = GetTime(), swing == RANGED
	aimed, aimedAt = TargetLife(), now
	if not on then return end
	if shot then Act(now + MINE.shot, 1, 0, 0) else Act(now + MINE.swing, 2, 0, 0, true) end
	-- From here on also while no line can be used yet: the first one may be this swing's.
	if shot then   -- its line and its hit come later
		shotAt = now
		Aim(aimed, now)
		return
	end
	swungAt = now
	Add(now).swing = true
	local blow = New()
	blow.at, blow.till = now, now + SWING.till
	blow.spot = aimed
	blows[#blows + 1] = blow
end

-- The client's events this file needs. Those in MY are only for you.
W.HANDLERS = {
	PLAYER_SWING = Swing,
	COMBAT_LOG_MESSAGE = Line,
	UNIT_SPELLCAST_START = function()
		if on then castOn = TargetLife() end
	end,
	UNIT_SPELLCAST_SUCCEEDED = function()
		if not on then return end
		local now = GetTime()
		castAt = now
		Aim(castOn or TargetLife(), now)
		castOn = nil
		Act(now + MINE.cast, 1, now + MINE.wide, MINE.most, nil, IsCaster())
	end,
	UNIT_SPELLCAST_CHANNEL_START = function() channelling, channelAt = true, 0 end,
	UNIT_SPELLCAST_CHANNEL_STOP = function() channelling = false end,
	-- A filter can be changed at any time, and an instance starts with the lines off.
	PLAYER_REGEN_DISABLED = function()
		if not on then return end
		Reread()
		Listen()
	end,
}
W.MY = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true }

-- A nameplate lost its unit.
function W.Gone(nameplate)
	ticked[nameplate] = nil
end
