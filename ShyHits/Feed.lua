-- Turns events into numbers, and turns Blizzard's floating combat text off while ours draws.
-- UNIT_COMBAT (unit, what, how, amount, school) reports each hit a unit takes, with no source.
-- "WOUND" with an amount is damage, and without one a miss or absorb. "HEAL" is a heal.
-- Anything else is a word (CombatFeedbackText).
-- It fires once per unit token. "nameplateN" is used, and "target" only until a nameplate token is seen.
-- Heals on you get the caster's name from COMBAT_TEXT_UPDATE, matched by amount within WINDOW.
-- Any payload may be secret. A secret amount is still drawn. A secret kind or name is skipped.
-- A hit well over your usual is drawn larger. The usual is learned from readable amounts.

local ADDON, ns = ...
local T, Stage, Where = ns.T, ns.Stage, ns.Where
local UI, Theme = Shy.UI, Shy.Theme
local Secret = issecretvalue

local F = {}
ns.Feed = F

local PHYSICAL = Enum.Damageclass.MaskPhysical
local WINDOW = 0.15   -- seconds between a heal and its caster's name
-- The game's CVars ours replace, set while ours draw and restored after. Fields:
-- 1. The CVar. 2. Our setting it follows (nil: nameplate numbers).
-- 3. true if it's off whenever ours are on, else only while ours draw on nameplates. Healing is true because
--    the game shows no heal on a full-health target, so we always draw nameplate heals.
-- 4. The shipped value. CVars are per install and ours per account, so a saved "0" may be ours.
--    It's never restored for a CVar that ships on, or the game's numbers would stay off for good.
-- 5. The value with only your hits drawn and a pet out. Pet hits can't be told apart there (about half the
--    guesses were wrong with ten others in melee). So the game's exact numbers show them, and "back" keeps world text.
-- 6. The off value, default "0". World text only shrinks at 0, so it's made too big to see.
local ENGINE = {
	{ "floatingCombatTextCombatDamage_v2", nil, false, "1" }, { "floatingCombatTextCombatHealing_v2", "plates", true, "1" },
	{ "floatingCombatTextPetMeleeDamage_v2", nil, false, "1", "1" }, { "floatingCombatTextPetSpellDamage_v2", nil, false, "0", "1" },
	{ "WorldTextScale_v2", "gainXP", false, "1", "back", "1000" },
	{ "floatingCombatTextRepChanges_v2", "gainRep", true, "0" },
	{ "floatingCombatTextHonorGains_v2", "gainHonor", true, "0" },
}
local WORLD, HUGE = "WorldTextScale_v2", 1000
-- COMBAT_TEXT_UPDATE kinds that are a heal on you (CombatTextConstants.lua).
local HEALS = {
	HEAL = true, HEAL_CRIT = true, PERIODIC_HEAL = true, PERIODIC_HEAL_CRIT = true,
	HEAL_ABSORB = true, HEAL_CRIT_ABSORB = true, PERIODIC_HEAL_ABSORB = true,
}
local STOPPED = { ABSORB = true, BLOCK = true, RESIST = true }
local NEAR = { "target", "focus", "mouseover" }
local inParty = { party1 = true, party2 = true, party3 = true, party4 = true }
-- Size against the usual plain amount of that sort lately. `learn` is how fast the usual follows, and one hit
-- moves it at most `step` times, so a freak hit changes little. A crit compares to `crit` times the usual.
-- The ratio is flattened by `curve` and capped at `most`. It only ever grows. The usual sits above most hits,
-- since one heavy hit outweighs several plain ones and nameplates count everyone's. Shrinking would shrink nearly all.
local WEIGH = { learn = 0.15, step = 1.25, crit = 1.8, curve = 0.35, most = 1.30, critMost = 1.20 }
local usual = {}           -- what was hit and how ("deal", "mend", "hurt", "healed") -> the usual plain amount lately
F.PLAY = {}                -- the same for the sample fight, so it doesn't skew real fights

local drawing = false      -- drawing on nameplates
local ownsXP = false       -- the game's world text is off, so we draw XP
local platesSpeak = false  -- UNIT_COMBAT has fired for a nameplate token: "target" is ignored
local heard = {}           -- nameplate -> { time, what, viaTarget } of the last hit drawn
local waiting, names = {}, {}   -- heals awaiting a name; names awaiting a heal
local classes = {}         -- player name -> class
local unknown = {}         -- player name -> when no unit of theirs was found. Retried after MISS
local MISS = 5             -- seconds
-- Cached per token, because UNIT_COMBAT names several tokens for every hit.
local plateToken = setmetatable({}, { __index = function(t, unit)
	local is = unit:sub(1, 9) == "nameplate"
	t[unit] = is
	return is
end })

local function Short(n)
	n = math.floor(n + 0.5)
	if n >= 1000000 then return ("%.1f%s"):format(n / 1000000, SECOND_NUMBER_CAP_NO_SPACE) end
	if n >= 10000 then return ("%.1f%s"):format(n / 1000, FIRST_NUMBER_CAP_NO_SPACE) end
	return tostring(n)
end

-- Returns kind (a key of Stage.KIND), word and isHeal. Returns nil for events not shown.
local function Read(what, how, amount)
	if what == "HEAL" then
		if not Secret(amount) and amount == 0 then return nil end
		return how == "CRITICAL" and "crit" or "hit", nil, true
	elseif what == "WOUND" then
		if Secret(amount) or amount ~= 0 then
			if how == "CRITICAL" or how == "CRUSHING" then return "crit" end
			if how == "GLANCING" then return "glance" end
			return "hit"
		end
		return "word", STOPPED[how] and CombatFeedbackText[how] or CombatFeedbackText.MISS
	elseif what == "ENERGIZE" then
		return nil
	end
	local word = CombatFeedbackText[what]
	if word then return "word", word end
end

-- Returns the size factor, 1 or more. Secret amounts aren't weighed. Only plain hits teach the usual.
local function Weigh(book, sort, kind, amount)
	if not T.db.weigh or kind == "glance" or Secret(amount) then return 1 end
	local base = book[sort]
	if amount <= 0 then return 1 end
	if kind == "hit" then
		book[sort] = base and math.max(base / WEIGH.step, math.min(base * WEIGH.step, base + (amount - base) * WEIGH.learn)) or amount
	end
	if not base then return 1 end
	if kind == "crit" then
		return math.max(1, math.min(WEIGH.critMost, (amount / (base * WEIGH.crit)) ^ WEIGH.curve))
	end
	return math.max(1, math.min(WEIGH.most, (amount / base) ^ WEIGH.curve))
end

-- Heals use one color. Damage uses its school's, and physical damage on you is red.
local function Tint(onYou, heal, school)
	if heal then
		local c = UI.colors.good
		return c[1], c[2], c[3]
	end
	local known = T.db.schools and school ~= nil and not Secret(school)
	if onYou and not (known and school ~= PHYSICAL) then return Theme.Harm() end
	return Theme.School(known and school or PHYSICAL)
end

-- Draws one hit into a pair of lanes. `book` holds the usual amounts (default: real fights).
-- Returns the entry and whether it was a heal.
function F.Tell(pair, onYou, what, how, amount, school, book)
	local kind, word, heal = Read(what, how, amount)
	if not kind then return nil end
	if word then
		if not T.db.words then return nil end
		local c = UI.colors.dim
		return Stage.Add(pair.hurt, kind, nil, c[1], c[2], c[3], "%s", word)
	end
	local r, g, b = Tint(onYou, heal, school)
	local lane = heal and pair.heal or pair.hurt
	if kind == "crit" and not heal and pair.crit and T.db.motion ~= "calm" then lane = pair.crit end
	local grow = Weigh(book or usual, onYou and (heal and "healed" or "hurt") or (heal and "mend" or "deal"), kind, amount)
	local sign = heal and "+" or (onYou and "-" or "")
	if Secret(amount) then return Stage.Add(lane, kind, grow, r, g, b, sign .. "%d", amount), heal end
	return Stage.Add(lane, kind, grow, r, g, b, "%s", sign .. Short(amount)), heal
end

-- Characters on this client have a first name and a surname. An event may carry either form.
local function Is(unit, name)
	local first, last = UnitNameUnmodified(unit)
	if first == nil or Secret(first) or Secret(last) then return false end
	if name == first then return true end
	return last ~= nil and last ~= "" and name == first .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. last
end

local function Look(unit, name)
	local player = UnitIsPlayer(unit)
	if player == nil or Secret(player) or not player or not Is(unit, name) then return nil end
	local class = UnitClassBase(unit)
	if class == nil or Secret(class) then return nil end
	return class
end

-- Searched among current unit tokens, then cached.
local function Class(name)
	local class = classes[name]
	if class then return class end
	-- An unseen healer heals again and again, so a recent miss isn't searched again yet.
	local missed = unknown[name]
	if missed and GetTime() - missed < MISS then return nil end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do class = class or Look("raid" .. i, name) end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do class = class or Look("party" .. i, name) end
	end
	for _, unit in ipairs(NEAR) do class = class or Look(unit, name) end
	if not class then
		for _, nameplate in ipairs(C_NamePlate.GetNamePlates()) do
			local unit = not nameplate:IsForbidden() and nameplate.unitToken   -- set by Blizzard's nameplate code
			if type(unit) == "string" and not Secret(unit) then class = class or Look(unit, name) end
		end
	end
	classes[name] = class
	unknown[name] = not class and GetTime() or nil
	return class
end

local function Label(entry, name)
	-- A secret name can't be compared with yours, so it's skipped.
	if Secret(name) or type(name) ~= "string" or name == "" or Is("player", name) then return end
	local class = Class(name)
	local color = class and Shy.ClassColor(class)
	if color then
		Stage.Tail(entry, color.r, color.g, color.b, "%s", name)
	else
		local c = UI.colors.dim
		Stage.Tail(entry, c[1], c[2], c[3], "%s", name)
	end
end

local function Fits(a, b)
	if a == nil or b == nil or Secret(a) or Secret(b) then return true end
	return a == b
end

-- Removes and returns the first item within WINDOW whose amount matches.
local function Take(list, amount, now)
	for i = #list, 1, -1 do
		if now - list[i].time > WINDOW then table.remove(list, i) end
	end
	for i, item in ipairs(list) do
		if Fits(item.amount, amount) then return table.remove(list, i) end
	end
end

-- The heal and its caster's name can arrive in either order.
local function Healed(entry, amount)
	local now = GetTime()
	local said = Take(names, amount, now)
	if said then
		Label(entry, said.name)
	else
		waiting[#waiting + 1] = { entry = entry, amount = amount, time = now }
	end
end

local function Named(name, amount)
	local now = GetTime()
	local up = Take(waiting, amount, now)
	if up then
		Label(up.entry, name)
	else
		names[#names + 1] = { name = name, amount = amount, time = now }
	end
end

local function OnYou(what, how, amount, school)
	local entry, heal = F.Tell(Where.You(), true, what, how, amount, school)
	if entry and heal and T.db.healer then Healed(entry, amount) end
end

local plated, platedAt   -- set in Written and Settle, below

-- Whose hit. The game never says. When only yours are wanted, a hit or heal counts as yours when it lands right
-- after you act. Your swing allows `melee` seconds and two hits, since one may be an extra attack. Your shot allows
-- `shot` seconds of flight. A spell allows `cast` seconds on your target, and `wide` seconds on anyone for up to `most`
-- hits, for area spells and clicked heals. A channel counts one hit on your target every `channel` seconds.
-- DoT ticks follow no act. ShyDots knows each spell's rhythm on each mob, so a hit in its school on the beat counts,
-- one per `beat`. It's a guess. Someone else's hit in that instant counts as yours, and a proc's later DoT is missed.
-- Pet hits aren't guessed. The game's numbers show them (ENGINE, above).
local MINE = { melee = 0.12, shot = 1.2, cast = 1.6, wide = 0.3, most = 6, late = 0.06, channel = 0.5, beat = 0.6, acts = 6, held = 4 }
local ticked = {}          -- nameplate -> when a hit on it last counted as your tick
local onlyMine = false     -- only your hits are drawn on nameplates
local acts, actAt = {}, 0  -- a ring of recent acts: { till, left, wideTill, wideLeft, usedAt }
local channelling, channelAt = false, 0
-- Hits on your target reported just before the act they may belong to. The game may report the hit first.
local late = { n = 0, plate = {}, what = {}, how = {}, amount = {}, school = {}, at = {} }

-- Whether what just landed, on your target or anyone, came from something you did. One act covers everything
-- reported in the instant it's first used, since one hit is reported under several tokens.
local function Mine(onTarget, now)
	for i = 1, MINE.acts do
		local a = acts[i]
		if a and a.usedAt == now then return true end
	end
	for i = 1, MINE.acts do
		local a = acts[i]
		if a then
			if onTarget and a.left > 0 and now <= a.till then
				a.left, a.usedAt = a.left - 1, now
				return true
			elseif a.wideLeft > 0 and now <= a.wideTill then
				a.wideLeft, a.usedAt = a.wideLeft - 1, now
				return true
			end
		end
	end
	if onTarget and channelling and now - channelAt >= MINE.channel then
		channelAt = now
		return true
	end
	return false
end

-- Whether a hit on a nameplate is your DoT's tick. ShyDots says it's on the beat of one of your spells
-- in that school, and no other hit has claimed that beat.
local function Tick(nameplate, unit, what, school, now)
	if what ~= "WOUND" then return false end
	local last = ticked[nameplate]
	if last == now then return true end
	if last and now - last < MINE.beat then return false end
	local dots = Shy.addons.Dots
	if not (dots and dots.TickOn and dots:IsOn() and dots:TickOn(unit, school)) then return false end
	ticked[nameplate] = now
	return true
end

local Written   -- defined below

-- You acted, so hits may follow. Hits held from just before it are drawn now.
local function Act(till, left, wideTill, wideLeft)
	if not onlyMine then return end
	actAt = actAt % MINE.acts + 1
	local a = acts[actAt]
	if not a then
		a = {}
		acts[actAt] = a
	end
	a.till, a.left, a.wideTill, a.wideLeft, a.usedAt = till, left, wideTill, wideLeft, nil
	local now = GetTime()
	for i = 1, late.n do
		local nameplate = late.plate[i]
		if nameplate and now - late.at[i] <= MINE.late and not nameplate:IsForbidden() and Mine(true, now) then
			Written(nameplate, late.what[i], late.how[i], late.amount[i], late.school[i])
		end
		late.plate[i], late.amount[i] = nil, nil
	end
	late.n = 0
end

local function OnPlate(unit, what, how, amount, school)
	local viaTarget = unit == "target"
	if not viaTarget and not plateToken[unit] then return end
	if viaTarget and platesSpeak then return end
	local nameplate = C_NamePlate.GetNamePlateForUnit(unit)
	if not nameplate or nameplate:IsForbidden() then return end
	if nameplate == C_NamePlate.GetNamePlateForUnit("player") then return end   -- handled as "player"
	local now = GetTime()
	local last = heard[nameplate]
	if not last then
		last = {}
		heard[nameplate] = last
	elseif not viaTarget and last.viaTarget and last.time == now and last.what == what then
		-- Already drawn as "target". Only once, because a second hit in the same frame is a new hit.
		platesSpeak, last.viaTarget = true, false
		return
	end
	if not viaTarget then platesSpeak = true end
	last.time, last.what, last.viaTarget = now, what, viaTarget
	if onlyMine then
		local onTarget = nameplate == C_NamePlate.GetNamePlateForUnit("target")
		if not Mine(onTarget, now) and not Tick(nameplate, unit, what, school, now) then
			-- Not yours yet as far as we can tell. A hit on your target waits a moment for an act reported after it.
			if onTarget and what ~= "HEAL" then
				local i = late.n % MINE.held + 1
				late.n = math.max(late.n, i)
				late.plate[i], late.what[i], late.how[i], late.amount[i], late.school[i], late.at[i] = nameplate, what, how, amount, school, now
			end
			return
		end
	end
	Written(nameplate, what, how, amount, school)
end

function Written(nameplate, what, how, amount, school)
	local pair = Where.Plate(nameplate)
	if what == "HEAL" then
		local now = GetTime()
		if platedAt ~= now then plated, platedAt = 0, now end
		plated = plated + 1
	else
		Where.Hit(pair)   -- gains that follow come from this unit
	end
	F.Tell(pair, false, what, how, amount, school)
end

-- A heal on a friend with no usable nameplate. It goes on their unit frame,
-- or by your character with their name when no frame of ours is visible.
local function OnFrame(unit, what, how, amount, school)
	local pair = Where.Frame(unit)
	if pair then
		F.Tell(pair, false, what, how, amount, school)
		return
	end
	local kind = Read(what, how, amount)
	if not kind then return end
	local name = UnitName(unit)   -- drawn unread if secret
	if not Secret(name) and name == nil then name = "" end
	local c, lane = UI.colors.good, Where.You().gain
	local grow = Weigh(usual, "mend", kind, amount)
	if Secret(amount) then
		Stage.Add(lane, kind, grow, c[1], c[2], c[3], "+%d %s", amount, name)
	else
		Stage.Add(lane, kind, grow, c[1], c[2], c[3], "+%s %s", Short(amount), name)
	end
end

-- One heal is reported under every token its unit has: party, target and nameplate.
-- The game won't say which nameplate is which party member, and in combat not even whether your target is one.
-- So one instant's reports are held to its end and settled together. A heal a nameplate drew shows nowhere else.
-- Otherwise a party member's goes on their frame. Your target's shows only if no party member's was reported,
-- since it's one of them otherwise, and only if it isn't you.
local held = { n = 0, unit = {}, how = {}, amount = {}, school = {} }
plated = 0                        -- heals drawn by nameplates in the instant `platedAt`
local youAt                       -- the instant a heal on you was last reported

local function Settle()
	local n, stamp = held.n, held.at
	held.n = 0
	if not T:IsOn() then return end
	local byPlates = platedAt == stamp and plated or 0
	local parties, target = 0, nil
	for i = 1, n do
		if held.unit[i] == "target" then target = i else parties = parties + 1 end
	end
	if parties > 0 then
		-- As many drawn by nameplates as party reports means those were these.
		if byPlates < parties then
			for i = 1, n do
				if held.unit[i] ~= "target" then OnFrame(held.unit[i], "HEAL", held.how[i], held.amount[i], held.school[i]) end
			end
		end
	elseif target and byPlates == 0 and youAt ~= stamp then
		OnFrame("target", "HEAL", held.how[target], held.amount[target], held.school[target])
	end
	for i = 1, n do held.amount[i] = nil end
end

local function Friend(unit, how, amount, school)
	local now = GetTime()
	if held.n == 0 or held.at ~= now then
		if held.n == 0 then C_Timer.After(0, Settle) end
		held.at = now
	end
	local i = held.n + 1
	held.n = i
	held.unit[i], held.how[i], held.amount[i], held.school[i] = unit, how, amount, school
end

local function Combat(unit, what, how, amount, school)
	if not T:IsOn() then return end
	if Secret(unit) or Secret(what) or type(unit) ~= "string" then return end
	if Secret(how) then how = nil end
	local heal = what == "HEAL"
	if unit == "player" then
		if heal then youAt = GetTime() end
		if T.db.you then OnYou(what, how, amount, school) end
		return
	end
	-- Nameplate hits are ours only while the game's numbers are off there. Heals always are.
	if drawing or (heal and T.db.plates) then OnPlate(unit, what, how, amount, school) end
	if heal and T.db.friends and (inParty[unit] or unit == "target") and (not onlyMine or Mine(unit == "target", GetTime())) then
		Friend(unit, how, amount, school)
	end
end

local function CombatText(kind)
	if not (T:IsOn() and T.db.you and T.db.healer) then return end
	if Secret(kind) or not HEALS[kind] then return end
	local name, amount = C_CombatText.GetCurrentEventInfo()
	Named(name, amount)
end

-- Blizzard's numbers are off while ours draw on nameplates. Saved values are restored otherwise.
local function Engine()
	local db = T.db
	-- Party and raid each have a choice: everyone's ("all"), only yours ("mine"), or the game's ("game").
	-- Solo, a hit on a nameplate is yours or your pet's.
	local mode = "all"
	if IsInGroup() then mode = IsInRaid() and db.raid or db.party end
	drawing = db.on and db.plates and mode ~= "game"
	onlyMine = drawing and mode == "mine"
	-- With no pet out, the game's numbers have nothing left to show there.
	local pet = onlyMine and UnitExists("pet")
	for _, setting in ipairs(ENGINE) do
		local name, key, anywhere, ships, inRaid = setting[1], setting[2], setting[3], setting[4], setting[5]
		local off = setting[6] or "0"
		-- The value while ours draw. It's off, or field 5's pet value. nil means restore it.
		local held = (key == nil or db[key]) and ((anywhere and db.on) or drawing) and off or nil
		if pet and inRaid then held = inRaid ~= "back" and inRaid or nil end
		if ns.left then held = nil end   -- given back for good by Shy.Leave
		local is = GetCVar(name)
		if is == nil then
			-- This client doesn't have this CVar.
		elseif held then
			if db.cvars[name] == nil then db.cvars[name] = is end
			if is ~= held then SetCVar(name, held) end
		elseif db.cvars[name] ~= nil then
			local back = db.cvars[name]
			if back == "0" or back == off then back = ships end
			if is ~= back then SetCVar(name, back) end
			db.cvars[name] = nil
		elseif not db.mended and (is == "0" or is == off) and ships ~= is then
			SetCVar(name, ships)   -- left off with nothing saved. Fixed once
		end
	end
	db.mended = true
	-- Read back. We draw XP only once the game's world text is gone, so it never shows twice.
	ownsXP = drawing and db.gainXP == true and (tonumber(GetCVar(WORLD)) or 0) >= HUGE
end

-- COMBAT_TEXT_UPDATE reports one active unit, normally set by Blizzard's scrolling combat text.
local function Listen()
	if C_CombatText.GetActiveUnit() == nil then C_CombatText.SetActiveUnit("player") end
end

local function Gone(unit)
	if Secret(unit) or type(unit) ~= "string" then return end
	local nameplate = C_NamePlate.GetNamePlateForUnit(unit)
	if nameplate then
		Where.LetGo(nameplate, unit)
		heard[nameplate], ticked[nameplate] = nil, nil
	end
end

local HANDLERS = {
	UNIT_COMBAT = Combat,
	COMBAT_TEXT_UPDATE = CombatText,
	GROUP_ROSTER_UPDATE = Engine,
	PLAYER_ENTERING_WORLD = function()
		Engine()
		Listen()
	end,
	-- Nameplates are pooled, so a new unit mustn't inherit the last one's lanes.
	NAME_PLATE_UNIT_ADDED = Gone,
	NAME_PLATE_UNIT_REMOVED = Gone,
	-- Your acts, for telling your own hits apart (Mine).
	PLAYER_SWING = function(_, kind)
		local now = GetTime()
		if kind == Enum.PlayerSwingType.Ranged then Act(now + MINE.shot, 1, 0, 0) else Act(now + MINE.melee, 2, 0, 0) end
	end,
	UNIT_SPELLCAST_SUCCEEDED = function()
		local now = GetTime()
		Act(now + MINE.cast, 1, now + MINE.wide, MINE.most)
	end,
	UNIT_SPELLCAST_CHANNEL_START = function() channelling, channelAt = true, 0 end,
	UNIT_SPELLCAST_CHANNEL_STOP = function() channelling = false end,
	UNIT_PET = Engine,   -- a pet came or went, which changes who shows its hits
}
local MY = { UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_PET = true }

function F.Start()
	local events = CreateFrame("Frame")
	for event in pairs(HANDLERS) do
		if MY[event] then events:RegisterUnitEvent(event, "player") else events:RegisterEvent(event) end
	end
	events:SetScript("OnEvent", function(_, event, ...) HANDLERS[event](...) end)
	-- Frames and fonts are built out of combat. Nameplates use the size setting. Your box uses size times its scale.
	local function Warm()
		if T:IsOn() then Stage.Warm(T.db.size, T.db.size * Where.box:GetScale()) end
	end
	ns.OnApply(function()
		Engine()
		if not T:IsOn() then Stage.Clear() end
		Warm()
	end)
	Engine()
	Listen()
	Warm()
end

function F.Drawing()
	return drawing
end

function F.OnlyMine()
	return onlyMine
end

-- Whether we draw kill XP because the game's world text is off.
function F.OwnsXP()
	return ownsXP
end

-- Seconds in, on you or not, then the UNIT_COMBAT payload.
F.SAMPLE = {
	{ 0.00, false, "WOUND", "", 45, 1 },
	{ 0.35, false, "WOUND", "", 18, 8 },
	{ 0.60, true,  "WOUND", "", 32, 1 },
	{ 0.90, false, "WOUND", "CRITICAL", 110, 1 },
	{ 1.50, false, "DODGE", "", 0, 1 },
	{ 1.80, true,  "HEAL", "", 312, 2, healer = { "Clara", "PRIEST" } },
	{ 2.20, false, "WOUND", "", 64, 4 },
	{ 2.60, true,  "WOUND", "", 27, 32 },
	{ 3.00, false, "WOUND", "GLANCING", 22, 1 },
	{ 3.40, true,  "HEAL", "CRITICAL", 540, 8, healer = { "Bram", "DRUID" } },
	{ 3.90, false, "WOUND", "", 71, 1, kill = true, xp = 120, rep = { "Stormwind", 75 } },
	{ 4.50, true, coin = 1240 },
}

function F.Sample(pair, line)
	local gains = ns.Gains
	if line.coin then
		if gains and pair.gain and T.db.gainCoin then gains.Show("coin", line.coin, nil, pair.gain) end
		return
	end
	local entry, heal = F.Tell(pair, line[2], line[3], line[4], line[5], line[6], F.PLAY)
	if entry and heal and line.healer and T.db.healer then
		local color = Shy.ClassColor(line.healer[2])
		if color then Stage.Tail(entry, color.r, color.g, color.b, "%s", line.healer[1]) end
	end
	if entry and line.kill then
		Stage.Final(pair.hurt, pair.crit)
		if gains and pair.gain then
			if line.xp and T.db.gainXP then gains.Show("xp", line.xp, nil, pair.gain, gains.AFTER) end
			if line.rep and T.db.gainRep then gains.Show("rep", line.rep[2], line.rep[1], pair.gain, gains.AFTER) end
		end
	end
end

-- Plays a sample fight on your target's nameplate and on you. Coin shows by you either way, as in play.
function F.Test()
	local db = T.db
	if not db.on then
		T:Print("the numbers are off. Turn them on to see a sample.")
		return
	end
	local nameplate = db.plates and UnitExists("target") and C_NamePlate.GetNamePlateForUnit("target") or nil
	if nameplate and nameplate:IsForbidden() then nameplate = nil end
	if db.plates and not nameplate then
		T:Print(db.you and "showing the numbers on you. Target something with a nameplate to see those too."
			or "target something with a nameplate to see the numbers.")
	end
	for _, line in ipairs(F.SAMPLE) do
		local shown = nameplate
		if line[2] then shown = db.you or line.coin end
		if shown then
			C_Timer.After(line[1], function()
				if line[2] then
					F.Sample(Where.You(), line)
				else
					F.Sample(Where.Plate(nameplate), line)
				end
			end)
		end
	end
end

-- Going back to the game's UI (Shy.Leave) restores the game's numbers as you had them, then leaves them alone.
if Shy.Leave then
	Shy.Leave.Part({ id = "hits", order = 34, title = Shy.Leave.OPTIONS,
		has = function() return T.db ~= nil and next(T.db.cvars) ~= nil end,
		back = function()
			ns.left = true
			Engine()
		end })
end
