-- Buffs one player casts on another, and the ones a class keeps on itself. Works out who in your group lacks
-- which, who could give it, and whether you can. Reads only the game, so it works with players who don't run Shy.
-- Auras can't be read in combat, so there a buff counts as it last was. Exported as ns.GroupBuffs.
--
-- Buff entry fields:
-- spells: the spells that give it; any counts as worn. class, level: who casts it and when it's learned.
-- only(unit, class): whether that player wants it. With no unit it judges by class (nil means it depends).
-- self: kept on yourself and cast only by you; only your own copy counts. shared: anyone's copy will do.
-- blessing: the paladin buff. A friend lacks one while fewer are on them than there are paladins with you.
-- say: its name when asking in chat. short: its name in a list. chat: the name always used in chat.
-- item: a conjured or crafted item. Counts as worn while your bags hold a rank good for your level.
-- makes: the end of the item's name, for one the game names no item for. fare: food or drink; any of that level counts.
-- ask: needed now and then, never offered unasked. also: spells that do the same job.
-- tank: matters to tanks. Anyone is offered it, but the ask button only asks for it while you tank.

local ADDON, ns = ...

local B = {}
ns.GroupBuffs = B

local LOW = 60   -- seconds left when a buff counts as running out
local TAKES = 10 -- a spell rank can only go on someone at most this many levels below the rank's learn level

local function Mana(_, class) return class ~= "WARRIOR" and class ~= "ROGUE" end
local Suits

local function Role(unit)
	local role = UnitGroupRolesAssigned(unit)
	if issecretvalue(role) then return nil end
	return role
end

local function Tank(unit)
	if not unit then return nil end
	return Role(unit) == "TANK"
end

-- By ShyCore's role: the group's, or the one you picked.
local function Tanking()
	return Shy.ThreatRole ~= nil and Shy.ThreatRole() == "tank"
end
B.Tanking = Tanking

-- Thorns matters most on a tank, but anyone may ask. A druid casts it on tanks, and on themselves when tanking.
local function Thorny(unit, class)
	if unit == "player" then return class ~= "DRUID" or Tanking() end
	return Tank(unit)
end

B.LIST = {
	{ key = "fortitude", say = "Stamina", class = "PRIEST", level = 1, spells = { 1243, 21562 } },   -- Power Word: Fortitude, Prayer of
	{ key = "markOfTheWild", say = "Mark of the Wild", short = "Mark", class = "DRUID", level = 1, spells = { 1126, 21849 } },         -- Mark of the Wild, Gift of the Wild
	{ key = "intellect", say = "Intellect", chat = "int", class = "MAGE", level = 1, spells = { 1459, 23028 }, only = Mana },   -- Arcane Intellect, Brilliance
	{ key = "spirit", say = "Spirit", class = "PRIEST", level = 30, spells = { 14752, 27681 }, only = Mana },   -- Divine Spirit
	{ key = "blessing", class = "PALADIN", level = 4, blessing = true },
	{ key = "thorns", say = "Thorns", class = "DRUID", level = 6, spells = { 467 }, only = Thorny, tank = true },
	{ key = "water", say = "water", class = "MAGE", level = 4, item = true, fare = "drink", only = Mana,
		spells = { 5504 } },                                                                                 -- Conjure Water
	{ key = "food", say = "food", class = "MAGE", level = 6, item = true, fare = "food", spells = { 587 } },      -- Conjure Food
	{ key = "healthstone", say = "a healthstone", class = "WARLOCK", level = 10, item = true, makes = "Healthstone",
		spells = { 6201 } },                                                                                 -- Create Healthstone
	-- Self buffs are inserted here from Data/Upkeep.lua, before the first `ask` entry.
	{ key = "unendingBreath", say = "Unending Breath", class = "WARLOCK", level = 16, ask = true, water = true, spells = { 5697 }, also = { 131 } },   -- Unending Breath
	{ key = "waterBreathing", say = "Water Breathing", class = "SHAMAN", level = 22, ask = true, water = true, spells = { 131 }, also = { 5697 } },    -- Water Breathing
	{ key = "waterWalking", say = "Water Walking", class = "SHAMAN", level = 28, ask = true, spells = { 546 }, also = { 1706 } },                  -- Water Walking
	{ key = "detectInvisibility", say = "Detect Invisibility", class = "WARLOCK", level = 26, ask = true, spells = { 132 } },                                 -- Detect Invisibility
	{ key = "fearWard", say = "Fear Ward", class = "PRIEST", level = 20, ask = true, spells = { 6346 }, only = Tank },                      -- Fear Ward
}

-- Self buffs. These fields only say how each is wanted. brief: too short to ever count as running out (a seal).
-- leads: how many of its spells a click may recast after you wore it last.
local OWN = {
	righteousFury = { only = Tank },
	paladinAura = { prefer = "auras" },
}
do
	local at = 1
	while B.LIST[at] and not B.LIST[at].ask do at = at + 1 end
	for n, own in ipairs(ns.Upkeep and ns.Upkeep.own or {}) do
		local buff = { key = own.key, class = own.class, self = true, spells = own.spells, shared = own.shared,
			brief = own.brief, leads = own.leads }
		for field, value in pairs(OWN[own.key] or {}) do buff[field] = value end
		table.insert(B.LIST, at + n - 1, buff)
	end
end

local BLESSING
for _, buff in ipairs(B.LIST) do
	if buff.blessing then BLESSING = buff end
end
B.BLESSING = BLESSING

B.BLESSINGS = {
	might = { say = "Might", level = 4, spells = { 19740, 25782 } },      -- Blessing of Might, Greater
	wisdom = { say = "Wisdom", level = 14, spells = { 19742, 25894 } },    -- Blessing of Wisdom, Greater
	kings = { say = "Kings", level = 20, spells = { 20217, 25898 } },   -- Blessing of Kings, Greater
}
local KINDS = { "might", "wisdom", "kings" }

-- Keyed by the role the group assigned, else by class.
local SUITS = {
	TANK = { "kings", "might", "wisdom" },
	HEALER = { "wisdom", "kings", "might" },
	WARRIOR = { "might", "kings" },
	ROGUE = { "might", "kings" },
	HUNTER = { "might", "kings", "wisdom" },
	MAGE = { "wisdom", "kings" },
	WARLOCK = { "wisdom", "kings" },
	PRIEST = { "wisdom", "kings" },
	DRUID = { "wisdom", "kings", "might" },
	SHAMAN = { "wisdom", "kings", "might" },
	PALADIN = { "wisdom", "kings", "might" },
	MELEE = { "kings", "might", "wisdom" },   -- melee hybrids: Retribution, Feral, Enhancement
}

-- Your current talent tab as ShyCore reads it (for a paladin: Holy 1, Protection 2, Retribution 3).
-- nil until it can tell.
local function Tab()
	local build = Shy.Build and Shy.Build.Played and Shy.Build.Played()
	return build and build.tab or nil
end

-- The talent tab of each hybrid class's melee build.
local MELEE = { PALADIN = 3, DRUID = 2, SHAMAN = 2 }

-- Best first, per build. The rest follow for when another paladin's aura is on you.
local AURAS = {
	[1] = { 19746, 465, 7294, 20218, 19876, 19888, 19891 },
	[2] = { 465, 7294, 19746, 20218, 19876, 19888, 19891 },
	[3] = { 20218, 7294, 465, 19746, 19876, 19888, 19891 },
}

local function Secret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

local names = {}
function B.Name(id)
	local name = names[id]
	if name == nil then
		name = C_Spell.GetSpellName(id)
		if not Secret(name) and name then names[id] = name end
	end
	return name
end

local function Class(unit)
	local _, class = UnitClass(unit)
	if Secret(class) then return nil end
	return class
end

local function Level(unit)
	local level = UnitLevel(unit)
	if Secret(level) or not level then return 0 end
	return level
end

-- Returns { r, g, b } or nil. The table is kept because the glow keys on it; a new one restarts the animation.
local glow
function B.Glow()
	if glow then return glow end
	local _, class = UnitClass("player")
	local color = Shy.ClassColor(class)
	if not color then return nil end
	glow = { color:GetRGB() }
	return glow
end

-- Once a higher rank is learned the game reports the first rank as unknown, so the spellbook is checked by name.
local known = {}
local function Knows(id)
	local got = known[id]
	if got == nil then
		got = C_SpellBook.IsSpellKnownOrInSpellBook(id) and true or false
		if not got then
			local name = B.Name(id)
			got = name ~= nil and C_SpellBook.FindSpellBookSlotForSpell(name) ~= nil
		end
		known[id] = got
	end
	return got
end
Shy:On("SHY_SPELLS", function() wipe(known) end)
B.Knows = Knows

-- Unit tokens, you first. Others are also indexed by class, so finding a giver scans a few, not forty.
local units, stale = {}, true
local byClass = {}   -- class -> unit tokens of the others
local NONE = {}
local function Read()
	stale = false
	wipe(units)
	for _, list in pairs(byClass) do wipe(list) end
	units[1] = "player"
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local unit = "raid" .. i
			local me = UnitIsUnit(unit, "player")   -- can be secret in a dungeon or raid
			if Secret(me) or not me then units[#units + 1] = unit end
		end
	else
		for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
	end
	for i = 2, #units do
		local class = Class(units[i])
		if class then
			byClass[class] = byClass[class] or {}
			table.insert(byClass[class], units[i])
		end
	end
end

function B.Units()
	if stale then Read() end
	return units
end

-- The others of a class in your group, not counting you.
function B.Of(class)
	if stale then Read() end
	return byClass[class] or NONE
end

function B.Open(unit)
	if not (UnitExists(unit) and UnitIsPlayer(unit)) then return false end
	local friend, dead, on = UnitIsFriend("player", unit), UnitIsDeadOrGhost(unit), UnitIsConnected(unit)
	if Secret(friend, dead, on) then return false end
	return friend and on and not dead
end

function B.Stale()
	stale = true
end

-- Returns the aura, true for one that can't be read (secret), or nil.
local function Find(unit, name)
	if not name then return nil end
	local aura = C_UnitAuras.GetAuraDataBySpellName(unit, name, "HELPFUL")
	if issecretvalue(aura) then return true end
	return aura
end

-- Returns seconds left, or nil if it never expires or can't be read.
local function Left(aura)
	if type(aura) ~= "table" then return nil end
	local ends = aura.expirationTime
	if Secret(ends) or not ends or ends <= 0 then return nil end
	return ends - GetTime()
end

local function Mine(aura)
	if type(aura) ~= "table" then return false end
	local from = aura.sourceUnit
	return not Secret(from) and from == "player"
end

-- When the next worn buff starts running out (GetTime), so it's read again then.
local soonest
function B.Soonest() return soonest end
function B.ResetSoonest() soonest = nil end
local function Watch(left)
	if not left or left <= LOW then return end
	local at = GetTime() + left - LOW
	if not soonest or at < soonest then soonest = at end
end

-- own: only ones you cast. Returns worn, running out, and whether a "no" can be trusted.
local function Wears(unit, spells, own)
	local open = true
	for _, id in ipairs(spells) do
		local aura = Find(unit, B.Name(id))
		-- An aura that can't be read counts as yours.
		if aura and (not own or aura == true or Mine(aura)) then
			local left = Left(aura)
			Watch(left)
			return true, left ~= nil and left <= LOW, true, id
		end
		if C_Secrets.ShouldSpellAuraBeSecret(id) then open = false end
	end
	return false, false, open
end

-- out: kind -> true, or "mine" for yours. Returns how many, and whether any is running out.
-- sources: filled with the casters' GUIDs.
local function Blessings(unit, out, sources)
	wipe(out)
	if sources then wipe(sources) end
	local count, low = 0, false
	for _, kind in ipairs(KINDS) do
		for _, id in ipairs(B.BLESSINGS[kind].spells) do
			local aura = Find(unit, B.Name(id))
			if aura then
				count = count + 1
				out[kind] = Mine(aura) and "mine" or true
				local from = sources and type(aura) == "table" and aura.sourceUnit
				if from and not Secret(from) then
					local guid = UnitGUID(from)
					if guid and not Secret(guid) then sources[guid] = true end
				end
				local left = Left(aura)
				Watch(left)
				if left and left <= LOW then low = true end
				break
			end
		end
	end
	return count, low
end

-- Whether this unit could cast the buff: right class and level, and reachable.
function B.Can(unit, buff)
	return Class(unit) == buff.class and Level(unit) >= (buff.level or 1) and B.Open(unit)
end

-- Your target when it's a friendly player outside your group, so you can ask them too.
function B.Outside()
	if not (UnitExists("target") and UnitIsPlayer("target")) then return nil end
	local inParty, inRaid = UnitInParty("target"), UnitInRaid("target")
	if Secret(inParty, inRaid) or inParty or inRaid then return nil end
	local me = UnitIsUnit("target", "player")
	if Secret(me) or me then return nil end
	return B.Open("target") and "target" or nil
end

-- Someone can buff you while in sight (about a hundred yards), or briefly out of sight in the same zone.
-- Going home, changing zone or entering a dungeon counts as gone at once.
local GRACE = 15   -- seconds out of sight before they count as gone
local seen = {}    -- GUID -> when last in sight
function B.Reach(unit)
	local guid = UnitGUID(unit)
	if Secret(guid) or not guid then return false end
	local visible = UnitIsVisible(unit)
	if Secret(visible) then return true end
	local now = GetTime()
	if visible then
		seen[guid] = now
		return true
	end
	-- The game only reports the zone of group members.
	local grouped = unit:find("^party") or unit:find("^raid")
	if grouped then
		local here, there = C_Map.GetBestMapForUnit("player"), C_Map.GetBestMapForUnit(unit)
		if Secret(here, there) or not there or here ~= there then return false end
	end
	local at = seen[guid]
	return at ~= nil and now - at < GRACE
end

-- Friendly players near you outside your group, through nameplates. Only works while friendly nameplates are on,
-- since the game names no one else. Each class holds a reused array (`nearOf[class]`) and live count (`nearN[class]`)
-- so recounting never wipes or reallocates hash tables.
local nearOf, nearN, nearClass = {}, {}, {}
local had = {}   -- class -> whether any were near at the last read
-- The nameplate units that are up, in no order. knownAt: unit -> its index. seeded: they've been read once in full.
local knownUnits, knownAt, knownN, seeded = {}, {}, 0, false

-- A nameplate came up, or went (`gone`).
function B.Note(unit, gone)
	if type(unit) ~= "string" then return end
	local at = knownAt[unit]
	if gone then
		if not at then return end
		local last = knownUnits[knownN]
		knownUnits[at], knownAt[last] = last, at
		knownUnits[knownN], knownAt[unit] = nil, nil
		knownN = knownN - 1
	elseif not at then
		knownN = knownN + 1
		knownUnits[knownN], knownAt[unit] = unit, knownN
	end
end

function B.Tracked(unit)
	return unit ~= nil and nearClass[unit] ~= nil and nearClass[unit] ~= false
end

local function RecordPlate(plate)
	local unit = not plate:IsForbidden() and plate.unitToken
	if not unit then return end
	local player, friend = UnitIsPlayer(unit), UnitIsFriend("player", unit)
	local class = not Secret(player, friend) and player and friend and Class(unit)
	if not class then return end
	local list = nearOf[class]
	if not list then
		list = {}
		nearOf[class] = list
	end
	local n = (nearN[class] or 0) + 1
	nearN[class] = n
	list[n] = unit
	nearClass[unit] = class
end

-- Returns whether a class came or went.
function B.Recount()
	for class, n in pairs(nearN) do
		had[class] = n > 0
		nearN[class] = 0
	end
	for unit in pairs(nearClass) do nearClass[unit] = false end
	-- Use GetNamePlateForUnit over the units that are up once seeded to avoid GetNamePlates()'s per-call table allocation.
	if C_NamePlate and C_NamePlate.GetNamePlateForUnit and seeded and knownN > 0 then
		for i = 1, knownN do
			local plate = C_NamePlate.GetNamePlateForUnit(knownUnits[i])
			if plate then RecordPlate(plate) end
		end
	elseif C_NamePlate and C_NamePlate.GetNamePlates then
		local list = C_NamePlate.GetNamePlates()
		for i = 1, #list do
			local plate = list[i]
			if plate and not plate:IsForbidden() and plate.unitToken then B.Note(plate.unitToken) end
			if plate then RecordPlate(plate) end
		end
		seeded = true
	end
	for class, n in pairs(nearN) do
		if (n > 0) ~= (had[class] == true) then return true end
	end
	return false
end

function B.Forget()
	for class in pairs(nearN) do nearN[class] = 0 end
	for unit in pairs(nearClass) do nearClass[unit] = false end
	wipe(knownUnits)
	wipe(knownAt)
	knownN, seeded = 0, false
end

local function Stranger(unit)
	local inParty, inRaid = UnitInParty(unit), UnitInRaid(unit)
	if Secret(inParty, inRaid) or inParty or inRaid then return false end
	return B.Open(unit)
end

-- Returns a new list, which is fine since it's only built on a click.
function B.Near(class)
	local out = {}
	if ns.T.db.askNear == false then return out end
	local list, n = nearOf[class], nearN[class] or 0
	for i = 1, n do
		local unit = list[i]
		if Stranger(unit) then out[#out + 1] = unit end
	end
	return out
end

-- A group member of the right class and level, or for you, your target or anyone nearby who can reach you.
local function Given(buff, unit)
	local mine = unit == "player"
	local kind = mine and buff.blessing and (B.AskKind() or "might") or nil
	local function Good(other) return not mine or B.Worth(other, buff, unit, kind) end
	for _, other in ipairs(B.Of(buff.class)) do
		if B.Can(other, buff) and (not mine or B.Reach(other)) and Good(other) then return true end
	end
	if not mine then return false end
	local outside = B.Outside()
	if outside and B.Can(outside, buff) and B.Reach(outside) and Good(outside) then return true end
	if ns.T.db.askNear ~= false then
		local list, n = nearOf[buff.class], nearN[buff.class] or 0
		for i = 1, n do
			local other = list[i]
			if Stranger(other) and B.Can(other, buff) and Good(other) then return true end
		end
	end
	return false
end

-- Your target, when it's a friendly player other than you, in your group or not.
function B.Aimed()
	if not (UnitExists("target") and UnitIsPlayer("target")) then return nil end
	local me = UnitIsUnit("target", "player")
	if Secret(me) or me then return nil end
	return B.Open("target") and "target" or nil
end

-- Returns the giver's full name (nil when it can't be told) and whether the buff is on you at all.
function B.GiverOf(buff)
	local function Of(spells)
		for _, id in ipairs(spells or NONE) do
			local aura = Find("player", B.Name(id))
			if aura then
				local from = type(aura) == "table" and aura.sourceUnit
				if not from or Secret(from) then return nil, true end
				return B.FullName(from), true
			end
		end
		return nil, false
	end
	local name, worn = Of(buff.spells)
	if worn then return name, worn end
	return Of(buff.also)
end

-- By the kinds picked in settings. Lasting buffs always are.
function B.Asking(buff)
	local db = ns.T.db
	if buff.blessing then return db.askBlessings ~= false end
	if buff.ask then return db.askNowThen ~= false end
	if buff.fare then return db.askFare ~= false end
	if buff.item then return db.askStones ~= false end
	return true
end

-- Whether a unit wears the buff, or something that does the same job.
function B.Worn(unit, buff)
	if Wears(unit, buff.spells) then return true end
	return buff.also ~= nil and (Wears(unit, buff.also))
end

-- Whether `giver` already has one of their blessings on `unit`.
local sources = {}
local function Gave(giver, given)
	local guid = UnitGUID(giver)
	if Secret(guid) or not guid then return false end
	return given[guid] == true
end

function B.BlessedBy(unit, giver)
	Blessings(unit, {}, sources)
	return Gave(giver, sources)
end

-- Returns a set of GUIDs for B.Gave, read once for many checks.
function B.Blessers(unit)
	local out = {}
	Blessings(unit, {}, out)
	return out
end
B.Gave = Gave

-- Paladins nearby who could still bless a unit, with none of theirs on it yet. You count for others but not for
-- yourself, because your own blessing on you is the row you cast from.
local function Unblessed(unit)
	local n = 0
	local mine = unit == "player"
	local kind = mine and (B.AskKind() or "might") or nil
	local function Try(who)
		if Class(who) == "PALADIN" and Level(who) >= B.BLESSINGS.might.level and B.Open(who) and not Gave(who, sources)
			and (not mine or (B.Reach(who) and B.Worth(who, BLESSING, unit, kind))) then
			n = n + 1
		end
	end
	if not mine then Try("player") end
	for _, other in ipairs(B.Of("PALADIN")) do Try(other) end
	if not mine then return n end
	local outside = B.Outside()
	if outside then Try(outside) end
	if ns.T.db.askNear ~= false then
		local list, n = nearOf.PALADIN, nearN.PALADIN or 0
		for i = 1, n do
			local other = list[i]
			if Stranger(other) then Try(other) end
		end
	end
	return n
end

function B.Yours(buff)
	local _, mine = UnitClass("player")
	if Secret(mine) or mine ~= buff.class then return false end
	if buff.blessing then
		for _, kind in ipairs(KINDS) do
			if Knows(B.BLESSINGS[kind].spells[1]) then return true end
		end
		return false
	end
	for _, id in ipairs(buff.spells) do
		if Knows(id) then return true end
	end
	return false
end

-- Saved per character: assign[buff][CLASS] = "on", "off", or a blessing kind. Nothing saved means Auto.
-- One person can be overridden with assign[buff]["@First Surname"].
B.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function Book(make)
	local db = ns.T.db
	local me = B.FullName("player")
	if not me then return nil end
	if make then
		db.assign = db.assign or {}
		db.assign[me] = db.assign[me] or {}
	end
	return db.assign and db.assign[me]
end

function B.Assigned(buff, who)
	local book = Book()
	local mine = book and who and book[buff.key]
	return mine and mine[who] or nil
end

-- who: a class, or "@" plus a player's name. A nil value resets it to Auto.
function B.Assign(buff, class, value)
	local book = Book(true)
	if not book then return end
	book[buff.key] = book[buff.key] or {}
	book[buff.key][class] = value
	if not next(book[buff.key]) then book[buff.key] = nil end
	Shy:Fire("SHY_BUFFS_ASSIGN", buff.key, class)
end

-- The player's setting, else their class's.
function B.For(buff, unit)
	local name = B.FullName(unit)
	return name and B.Assigned(buff, "@" .. name) or B.Assigned(buff, Class(unit))
end

-- By your setting or by what suits them.
function B.Goes(buff, class)
	local set = B.Assigned(buff, class)
	if set == "off" then return false end
	if set then return true end
	return not buff.only or buff.only(nil, class) ~= false
end

-- Too low for even the first rank (Divine Spirit, learned at 30, only goes on 20 and up).
-- An unreadable level is no reason to leave a buff out.
local function TooLow(buff, unit)
	if buff.item or buff.blessing or not unit then return false end
	local list = ns.Ranks and ns.Ranks[buff.spells[1]]
	local level = Level(unit)
	return list ~= nil and level > 0 and list[2] > level + TAKES
end

local function Wants(buff, unit)
	if TooLow(buff, unit) then return false end
	return not buff.only or buff.only(unit, Class(unit))
end
B.Wants = Wants

-- Best first, by the group's assigned role. For you, your build too. Falls back to class.
local function Usual(unit)
	local role = Role(unit)
	if SUITS[role or ""] then return SUITS[role] end
	local class = Class(unit)
	if unit == "player" and Shy.Role then
		local own = Shy.Role()
		if own == "tank" then return SUITS.TANK end
		if own == "healer" then return SUITS.HEALER end
		if class and MELEE[class] and Tab() == MELEE[class] then return SUITS.MELEE end
	end
	return SUITS[class or ""] or KINDS
end

-- What they asked for comes first (Wish.lua). For you: the one you picked, then the usual order.
local picked = {}
function Suits(unit)
	local said = ns.Wish and ns.Wish.Of(unit)
	if said then return said end
	local usual = Usual(unit)
	local pick = unit == "player" and ns.T.db.wish
	if not (pick and B.BLESSINGS[pick]) or usual[1] == pick then return usual end
	picked[pick] = picked[pick] or {}
	local list = picked[pick][usual]
	if not list then
		list = { pick }
		for _, kind in ipairs(usual) do
			if kind ~= pick then list[#list + 1] = kind end
		end
		picked[pick][usual] = list
	end
	return list
end
B.Suits, B.Usual = Suits, Usual

-- The best-suited blessing still free on a unit. yours: only ones you know, else any (for another paladin).
local worn = {}
local function SuitedOf(unit, yours)
	local list = Suits(unit)
	for _, kind in ipairs(list) do
		local b = B.BLESSINGS[kind]
		if not worn[kind] then
			if not yours or Knows(b.spells[1]) then return kind end
		end
	end
end

function B.Suited(unit, yours)
	Blessings(unit, worn)
	return SuitedOf(unit, yours)
end

-- The first that suits you among those you know. One paladin gives one, so the rest are left for others.
function B.OwnKind()
	if not B.Yours(BLESSING) then return nil end
	for _, kind in ipairs(Suits("player")) do
		if Knows(B.BLESSINGS[kind].spells[1]) then return kind end
	end
	return nil
end

-- One that suits you and isn't on you, never the one you cast on yourself. Ones you can't cast come first.
function B.AskKind()
	local list = Suits("player")
	local own = B.OwnKind()
	Blessings("player", worn)
	local fallback
	for _, kind in ipairs(list) do
		if not worn[kind] and kind ~= own then
			if not Knows(B.BLESSINGS[kind].spells[1]) then return kind end
			fallback = fallback or kind
		end
	end
	return fallback
end

-- The blessing that suits them, else the first rank you know.
function B.Spell(buff, unit)
	if buff.blessing then
		local kind = B.Suited(unit, true)
		return kind and B.Name(B.BLESSINGS[kind].spells[1])
	end
	local first, firstId
	local ids = buff.prefer == "auras" and AURAS[Tab() or 0] or buff.spells
	-- Of spells that replace each other, the one you wore last.
	local last = buff.self and not buff.prefer and ns.T.db.wore[buff.key]
	if last and Knows(last) and not Find(unit, B.Name(last)) then return B.Name(last), last end
	for _, id in ipairs(ids) do
		if Knows(id) then
			local name = B.Name(id)
			if not buff.self or not Find(unit, name) then return name, id end
			first, firstId = first or name, firstId or id
		end
	end
	return first, firstId
end

-- Returns the ID of the group version of `spell` if you know it (Prayer of Fortitude, a greater blessing), or nil.
function B.Grouped(buff, spell)
	if buff.blessing then
		for _, kind in ipairs(KINDS) do
			local b = B.BLESSINGS[kind]
			if B.Name(b.spells[1]) == spell then return Knows(b.spells[2]) and b.spells[2] or nil end
		end
		return nil
	end
	local id = buff.spells[2]
	return id and Knows(id) and id or nil
end

-- The spell whose icon shows a buff on a unit.
function B.Picture(buff, unit)
	if buff.blessing then
		local kind
		if unit == "player" then kind = B.AskKind() end
		kind = kind or B.Suited(unit, B.Yours(buff)) or B.Suited(unit) or "might"
		return B.BLESSINGS[kind].spells[1]
	end
	if buff.self then
		local _, id = B.Spell(buff, unit)
		if id then return id end
	end
	return buff.spells[1]
end

-- A better aura or blessing of yours for your build than the one you wear. Never one already on you from anyone.
-- Returns its name, its ID and the name of yours it replaces, or nil.
function B.Better(buff)
	if buff.prefer == "auras" then
		local order = AURAS[Tab() or 0]
		if not order then return nil end
		local at, yours
		for i, id in ipairs(order) do
			local aura = Find("player", B.Name(id))
			if type(aura) == "table" and Mine(aura) then
				at, yours = i, B.Name(id)
				break
			end
		end
		for i = 1, (at or 1) - 1 do
			local id = order[i]
			if Knows(id) and not Find("player", B.Name(id)) then return B.Name(id), id, yours end
		end
		return nil
	end
	if not buff.blessing then return nil end
	Blessings("player", worn)
	local mine
	for kind, how in pairs(worn) do
		if how == "mine" then mine = kind end
	end
	if not mine then return nil end
	for _, kind in ipairs(Suits("player")) do
		if kind == mine then return nil end
		local first = B.BLESSINGS[kind].spells[1]
		if Knows(first) and not worn[kind] then return B.Name(first), first, B.Name(B.BLESSINGS[mine].spells[1]) end
	end
	return nil
end

-- Your own buffs count too, since you could cast them. Returns lacks, sure (a "no" to trust) and running out.
function B.Lacks(unit, buff)
	if buff.item then
		-- Items: only for you, while someone who could make it is nearby and your bags hold none good for you.
		if unit ~= "player" or not Wants(buff, unit) or B.Yours(buff) or not Given(buff, unit) then return false, true end
		return not B.Has(buff), true, false
	end
	if buff.ask then
		-- Situational: only for you, while your target can cast it, or (breathing) under water with someone who can.
		if unit ~= "player" or not Wants(buff, unit) then return false, true end
		local aimed = B.Aimed()
		local can = (aimed and B.Can(aimed, buff) and B.Reach(aimed) and B.Worth(aimed, buff, unit))
			or (buff.water and IsSubmerged() and Given(buff, unit))
		if not can then return false, true end
		return not B.Worn(unit, buff), true, false
	end
	if buff.self then
		if unit ~= "player" or not B.Yours(buff) or not Wants(buff, unit) then return false, true end
		local on, low, sure, id = Wears(unit, buff.spells, not buff.shared)
		if buff.brief then low = false end
		-- Remember which of several you wore, so a click casts that one next time.
		if id and buff.spells[2] and not buff.prefer then
			for index = 1, buff.leads or #buff.spells do
				if buff.spells[index] == id then ns.T.db.wore[buff.key] = id end
			end
		end
		-- Yours is on, but another suits your build better, so it's a switch.
		if on and not low and buff.prefer and B.Better(buff) then return true, true, false end
		return (not on) or low, sure, low
	end
	if unit == "player" and buff.blessing and B.Yours(buff) and B.Better(buff) then return true, true, false end
	if not Wants(buff, unit) then return false, true end
	if not (B.Yours(buff) or Given(buff, unit)) then return false, true end
	if buff.blessing then
		local count, low = Blessings(unit, worn, sources)
		if low then return true, true, true end
		if count >= #KINDS or Unblessed(unit) == 0 then return false, true end
		if unit == "player" then return B.AskKind() ~= nil, true, false end
		-- Only if a suitable one is left: Might does nothing for a priest.
		return SuitedOf(unit) ~= nil, true, false
	end
	local on, low, sure = Wears(unit, buff.spells)
	return (not on) or low, sure, low
end

-- Friendly nameplates. The game names players outside your group only through them (B.Recount).
local PLATES = "nameplateShowFriendlyPlayers"
B.PLATES = PLATES

function B.PlatesOff()
	return C_CVar.GetCVar(PLATES) ~= "1"
end

-- Whether turning the plates on could find you someone: you ask people near you, their plates are off, you're
-- out in the world, and you lack a buff nobody in reach can give. The cheap checks go first.
function B.Unseen()
	if ns.T.db.askNear == false or not B.PlatesOff() or IsInInstance() then return false end
	for _, buff in ipairs(B.LIST) do
		if not (buff.self or buff.ask) and B.Asking(buff) and not B.Yours(buff) and Wants(buff, "player")
			and not Given(buff, "player") then
			if buff.item then
				if not B.Has(buff) then return true end
			elseif buff.blessing then
				if Blessings("player", worn) == 0 then return true end
			elseif not Wears("player", buff.spells) then
				return true
			end
		end
	end
	return false
end

-- Turns the plates on through the game settings row setup uses, so both read the same. With ShyPlates drawing
-- them, a friend shows as a name unless you picked bars yourself. Returns whether the plates are on now.
function B.ShowPlates()
	local S = Shy.Settings
	if not (S and S.Change("Game", "friendPlates", true)) and not InCombatLockdown() then
		C_CVar.SetCVar(PLATES, "1")
	end
	local plates = Shy.addons.Plates
	local m = S and plates and plates.IsOn and plates:IsOn() and S.Entry("Plates", "friendPlayers")
	if m and not S.Changed(m) then S.Change("Plates", "friendPlayers", "name") end
	return not B.PlatesOff()
end

-- Missing or running out. For a blessing: none of yours on them. Returns needs and the spell to cast.
function B.NeedsYours(unit, buff)
	if buff.self or buff.ask or buff.item then return false end
	local set = B.For(buff, unit)
	if set == "off" or TooLow(buff, unit) or (set == nil and not Wants(buff, unit)) then return false end
	if buff.blessing and set and B.BLESSINGS[set] then
		-- If another paladin's blessing of that kind is already on them, pick the next that suits them, so two paladins
		-- with the same plan never overwrite each other.
		local b = B.BLESSINGS[set]
		if not Knows(b.spells[1]) then return false end
		local aura = Find(unit, B.Name(b.spells[1])) or Find(unit, B.Name(b.spells[2]))
		local theirs = type(aura) == "table" and not Mine(aura)
		if not theirs then
			local left = Left(aura)
			if aura and not (left and left <= LOW) then return false end
			Watch(left)
			return true, B.Name(b.spells[1])
		end
	end
	if buff.blessing then
		Blessings(unit, worn)
		for _, kind in ipairs(KINDS) do
			if worn[kind] == "mine" then
				local aura = Find(unit, B.Name(B.BLESSINGS[kind].spells[1])) or Find(unit, B.Name(B.BLESSINGS[kind].spells[2]))
				local left = Left(aura)
				if not (left and left <= LOW) then return false end
				return true, B.Name(B.BLESSINGS[kind].spells[1])
			end
		end
		local spell = B.Spell(buff, unit)
		return spell ~= nil, spell
	end
	local on, low = Wears(unit, buff.spells)
	if on and not low then return false end
	return true, (B.Spell(buff, unit))
end

-- Appends what you could cast on `unit` to `out`: { buff, spell (name to cast), id (icon), kind (blessing kind),
-- fresh (not on them), left and length (seconds on the current one), mine (current one is yours), replaces (your
-- blessing it would replace) }. Only what's useful to them. Missing first, one blessing at most, then soonest out.
local function Offer(out, buff, id, aura, kind)
	local o = { buff = buff, id = id, spell = B.Name(id), kind = kind, fresh = aura == nil }
	if type(aura) == "table" then
		o.left = Left(aura)
		local length = aura.duration
		if not Secret(length) and length and length > 0 then o.length = length end
		o.mine = Mine(aura)
	end
	out[#out + 1] = o
	return o
end

local function Sooner(a, b)
	if a.fresh ~= b.fresh then return a.fresh end
	if a.fresh then return a.at < b.at end
	return (a.left or math.huge) < (b.left or math.huge)
end

function B.Offers(unit, out)
	wipe(out)
	if not B.Open(unit) then return out end
	for _, buff in ipairs(B.LIST) do
		if not (buff.self or buff.ask or buff.item) and B.Yours(buff) and Wants(buff, unit) then
			if buff.blessing then
				Blessings(unit, worn)
				local yours
				for kind, how in pairs(worn) do
					if how == "mine" then yours = kind end
				end
				local offered = false
				for _, kind in ipairs(Suits(unit)) do
					local spells = B.BLESSINGS[kind].spells
					if Knows(spells[1]) then
						local aura = Find(unit, B.Name(spells[1])) or Find(unit, B.Name(spells[2]))
						if aura then
							if aura ~= true then Offer(out, buff, spells[1], aura, kind) end
						elseif not offered then
							offered = true
							Offer(out, buff, spells[1], nil, kind).replaces = yours
						end
					end
				end
			else
				local _, id = B.Spell(buff, unit)
				if id then
					local aura
					for _, spell in ipairs(buff.spells) do aura = aura or Find(unit, B.Name(spell)) end
					if aura ~= true then Offer(out, buff, id, aura) end
				end
			end
		end
	end
	for i, o in ipairs(out) do o.at = i end
	table.sort(out, Sooner)
	return out
end

-- kind -> caster's first name.
function B.Others(class, out)
	wipe(out)
	for _, unit in ipairs(B.Of(class)) do
		if B.Open(unit) then
			for kind, b in pairs(B.BLESSINGS) do
				for _, id in ipairs(b.spells) do
					local aura = Find(unit, B.Name(id))
					local from = type(aura) == "table" and aura.sourceUnit
					if from and not Secret(from) and from ~= "player" then
						local name = UnitName(from)
						if not Secret(name) and name then out[kind] = name end
					end
				end
			end
		end
	end
	return out
end

-- The best rank you know that they can take: a rank only lands at most ten levels below it.
-- who: a unit, or a level. Returns the name while your top rank works, else that rank's ID, or nil if none do.
local ranks
local function Ranks(name)
	if not ranks then
		local built, whole = {}, true
		for first, list in pairs(ns.Ranks or {}) do
			local known = B.Name(first)
			if known then built[known] = list else whole = false end
		end
		-- Cached once the game has named every rank. Until then it's rebuilt on each call.
		if not whole then return built[name] end
		ranks = built
	end
	return ranks[name]
end

function B.Rank(spell, who)
	local list = type(spell) == "string" and Ranks(spell)
	if not list then return spell end
	local level = who
	if type(who) ~= "number" then
		level = UnitLevel(who)
		if Secret(level) or not level or level < 1 then return spell end
	end
	local top = true
	for i = #list - 1, 1, -2 do
		local id, at = list[i], list[i + 1]
		if C_SpellBook.IsSpellKnownOrInSpellBook(id) then
			if at <= level + TAKES then return top and spell or id end
			top = false
		end
	end
	return nil
end

-- How many ranks are learned by `level`. A spell with no known ranks counts as one.
local function RanksBy(first, level)
	local list = ns.Ranks and ns.Ranks[first]
	if not list then return 1 end
	local n = 0
	for i = 2, #list, 2 do
		if list[i] <= level then n = n + 1 end
	end
	return n
end

local function UsableBy(first, level)
	local list = ns.Makes and ns.Makes[first]
	if not list then return 1 end
	local n = 0
	for _, rank in ipairs(list) do
		if rank[1] <= level then n = n + 1 end
	end
	return n
end

-- Ranks short of your best a giver can be and still be worth asking: one while leveling, none at max level.
-- askRank: "close" (default), "best" (only your best) or "any".
local SHORT = 1
local function Short(unit)
	local rank = ns.T.db.askRank
	if rank == "any" then return math.huge end
	if rank == "best" then return 0 end
	return Level(unit) >= GetMaxPlayerLevel() and 0 or SHORT
end

-- By level: ten under for a spell, the item's use level for something conjured.
local function BestFor(buff, first, unit)
	if buff.item then return UsableBy(first, Level(unit)) end
	return RanksBy(first, Level(unit) + TAKES)
end

-- Whether their level's rank is close to the best `unit` can take. For a blessing, `kind` (else read), which they
-- must be high enough to know.
function B.Worth(giver, buff, unit, kind)
	local first
	if buff.blessing then
		kind = kind or B.AskKind() or "might"
		if Level(giver) < B.BLESSINGS[kind].level then return false end
		first = B.BLESSINGS[kind].spells[1]
	else
		first = buff.spells[1]
	end
	return RanksBy(first, Level(giver)) >= BestFor(buff, first, unit) - Short(unit)
end

-- kind -> { level -> true }. Read again whenever the bags change.
local held
function B.BagsChanged()
	held = nil
end
local function Held()
	if held then return held end
	held = { food = {}, drink = {} }
	local fare = ns.Fare
	if not fare then return held end
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not issecretvalue(id) then
				for kind, levels in pairs(held) do
					local level = fare[kind][id]
					if level then levels[level] = true end
				end
			end
		end
	end
	return held
end

-- The best rank you can use, or one short of it while leveling. For food and drink, anything of that level or above.
function B.Has(buff)
	local first = buff.spells[1]
	local list = ns.Makes and ns.Makes[first]
	if not list then return false end
	local level = Level("player")
	local best = UsableBy(first, level)
	if buff.fare then
		local need = list[math.max(1, best - Short("player"))][1]
		for at in pairs(Held()[buff.fare]) do
			if at >= need and at <= level then return true end
		end
		return false
	end
	for i = math.max(1, best - Short("player")), best do
		for k = 2, #list[i] do
			local count = C_Item.GetItemCount(list[i][k])
			if not issecretvalue(count) and count and count > 0 then return true end
		end
	end
	return false
end

-- Returns "First Surname", or nil while the game hides it.
function B.FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if Secret(name, surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

B.LOW = LOW
