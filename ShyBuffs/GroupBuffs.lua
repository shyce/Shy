-- Buffs one player casts on another, and the ones a class keeps on itself: who in your group lacks which, who
-- could give it, and whether you can. Everything comes from the game alone (classes, levels, auras), so it works
-- with players who don't run Shy. Auras can only be read out of a fight: in one, a buff counts as it last was.
--
-- A buff: the spells that give it (any of them counts as worn), the class that casts it and the level it comes
-- at. only(unit, class): who wants it; with no unit, by class alone (nil: it depends on the person).
-- self: kept on yourself, cast by you alone. It counts only when it's yours: another paladin's aura or another
-- hunter's aspect on you leaves yours still to run. shared: anyone's will do (one Trueshot Aura is enough).
-- The blessing is a paladin's: each paladin puts one of theirs on each friend, so a friend lacks one while
-- fewer are on them than paladins with you. Each friend is given the one that suits them best.
-- say: what players call it when they ask for it in chat.
-- item: something made and handed over (water, food, a healthstone): "worn" while your bags hold one of a rank
-- good for your level. makes: for one the game names no item for, the end of the items' names. fare: food or drink,
-- where anything you'd eat or drink of that level counts, bought or baked, not just what's conjured.
-- ask: one you only need now and then (breathing under water, walking on it). Never given unasked: it shows
-- while your target can cast it, and the breathing ones under water. also: spells that do the same job.
-- short: what players call it in a list of several ("Mark"). chat: what they call it in chat, always ("int").
-- tank: one that matters to a tank: offered to anyone, but the ask button asks for it only while you tank.

local ADDON, ns = ...

local B = {}
ns.GroupBuffs = B

local LOW = 60   -- seconds left at which a buff counts as running out
local TAKES = 10 -- a rank of a spell goes only on someone at most this many levels under the level it's learned at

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

-- Whether you tank: your role as ShyCore has it (the group's, or the one you picked).
local function Tanking()
	return Shy.ThreatRole ~= nil and Shy.ThreatRole() == "tank"
end
B.Tanking = Tanking

-- Thorns goes on a tank. You're offered it to ask for whatever you play: nice to have, and it matters when you tank.
-- A druid gives it to the tanks of the group (and to themselves when they tank).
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
	-- Made and handed over: asked for while your bags hold none good for your level.
	{ key = "water", say = "water", class = "MAGE", level = 4, item = true, fare = "drink", only = Mana,
		spells = { 5504 } },                                                                                 -- Conjure Water
	{ key = "food", say = "food", class = "MAGE", level = 6, item = true, fare = "food", spells = { 587 } },      -- Conjure Food
	{ key = "healthstone", say = "a healthstone", class = "WARLOCK", level = 10, item = true, makes = "Healthstone",
		spells = { 6201 } },                                                                                 -- Create Healthstone
	-- (Kept on yourself: they join here, from the game's data.)
	-- Asked for now and then.
	{ key = "unendingBreath", say = "Unending Breath", class = "WARLOCK", level = 16, ask = true, water = true, spells = { 5697 }, also = { 131 } },   -- Unending Breath
	{ key = "waterBreathing", say = "Water Breathing", class = "SHAMAN", level = 22, ask = true, water = true, spells = { 131 }, also = { 5697 } },    -- Water Breathing
	{ key = "waterWalking", say = "Water Walking", class = "SHAMAN", level = 28, ask = true, spells = { 546 }, also = { 1706 } },                  -- Water Walking
	{ key = "detectInvisibility", say = "Detect Invisibility", class = "WARLOCK", level = 26, ask = true, spells = { 132 } },                                 -- Detect Invisibility
	{ key = "fearWard", say = "Fear Ward", class = "PRIEST", level = 20, ask = true, spells = { 6346 }, only = Tank },                      -- Fear Ward
}

-- Kept on yourself: which spells, and which of them take each other's place, is the game's data (Data/Upkeep.lua).
-- How one is wanted is said here. brief: one too short to ever count as running out (a seal). leads: how many of
-- its spells may be the one a click casts after you wore it last.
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

local BLESSING   -- the list's blessing entry
for _, buff in ipairs(B.LIST) do
	if buff.blessing then BLESSING = buff end
end
B.BLESSING = BLESSING

-- The blessings, each with its greater one, and the level it comes at.
B.BLESSINGS = {
	might = { say = "Might", level = 4, spells = { 19740, 25782 } },      -- Blessing of Might, Greater
	wisdom = { say = "Wisdom", level = 14, spells = { 19742, 25894 } },    -- Blessing of Wisdom, Greater
	kings = { say = "Kings", level = 20, spells = { 20217, 25898 } },   -- Blessing of Kings, Greater
}
local KINDS = { "might", "wisdom", "kings" }

-- Which blessing suits whom, best first: by the role the group gave them, else by class.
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
	MELEE = { "kings", "might", "wisdom" },   -- a hybrid that fights in melee: Retribution, Feral, Enhancement
}

-- Your own build's tab (a paladin's Holy 1, Protection 2, Retribution 3), as ShyCore reads your talents; nil before
-- it can tell.
local function Tab()
	local build = Shy.Build and Shy.Build.Played and Shy.Build.Played()
	return build and build.tab or nil
end

-- The tab of the hybrids' builds that fight in melee.
local MELEE = { PALADIN = 3, DRUID = 2, SHAMAN = 2 }

-- The aura a paladin runs, best first, by the build: Holy keeps mana with Concentration, Protection wears Devotion,
-- Retribution its own (Sanctity when talented). The rest after, for when another paladin's is on you already.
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

-- A spell's name, asked of the game once it has one.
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

-- Your class's color: the glimmer on whatever you should cast now, in every row. -> { r, g, b } or nil
-- (One table, kept: the glimmer knows a color by it, so it isn't started again on every refresh.)
local glow
function B.Glow()
	if glow then return glow end
	local _, class = UnitClass("player")
	local color = not Secret(class) and class and C_ClassColor.GetClassColor(class)
	if not color then return nil end
	glow = { color:GetRGB() }
	return glow
end

-- Whether you know a spell at any rank. Once a higher rank is learned, the game says the first isn't known: its
-- name is looked for in your spellbook too. Kept until your spells change.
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

-- The units of your group, you first: party or raid tokens. The others are kept by class too, so a look for
-- who could give something reads a raid's few of that class, not all forty.
local units, stale = {}, true
local byClass = {}   -- class -> the others' units
local NONE = {}
local function Read()
	stale = false
	wipe(units)
	for _, list in pairs(byClass) do wipe(list) end
	units[1] = "player"
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local unit = "raid" .. i
			if not UnitIsUnit(unit, "player") then units[#units + 1] = unit end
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

-- The others of a class in your group (you aren't among them).
function B.Of(class)
	if stale then Read() end
	return byClass[class] or NONE
end

-- Someone a buff can go to now: there, a player, a friend, alive and online.
function B.Open(unit)
	if not (UnitExists(unit) and UnitIsPlayer(unit)) then return false end
	local friend, dead, on = UnitIsFriend("player", unit), UnitIsDeadOrGhost(unit), UnitIsConnected(unit)
	if Secret(friend, dead, on) then return false end
	return friend and on and not dead
end

-- The group was told anew: who is in it is read again.
function B.Stale()
	stale = true
end

-- One aura of that name from any caster. -> aura or true (one that can't be read), or nil.
local function Find(unit, name)
	if not name then return nil end
	local aura = C_UnitAuras.GetAuraDataBySpellName(unit, name, "HELPFUL")
	if issecretvalue(aura) then return true end
	return aura
end

-- Seconds left on an aura; nil for one that never runs out or can't be read.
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

-- When the next worn buff will start running out (GetTime), so it is read again then.
local soonest
function B.Soonest() return soonest end
function B.ResetSoonest() soonest = nil end
local function Watch(left)
	if not left or left <= LOW then return end
	local at = GetTime() + left - LOW
	if not soonest or at < soonest then soonest = at end
end

-- Whether any of the spells is on the unit (own: one you cast). -> worn, running out, whether a "no" can be trusted
local function Wears(unit, spells, own)
	local open = true
	for _, id in ipairs(spells) do
		local aura = Find(unit, B.Name(id))
		-- (One that can't be read counts as yours.)
		if aura and (not own or aura == true or Mine(aura)) then
			local left = Left(aura)
			Watch(left)
			return true, left ~= nil and left <= LOW, true, id
		end
		if C_Secrets.ShouldSpellAuraBeSecret(id) then open = false end
	end
	return false, false, open
end

-- The blessings on a unit: kind -> true (from you: "mine"); how many, and whether any of them runs out.
-- sources: filled with who gave them, by GUID (one from someone no longer near says nothing).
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

-- Whether this person could cast it: of its class and level, there, a friend, alive and online.
function B.Can(unit, buff)
	return Class(unit) == buff.class and Level(unit) >= (buff.level or 1) and B.Open(unit)
end

-- The friendly player you have targeted, when they aren't in your group: someone you could ask too.
function B.Outside()
	if not (UnitExists("target") and UnitIsPlayer("target")) then return nil end
	local inParty, inRaid = UnitInParty("target"), UnitInRaid("target")
	if Secret(inParty, inRaid) or inParty or inRaid then return nil end
	local me = UnitIsUnit("target", "player")
	if Secret(me) or me then return nil end
	return B.Open("target") and "target" or nil
end

-- Whether someone could come and buff you: in sight (the game draws people about a hundred yards out), or out
-- of it a moment in the same zone, as one who turned a corner. One who went home, to another zone or into a
-- dungeon is out at once.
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
	-- (The game knows the zone of those in your group alone.)
	local grouped = unit:find("^party") or unit:find("^raid")
	if grouped then
		local here, there = C_Map.GetBestMapForUnit("player"), C_Map.GetBestMapForUnit(unit)
		if Secret(here, there) or not there or here ~= there then return false end
	end
	local at = seen[guid]
	return at ~= nil and now - at < GRACE
end

-- Friendly players near you outside your group, as the game's nameplates find them (only while friendly players'
-- plates are on: the game names no one else). The game gives the nearest forty, so a plate is near enough to ask.
-- unit -> class, and class -> { unit = true }.
local near, nearOf = {}, {}

-- A plate came. -> true when the first of its class near you did (who can give you what changed)
function B.Spotted(unit)
	local was = B.Lost(unit)
	if not (UnitIsPlayer(unit) and UnitIsFriend("player", unit)) then return was end
	local class = Class(unit)
	if not class then return was end
	near[unit] = class
	nearOf[class] = nearOf[class] or {}
	local first = next(nearOf[class]) == nil
	nearOf[class][unit] = true
	return was or first
end

-- A plate went. -> true when it was the last of its class near you
function B.Lost(unit)
	local class = near[unit]
	if not class then return false end
	near[unit] = nil
	nearOf[class][unit] = nil
	return next(nearOf[class]) == nil
end

function B.Forget()
	wipe(near)
	for _, set in pairs(nearOf) do wipe(set) end
end

-- Someone near of a class you could ask: their plate is there, not in your group, a friend, alive, online.
local function Stranger(unit)
	local inParty, inRaid = UnitInParty(unit), UnitInRaid(unit)
	if Secret(inParty, inRaid) or inParty or inRaid then return false end
	return B.Open(unit)
end

-- The nameplate units near you of a class. -> list (made anew: asked on a click, not every frame)
function B.Near(class)
	local out = {}
	if ns.T.db.askNear == false then return out end
	for unit in pairs(nearOf[class] or NONE) do
		if Stranger(unit) then out[#out + 1] = unit end
	end
	return out
end

-- Whether someone could give it to `unit`: one of its class and level in the group, or (for you) your target or
-- anyone near you. For you they must be able to reach you.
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
	for other in pairs(ns.T.db.askNear ~= false and nearOf[buff.class] or NONE) do
		if Stranger(other) and B.Can(other, buff) and Good(other) then return true end
	end
	return false
end

-- Your target, when they're a friendly player other than you, in your group or not.
function B.Aimed()
	if not (UnitExists("target") and UnitIsPlayer("target")) then return nil end
	local me = UnitIsUnit("target", "player")
	if Secret(me) or me then return nil end
	return B.Open("target") and "target" or nil
end

-- Whether a unit wears it, or something that does the same job.
-- Who put a buff on you, by full name. -> name (nil when it can't be told), whether it's on you at all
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

-- Whether you want to be offered this one to ask for: the kinds you pick in settings. Lasting buffs always.
function B.Asking(buff)
	local db = ns.T.db
	if buff.blessing then return db.askBlessings ~= false end
	if buff.ask then return db.askNowThen ~= false end
	if buff.fare then return db.askFare ~= false end
	if buff.item then return db.askStones ~= false end
	return true
end

function B.Worn(unit, buff)
	if Wears(unit, buff.spells) then return true end
	return buff.also ~= nil and (Wears(unit, buff.also))
end

-- Each paladin puts one blessing on a person. Whether `giver` has one of theirs on `unit` already.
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

-- Who has a blessing on `unit`, read once for many questions: a set of GUIDs, for B.Gave.
function B.Blessers(unit)
	local out = {}
	Blessings(unit, {}, out)
	return out
end
B.Gave = Gave

-- How many paladins near could still bless a unit: in the group, and for you your target, with none of theirs
-- on them yet (`sources`, as Blessings read them). You count for others, not yourself: your own blessing on you
-- is the row you give from.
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
	for other in pairs(ns.T.db.askNear ~= false and nearOf.PALADIN or NONE) do
		if Stranger(other) then Try(other) end
	end
	return n
end

-- Whether you can cast it.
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

-- What you give each class, kept by character: assign[buff][CLASS] = "on", "off", or for the blessing one of its
-- kinds. Nothing kept: as suits them (Auto). One person can be given something else: assign[buff]["@First Surname"].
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

-- who: a class, or "@" and a person's name. value nil: back to Auto.
function B.Assign(buff, class, value)
	local book = Book(true)
	if not book then return end
	book[buff.key] = book[buff.key] or {}
	book[buff.key][class] = value
	if not next(book[buff.key]) then book[buff.key] = nil end
	Shy:Fire("SHY_BUFFS_ASSIGN", buff.key, class)
end

-- What you give this person: theirs, else their class's.
function B.For(buff, unit)
	local name = B.FullName(unit)
	return name and B.Assigned(buff, "@" .. name) or B.Assigned(buff, Class(unit))
end

-- Whether a buff goes to a class as you have it, or as suits them.
function B.Goes(buff, class)
	local set = B.Assigned(buff, class)
	if set == "off" then return false end
	if set then return true end
	return not buff.only or buff.only(nil, class) ~= false
end

-- Whether a unit is too low for even the first rank of a buff: Divine Spirit is learned at 30, so it goes only on
-- someone of 20 or more. (A level that can't be read is no reason to leave a buff out.)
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

-- The blessing that suits a unit best of those that could still go on: not on them, and one you know
-- (yours = true) or any (another paladin's).
-- Which blessings suit someone, best first: by the role the group gave them; for you, by your own build too (a
-- Retribution paladin wants Kings and Might, a Holy one Wisdom); else by class.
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

-- What they said they'd like comes first (Wish.lua). Yours: the one you picked, then the rest as usual.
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

-- The blessing you put on yourself, as a paladin: the first that suits you of those you know (Kings for a
-- Retribution paladin who has it). One paladin gives one, so the rest are for others to give.
function B.OwnKind()
	if not B.Yours(BLESSING) then return nil end
	for _, kind in ipairs(Suits("player")) do
		if Knows(B.BLESSINGS[kind].spells[1]) then return kind end
	end
	return nil
end

-- The blessing you'd ask another paladin for: one that suits you and isn't on you, never the one you give
-- yourself, one you can't give at all first.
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

-- The spell to cast for a buff on a unit: the blessing that suits them, else the first you know.
function B.Spell(buff, unit)
	if buff.blessing then
		local kind = B.Suited(unit, true)
		return kind and B.Name(B.BLESSINGS[kind].spells[1])
	end
	local first, firstId
	local ids = buff.prefer == "auras" and AURAS[Tab() or 0] or buff.spells
	-- (Of several that take each other's place, the one you wore last.)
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

-- The group version of what `spell` is (Prayer of Fortitude for Power Word: Fortitude, a greater blessing for a
-- blessing), if you know it. -> its spell ID, or nil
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

-- The spell a buff is shown by on a unit.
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

-- A better one for your build than your own on you: an aura or blessing of yours that another you know would beat
-- (Retribution Aura over Concentration on a Retribution paladin, Might over Wisdom). Never one already on you from
-- anyone. -> its name, its ID, the name of yours it replaces; or nil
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

-- Whether a unit lacks a buff that someone with you could give. -> lacks, sure (a "no" that can be trusted),
-- running out. Yours count too: you could give it.
function B.Lacks(unit, buff)
	if buff.item then
		-- Yours alone, while someone who could make it is near and your bags hold none good for you.
		if unit ~= "player" or not Wants(buff, unit) or B.Yours(buff) or not Given(buff, unit) then return false, true end
		return not B.Has(buff), true, false
	end
	if buff.ask then
		-- Yours: only while your target can cast it, or (breathing) under water with someone who can.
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
		-- (Which of several you chose: a click gives you that one next time.)
		if id and buff.spells[2] and not buff.prefer then
			for index = 1, buff.leads or #buff.spells do
				if buff.spells[index] == id then ns.T.db.wore[buff.key] = id end
			end
		end
		-- (Yours is on, but another suits your build better: a switch.)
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
		-- (Only if one that suits them is left: Might is no use to a priest.)
		return SuitedOf(unit) ~= nil, true, false
	end
	local on, low, sure = Wears(unit, buff.spells)
	return (not on) or low, sure, low
end

-- Whether a unit needs your buff: not on them, or running out. For a blessing: none of yours on them.
-- -> needs, the spell to cast
function B.NeedsYours(unit, buff)
	if buff.self or buff.ask or buff.item then return false end
	local set = B.For(buff, unit)
	if set == "off" or TooLow(buff, unit) or (set == nil and not Wants(buff, unit)) then return false end
	if buff.blessing and set and B.BLESSINGS[set] then
		-- Yours to give this class. Another paladin's of that kind already on them: what suits them of the rest, so
		-- two paladins with the same plan never cast over each other.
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

-- What you could put on `unit` from your own spells, into `out`: each { buff, spell (the name to cast), id (its
-- picture), kind (a blessing's), fresh (not on them), left and length (seconds: the one on them now), mine (that one
-- is yours), replaces (the blessing of yours on them this one would take the place of) }. Only what's of use to them:
-- no Intellect for a warrior, no Might for a priest. What they lack comes first, one blessing at most (the one that
-- suits them best); then what they have, soonest gone first.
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

-- The blessings other paladins have put on a class in your group: kind -> the caster's first name.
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

-- The rank of a spell to cast on someone: the best you know that they can take (a rank goes only on one at most
-- ten levels under it). -> its name while the top one you know will do, else that rank's ID; nil if none will.
-- who: a unit, or a level (the lowest of a group the spell reaches).
local ranks
local function Ranks(name)
	if not ranks then
		local built, whole = {}, true
		for first, list in pairs(ns.Ranks or {}) do
			local known = B.Name(first)
			if known then built[known] = list else whole = false end
		end
		-- (Kept once the game has named them all; till then made again when asked.)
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

-- How many of a spell's ranks come by `level`. (One with no ranks known: one.)
local function RanksBy(first, level)
	local list = ns.Ranks and ns.Ranks[first]
	if not list then return 1 end
	local n = 0
	for i = 2, #list, 2 do
		if list[i] <= level then n = n + 1 end
	end
	return n
end

-- How many ranks of what a spell makes can be used by `level`.
local function UsableBy(first, level)
	local list = ns.Makes and ns.Makes[first]
	if not list then return 1 end
	local n = 0
	for _, rank in ipairs(list) do
		if rank[1] <= level then n = n + 1 end
	end
	return n
end

-- Ranks a giver may fall short of the best you can take and still be worth asking: one while you level, none at the
-- top (there you want the best).
-- askRank: "close" (the default), "best" (nothing short of your best) or "any" (whatever they have).
local SHORT = 1
local function Short(unit)
	local rank = ns.T.db.askRank
	if rank == "any" then return math.huge end
	if rank == "best" then return 0 end
	return Level(unit) >= GetMaxPlayerLevel() and 0 or SHORT
end

-- The best rank `unit` can take of a buff: by its level (and ten under, for a spell; for something made, the level
-- its item is used from).
local function BestFor(buff, first, unit)
	if buff.item then return UsableBy(first, Level(unit)) end
	return RanksBy(first, Level(unit) + TAKES)
end

-- Whether what `giver` would cast is worth asking for, for `unit`: the rank their level brings is close to the best
-- `unit` can take (a priest of 5 is no use to one of 60). A blessing is the kind you'd ask for (`kind`, else read),
-- which they must be high enough to have.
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

-- The levels of food and drink in your bags: kind -> { level -> true }. Read once each time the bags change.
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

-- Whether your bags hold something made of a rank good for you: the best you can use, or (while you level) one
-- short of it. For food and drink, anything you can eat of that level or above.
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

-- A unit's name as chat takes it: "First Surname". nil while it is kept from us.
function B.FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if Secret(name, surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

B.LOW = LOW
