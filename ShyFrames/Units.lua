-- Unit readers and number formatting for the frame texts (ns.Units).
-- These can be secret: health, power, names, class, race, creature type, raid target, combo points, group standing.
-- In combat friend or foe, can attack and reaction can be secret too (seen on the target's target).
-- Never secret: level, classification and connected.

local ADDON, ns = ...

local U = {}
ns.Units = U

local floor, format = math.floor, string.format

function U.Secret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end
local Secret = U.Secret

-- No ".0" on a whole number.
function U.Num(n)
	return format("%.14g", n)
end

-- To one decimal, exact halves to the even side.
function U.Round1(n)
	local norm = n * 10 + 0.5
	local whole = floor(norm)
	if norm == whole and whole % 2 == 1 then return (whole - 1) / 10 end
	return whole / 10
end

-- 12345 -> "12.3k", 1234567 -> "1.23m". Below 10000 it's the whole number.
function U.Short(v)
	if v >= 10000000 or v <= -10000000 then return format("%.1fm", v / 1000000) end
	if v >= 1000000 or v <= -1000000 then return format("%.2fm", v / 1000000) end
	if v >= 100000 or v <= -100000 then return format("%.0fk", v / 1000) end
	if v >= 10000 or v <= -10000 then return format("%.1fk", v / 1000) end
	return format("%d", floor(v + 0.5))
end

function U.VeryShort(v)
	if v >= 1000000 or v <= -1000000 then return format("%.0fm", v / 1000000) end
	if v >= 1000 or v <= -1000 then return format("%.0fk", v / 1000) end
	return format("%.0f", v)
end

function U.Commas(v)
	local whole = floor((v < 0 and -v or v) + 0.5)
	if v <= -0.5 and whole > 0 then return "-" .. BreakUpLargeNumbers(whole) end
	return BreakUpLargeNumbers(whole)
end

function U.Plain(v)
	return format("%d", floor(v + 0.5))
end

-- Formats in the resting `style`: "short", "veryshort", "exact" or "plain".
function U.FormatNumber(v, style)
	if style == "exact" then return U.Commas(v) end
	if style == "plain" then return U.Plain(v) end
	if style == "veryshort" then return U.VeryShort(v) end
	return U.Short(v)
end

function U.FormatExact(v, style)
	if style == "plain" then return U.Plain(v) end
	return U.Commas(v)
end

function U.Percent(value, max)
	if value == 0 or max <= 0 then return 0 end
	return U.Round1(value / max * 100)
end

-- Percent with "%" by `decimals`: 0 ("78%"), "low" (one decimal under 10%, like "4.2%") or 1 ("78.1%").
function U.FormatPercent(value, max, decimals)
	if value <= 0 or max <= 0 then return "0%" end
	local raw = value / max * 100
	if decimals == 0 or (decimals == "low" and raw >= 10) then
		return format("%d%%", floor(raw + 0.5))
	end
	return U.Num(U.Round1(raw)) .. "%"
end

-- Returns "rrggbb". Channels are floored, not rounded.
function U.Hex(r, g, b)
	return format("%02x%02x%02x", floor(r * 255), floor(g * 255), floor(b * 255))
end

-- Counted in letters, not bytes. Length counts letters. Sub cuts letters first..last, counted from 1.
U.Length, U.Sub = Shy.UI.Letters, Shy.UI.Cut

-- First name and surname joined. A secret name can't be joined, so this returns both parts and `true`.
function U.Name(unit)
	local name, surname = UnitName(unit)
	if Secret(name, surname) then return name, surname, true end
	if name and surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname, nil, false
	end
	return name, nil, false
end

local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

-- A player's first name and surname. UnitName can return both in its first value, joined by the separator (Blizzard's
-- NameUtil.GetUnitFirstName splits them too). surname is nil without one and for anything but a player. Returns nil for
-- a secret name.
local function Parts(unit)
	local name, surname = UnitName(unit)
	if Secret(name, surname) or not name then return nil end
	if surname and surname ~= "" then return name, surname end
	local player = UnitIsPlayer(unit)
	if Secret(player) or not player then return name, nil end
	local at = name:find(SEPARATOR, 1, true)
	if at and at > 1 then return name:sub(1, at - 1), name:sub(at + #SEPARATOR) end
	return name, nil
end

-- For members with the same first name and different surnames: { [first name] = { [surname] = letters } }, how many letters
-- of the surname tell a member from the others. "" stands for no surname.
local shared, members = {}, {}
-- Called when `shared` changes. Set by Plate.lua, whose names depend on it.
function U.SharedChanged() end

-- How many of a's first letters it takes to differ from b.
local function Differs(a, b)
	local n = 1
	while n < U.Length(a) and U.Sub(a, 1, n) == U.Sub(b, 1, n) do n = n + 1 end
	return n
end

-- Plate.lua calls it on roster and name changes, once any cell shows a name.
function U.Recount()
	wipe(members)
	local function Count(unit)
		if not UnitExists(unit) then return end
		local first, surname = Parts(unit)
		if not first then return end
		local all = members[first]
		if not all then
			all = {}
			members[first] = all
		end
		all[surname or ""] = 0
	end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do Count("raid" .. i) end
	else
		Count("player")
		for i = 1, GetNumSubgroupMembers() do Count("party" .. i) end
	end
	local changed = false
	for first, all in pairs(members) do
		if next(all, (next(all))) == nil then
			members[first] = nil   -- one member, or several with the same whole name: nothing to tell apart
		else
			local was = shared[first]
			for surname in pairs(all) do
				local letters = 0
				for other in pairs(all) do
					if other ~= surname and surname ~= "" then letters = math.max(letters, Differs(surname, other)) end
				end
				all[surname] = letters
				if not was or was[surname] ~= letters then changed = true end
			end
		end
	end
	for first in pairs(shared) do
		if not members[first] then changed = true end
	end
	if changed then
		shared, members = members, shared
		U.SharedChanged()
	end
end

-- The names a group's cell can show, in plain text. whole: first name and surname. short: the first name alone, with as
-- many letters of the surname as tell it from another member's with the same first name. For a creature of several words,
-- short is its initials and last word. short is nil when it would be the same. Returns nil for a secret name.
-- tail: the end of short that a cut must keep, the surname's letters. "" without any.
-- Then the first name and the surname, nil without a surname.
function U.CellNames(unit)
	local first, surname = Parts(unit)
	if not first then return nil end
	if surname then
		local letters, tail = shared[first] and shared[first][surname] or 0, ""
		if letters > 0 then
			tail = SEPARATOR .. (letters < U.Length(surname) and U.Sub(surname, 1, letters) .. "." or surname)
		end
		return first .. SEPARATOR .. surname, first .. tail, tail, first, surname
	end
	if first:find(" ", 1, true) then return first, Shy.UI.ShortName(first, U.Length(first) - 1), "" end
	return first, nil, ""
end

-- A secret answer counts as not a friend, so the texts read as for anyone else.
function U.IsFriend(unit)
	local friend = UnitIsFriend("player", unit)
	if Secret(friend) then return false end
	return friend
end

-- A disconnected member of your own group.
function U.Offline(unit)
	if UnitIsConnected(unit) then return false end
	if unit == "player" then return true end
	local inParty, inRaid = UnitInParty(unit), UnitInRaid(unit)
	if Secret(inParty, inRaid) then return false end
	return (inParty or inRaid) and true or false
end

-- Bar colors by standing. These hues are for the unit frames only, not Theme.REACTION's. Tone keeps only the hue.
local HOSTILE, NEUTRAL, FRIENDLY = { 226 / 255, 45 / 255, 75 / 255 }, { 1, 1, 34 / 255 }, { 0.2, 0.8, 0.15 }
local CIVILIAN, TAPPED, UNKNOWN_COLOR = { 48 / 255, 113 / 255, 191 / 255 }, { 0.5, 0.5, 0.5 }, { 0.8, 0.8, 0.8 }
U.FRIENDLY = FRIENDLY   -- a friend's pet's bar uses it too

-- How a unit stands to you, as a color. In combat any of these answers can be secret (seen on the target's target).
-- Then it returns the unknown grey and tests nothing.
local function Standing(unit)
	local isPlayer, controlled = UnitIsPlayer(unit), UnitPlayerControlled(unit)
	if Secret(isPlayer, controlled) then return UNKNOWN_COLOR end
	if isPlayer or controlled then
		local attacksMe, attackable = UnitCanAttack(unit, "player"), UnitCanAttack("player", unit)
		if Secret(attacksMe, attackable) then return UNKNOWN_COLOR end
		if attacksMe then
			if attackable then return HOSTILE end
			return CIVILIAN
		end
		if attackable then return NEUTRAL end
		local pvp = UnitIsPVP(unit)
		if Secret(pvp) then return UNKNOWN_COLOR end
		if pvp then return FRIENDLY end
		return CIVILIAN
	end
	local tapped, dead = UnitIsTapDenied(unit), Shy.UI.UnitDead(unit)
	if Secret(tapped, dead) then return UNKNOWN_COLOR end
	if tapped or dead then return TAPPED end
	local reaction = UnitReaction(unit, "player")
	if Secret(reaction) or not reaction then return UNKNOWN_COLOR end
	if reaction >= 5 then return FRIENDLY end
	if reaction == 4 then return NEUTRAL end
	return HOSTILE
end

function U.HostileColor(unit)
	local c = Standing(unit)
	return c[1], c[2], c[3]
end

function U.ClassRGB(class)
	local r, g, b = Shy.Theme.ClassRGB(class)
	if r then return r, g, b end
	return UNKNOWN_COLOR[1], UNKNOWN_COLOR[2], UNKNOWN_COLOR[3]
end

-- Class color, or grey. The numbers can be secret, so pass them straight to SetTextColor.
function U.ClassColor(unit)
	local _, class = UnitClass(unit)
	if Secret(class) then
		local color = C_ClassColor.GetClassColor(class)
		if not Secret(color) and color then return color.r, color.g, color.b end
		return UNKNOWN_COLOR[1], UNKNOWN_COLOR[2], UNKNOWN_COLOR[3]
	end
	return U.ClassRGB(class)
end

-- Health bar colors, worked out in OKLab. Every fill gets one lightness, so no class is louder than another.
-- The missing part is the same hue, deep.

local FILL_L, FILL_C = 0.63, 0.15     -- fill lightness, and the chroma cap
local PALE_L, DULL_L = 0.84, 0.48     -- white (priest) and grey (tapped) have no hue, so their lightness differs
local DEEP_L, DEEP_C = 0.225, 0.45    -- missing part lightness, and its share of the fill chroma

local function Linear(c)
	if c <= 0.04045 then return c / 12.92 end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function Display(c)
	c = math.max(0, math.min(1, c))
	if c <= 0.0031308 then return c * 12.92 end
	return 1.055 * c ^ (1 / 2.4) - 0.055
end

local function ToLab(r, g, b)
	r, g, b = Linear(r), Linear(g), Linear(b)
	local l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3)
	local m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3)
	local s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)
	return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
end

local function FromLab(L, a, b)
	local l = (L + 0.3963377774 * a + 0.2158037573 * b) ^ 3
	local m = (L - 0.1055613458 * a - 0.0638541728 * b) ^ 3
	local s = (L - 0.0894841775 * a - 1.2914855480 * b) ^ 3
	return Display(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
		Display(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
		Display(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
end

local tones = {}   -- color key (each channel to 0.001) -> { fill r, g, b, missing r, g, b }
local textTones = {}   -- same key -> text color { r, g, b, hex }

local TEXT_L, TEXT_C = 0.86, 0.12

function U.TextTone(r, g, b)
	local key = (math.floor(r * 1000 + 0.5) * 1001 + math.floor(g * 1000 + 0.5)) * 1001 + math.floor(b * 1000 + 0.5)
	local tone = textTones[key]
	if not tone then
		local L, a, bb = ToLab(r, g, b)
		local chroma = math.sqrt(a * a + bb * bb)
		local light = chroma < 0.02 and (L > 0.9 and 0.93 or 0.80) or TEXT_L
		local keep = chroma > TEXT_C and TEXT_C / chroma or 1
		local tr, tg, tb = FromLab(light, a * keep, bb * keep)
		tone = { tr, tg, tb, U.Hex(tr, tg, tb) }
		textTones[key] = tone
	end
	return tone[1], tone[2], tone[3], tone[4]
end

-- Text color by class for players, else by standing. Returns nil for a secret class.
function U.UnitInk(unit)
	local isPlayer = UnitIsPlayer(unit)
	if Secret(isPlayer) then return nil end
	local r, g, b
	if isPlayer then
		local _, class = UnitClass(unit)
		if Secret(class) or not class then return nil end
		r, g, b = U.ClassRGB(class)
	else
		r, g, b = U.HostileColor(unit)
	end
	return U.TextTone(r, g, b)
end

function U.PowerInk(kind)
	if Secret(kind) then kind = nil end
	local r, g, b = Shy.Theme.Power(kind)
	return U.TextTone(r, g, b)
end

-- Returns the bar fill r, g, b, then the missing part r, g, b.
function U.Tone(r, g, b)
	local key = (math.floor(r * 1000 + 0.5) * 1001 + math.floor(g * 1000 + 0.5)) * 1001 + math.floor(b * 1000 + 0.5)
	local tone = tones[key]
	if not tone then
		local L, a, bb = ToLab(r, g, b)
		local chroma = math.sqrt(a * a + bb * bb)
		local light = FILL_L
		if chroma < 0.02 then light = L > 0.9 and PALE_L or DULL_L end
		local keep = chroma > FILL_C and FILL_C / chroma or 1
		a, bb = a * keep, bb * keep
		local fr, fg, fb = FromLab(light, a, bb)
		local mr, mg, mb = FromLab(DEEP_L, a * DEEP_C, bb * DEEP_C)
		tone = { fr, fg, fb, mr, mg, mb }
		tones[key] = tone
	end
	return tone[1], tone[2], tone[3], tone[4], tone[5], tone[6]
end

-- Class color for players, standing otherwise. A secret class color comes back as is, with no missing part.
function U.BarColors(unit)
	local r, g, b
	local isPlayer = UnitIsPlayer(unit)
	if not Secret(isPlayer) and isPlayer then
		r, g, b = U.ClassColor(unit)
		if Secret(r, g, b) then return r, g, b end
	else
		r, g, b = U.HostileColor(unit)
	end
	return U.Tone(r, g, b)
end

local CLASSIFICATION = {
	rare = ITEM_QUALITY3_DESC,
	rareelite = ITEM_QUALITY3_DESC .. "-" .. ELITE,
	elite = ELITE,
	worldboss = BOSS,
}

function U.Classification(unit)
	return CLASSIFICATION[UnitClassification(unit)]
end

function U.Level(unit)
	local level = UnitLevel(unit)
	local color = GetCreatureDifficultyColor(level > 0 and level or 99)
	return level > 0 and level or "??", color.r, color.g, color.b
end

-- A player's race, else creature family or type. The second result says whether it is secret.
function U.Race(unit)
	local race
	if UnitIsPlayer(unit) then
		race = UnitRace(unit)
	else
		local family = UnitCreatureFamily(unit)
		if Secret(family) then return family, true end
		if family then return family, false end
		race = UnitCreatureType(unit)
		if Secret(race) then return race, true end
		return race or UNKNOWN, false
	end
	return race, Secret(race)
end

local FORMS = { { 24858, "Moonkin" }, { 1066, "Aquatic" }, { 783, "Travel" } }

-- A buff or debuff by exact name, from any caster. The game can leave a secret aura out entirely.
-- So false can also mean hidden.
function U.HasAura(unit, name)
	local aura = C_UnitAuras.GetAuraDataBySpellName(unit, name, "HELPFUL")
	if Secret(aura) or aura then return true end
	aura = C_UnitAuras.GetAuraDataBySpellName(unit, name, "HARMFUL")
	return (Secret(aura) or aura) and true or false
end

function U.DruidForm(unit)
	local _, class = UnitClass(unit)
	if Secret(class) or class ~= "DRUID" then return nil end
	local power = UnitPowerType(unit)
	if power == Enum.PowerType.Rage then return "Bear" end
	if power == Enum.PowerType.Energy then return "Cat" end
	for _, form in ipairs(FORMS) do
		local name = C_Spell.GetSpellName(form[1])
		if name and U.HasAura(unit, name) then return form[2] end
	end
	return nil
end

-- A raid member's group, 1 to 8. nil for anyone outside your raid or when it's secret.
function U.RaidGroup(unit)
	if not (unit and IsInRaid()) then return nil end
	local index = UnitInRaid(unit)
	if Secret(index) or not index then return nil end
	local _, _, subgroup = GetRaidRosterInfo(index)
	if Secret(subgroup) then return nil end
	return subgroup
end

-- A raid member's role from the roster: "MAINTANK", "MAINASSIST" or nil, and whether they're master looter.
-- Returns nil, false for anyone else or when it's secret.
function U.Standing(unit)
	local index = unit and tonumber(unit:match("^raid(%d+)$"))
	if not index then return nil, false end
	local _, _, _, _, _, _, _, _, _, duty, loots = GetRaidRosterInfo(index)
	if Secret(duty, loots) then return nil, false end
	return (duty == "MAINTANK" or duty == "MAINASSIST") and duty or nil, loots == true
end

-- A ghost's 1 health counts as 0. The third result says the values are secret.
function U.Health(unit)
	local hp, max = UnitHealth(unit), UnitHealthMax(unit)
	if Secret(hp, max) then return hp, max, true end
	if hp == 1 and UnitIsGhost(unit) then hp = 0 end
	return hp, max, false
end

function U.Power(unit)
	local power, max = UnitPower(unit), UnitPowerMax(unit)
	return power, max, Secret(power, max)
end

-- Whether a unit has no power at all (most beasts). Its maximum may be secret, but the game keeps `power` secret only
-- for a unit that has some, so a plain 0 beside a secret maximum says none.
function U.Powerless(power, max)
	if not Secret(max) then return max <= 0 end
	return not Secret(power) and power == 0
end

-- Mana and energy rest full and rage rests empty. Other power types never count. Nil when secret.
function U.PowerUnrested()
	local power, max, secret = U.Power("player")
	if secret then return nil end
	local kind = UnitPowerType("player")
	if kind == Enum.PowerType.Mana or kind == Enum.PowerType.Energy then return power < max end
	if kind == Enum.PowerType.Rage then return power > 0 end
	return false
end

function U.ManaColor()
	local color = PowerBarColor.MANA
	return color.r, color.g, color.b
end
