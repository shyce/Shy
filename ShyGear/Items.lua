-- Reads an item: stats from C_Item.GetItemStats plus tooltip lines, usability from the tooltip's red text.
--
-- Item: { link, id, name, quality, sell, equipLoc, slots, stats = { str, agi, sta, int, spi, armor,
--   dps, ap, rap, feral, spell, heal, power, health, mana, hp5, mp5, hit, spellHit, crit, spellCrit, haste,
--   expertise, defense, dodge, parry, block }, usable, why (the red line), later (required level, when
--   that is the only bar), extra (has a use, equip or on-hit effect), unread (stat keys not counted),
--   weight (body armor: 1 cloth to 4 plate), kind ("Leather") }. Cached per link; ns.Forget() clears.

local ADDON, ns = ...

-- GetItemStats keys are global string names. Ratings stay ratings here; Model.lua asks the client what
-- they come to at the character's level. Spell power is both damage and healing; the other two one each.
local STAT = {
	ITEM_MOD_STRENGTH_SHORT = "str",
	ITEM_MOD_AGILITY_SHORT = "agi",
	ITEM_MOD_STAMINA_SHORT = "sta",
	ITEM_MOD_INTELLECT_SHORT = "int",
	ITEM_MOD_SPIRIT_SHORT = "spi",
	RESISTANCE0_NAME = "armor",
	ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
	ITEM_MOD_ATTACK_POWER_SHORT = "ap",
	ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
	ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feral",
	ITEM_MOD_SPELL_POWER_SHORT = "power",
	ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spell",
	ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
	ITEM_MOD_HEALTH_SHORT = "health",
	ITEM_MOD_MANA_SHORT = "mana",
	ITEM_MOD_HEALTH_REGEN_SHORT = "hp5",
	ITEM_MOD_MANA_REGENERATION_SHORT = "mp5",
	ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
	ITEM_MOD_HIT_RATING_SHORT = "hit",
	ITEM_MOD_HIT_MELEE_RATING_SHORT = "hit",
	ITEM_MOD_HIT_SPELL_RATING_SHORT = "spellHit",
	ITEM_MOD_CRIT_RATING_SHORT = "crit",
	ITEM_MOD_CRIT_MELEE_RATING_SHORT = "crit",
	ITEM_MOD_CRIT_SPELL_RATING_SHORT = "spellCrit",
	ITEM_MOD_HASTE_RATING_SHORT = "haste",
	ITEM_MOD_EXPERTISE_RATING_SHORT = "expertise",
	ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense",
	ITEM_MOD_DODGE_RATING_SHORT = "dodge",
	ITEM_MOD_PARRY_RATING_SHORT = "parry",
	ITEM_MOD_BLOCK_RATING_SHORT = "block",
}

local EXTRA_STAT_NAMES = {
	hitPct = "Hit", critPct = "Critical Strike", hastePct = "Haste", expertisePct = "Expertise",
	dodgePct = "Dodge", parryPct = "Parry", blockPct = "Block",
	school_holy = "Holy Damage", school_fire = "Fire Damage", school_nature = "Nature Damage",
	school_frost = "Frost Damage", school_arcane = "Arcane Damage", school_shadow = "Shadow Damage",
}

-- The game's key for each stat, to name it (the first of two keys for one stat).
ns.STAT_KEY = {}
for key, to in pairs(STAT) do
	if not ns.STAT_KEY[to] or key < ns.STAT_KEY[to] then ns.STAT_KEY[to] = key end
end

-- Bonus armor is already in the tooltip's armor line, which is read below.
local COVERED = { ITEM_MOD_EXTRA_ARMOR_SHORT = true }

-- Whether a GetItemStats key is weighed.
function ns.Counted(key)
	return STAT[key] ~= nil or COVERED[key] == true
end

-- GetItemStats calls a resistance ITEM_MOD_NATURE_RESISTANCE_SHORT, a global the game doesn't have;
-- the game's word for it is its school's RESISTANCEn_NAME ("Nature Resistance").
local SCHOOL = { HOLY = 1, FIRE = 2, NATURE = 3, FROST = 4, SHADOW = 5, ARCANE = 6 }

-- A GetItemStats key as the game words it, capitalized. Never the key itself: one the game has no
-- word for is spelled out from the key ("ITEM_MOD_SOME_THING_SHORT" -> "Some thing").
function ns.StatName(key)
	if EXTRA_STAT_NAMES[key] then return EXTRA_STAT_NAMES[key] end
	local name = _G[key]
	if type(name) ~= "string" then
		local school = SCHOOL[key:match("^ITEM_MOD_(%u+)_RESISTANCE_SHORT$") or ""]
		name = school and _G["RESISTANCE" .. school .. "_NAME"]
	end
	if type(name) ~= "string" then
		name = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
	end
	return (name:gsub("^%l", string.upper))
end

-- Tooltip line formats: "%c%s Agility", "%s Armor", "(%s damage per second)", plus equip and school-damage lines.
local LINES = {
	{ "str", "ITEM_MOD_STRENGTH" },
	{ "agi", "ITEM_MOD_AGILITY" },
	{ "sta", "ITEM_MOD_STAMINA" },
	{ "int", "ITEM_MOD_INTELLECT" },
	{ "spi", "ITEM_MOD_SPIRIT" },
	{ "armor", "ARMOR_TEMPLATE" },
	{ "armor", "TOOLTIP_ITEM_STAT_ARMOR_INCREASE" },
	{ "dps", "DPS_TEMPLATE" },
	{ "ap", "TOOLTIP_ITEM_STAT_ATTACK_POWER_INCREASE" },
	{ "ap", "ITEM_MOD_ATTACK_POWER" },
	{ "rap", "TOOLTIP_ITEM_STAT_RANGED_ATTACK_POWER_INCREASE" },
	{ "power", "TOOLTIP_ITEM_STAT_SPELL_POWER_INCREASE" },
	{ "power", "ITEM_MOD_SPELL_POWER" },
	{ "spell", "TOOLTIP_ITEM_STAT_SPELL_DAMAGE_INCREASE" },
	{ "spell", "ITEM_MOD_SPELL_DAMAGE_DONE" },
	{ "heal", "TOOLTIP_ITEM_STAT_SPELL_HEALING_INCREASE" },
	{ "heal", "ITEM_MOD_SPELL_HEALING_DONE" },
	{ "mp5", "TOOLTIP_ITEM_STAT_MANA_REGEN_INCREASE" },
	{ "mp5", "ITEM_MOD_MANA_REGENERATION" },
	{ "hp5", "TOOLTIP_ITEM_STAT_HEALTH_REGEN_INCREASE" },
	{ "defense", "TOOLTIP_ITEM_STAT_DEFENSE_INCREASE" },
	{ "defense", "ITEM_MOD_DEFENSE_SKILL_RATING" },
	{ "crit", "ITEM_MOD_CRIT_RATING" },
	{ "hit", "ITEM_MOD_HIT_RATING" },
	{ "hitPct", "TOOLTIP_ITEM_STAT_HIT_PERCENT_INCREASE" },
	{ "critPct", "TOOLTIP_ITEM_STAT_CRIT_PERCENT_INCREASE" },
	{ "hastePct", "TOOLTIP_ITEM_STAT_HASTE_PCT_INCREASE" },
	{ "expertisePct", "TOOLTIP_ITEM_STAT_EXPERTISE_PCT_INCREASE" },
	{ "dodgePct", "TOOLTIP_ITEM_STAT_DODGE_PCT_INCREASE" },
	{ "parryPct", "TOOLTIP_ITEM_STAT_PARRY_PCT_INCREASE" },
	{ "blockPct", "TOOLTIP_ITEM_STAT_BLOCK_CHANCE_INCREASE" },
	{ "school_holy", "TOOLTIP_ITEM_STAT_HOLY_DAMAGE_INCREASE" },
	{ "school_fire", "TOOLTIP_ITEM_STAT_FIRE_DAMAGE_INCREASE" },
	{ "school_nature", "TOOLTIP_ITEM_STAT_NATURE_DAMAGE_INCREASE" },
	{ "school_frost", "TOOLTIP_ITEM_STAT_FROST_DAMAGE_INCREASE" },
	{ "school_arcane", "TOOLTIP_ITEM_STAT_ARCANE_DAMAGE_INCREASE" },
	{ "school_shadow", "TOOLTIP_ITEM_STAT_SHADOW_DAMAGE_INCREASE" },
}
local DUAL_LINES = {
	{ "heal", "spell", "TOOLTIP_ITEM_STAT_SPELL_HEALING_INCREASE_DAMAGE_INCREASE" },
}

-- Two slots means either one; Model.lua drops a one-hander's off-hand slot without dual wield.
local SLOTS = {
	INVTYPE_HEAD = { INVSLOT_HEAD },
	INVTYPE_NECK = { INVSLOT_NECK },
	INVTYPE_SHOULDER = { INVSLOT_SHOULDER },
	INVTYPE_CHEST = { INVSLOT_CHEST },
	INVTYPE_ROBE = { INVSLOT_CHEST },
	INVTYPE_WAIST = { INVSLOT_WAIST },
	INVTYPE_LEGS = { INVSLOT_LEGS },
	INVTYPE_FEET = { INVSLOT_FEET },
	INVTYPE_WRIST = { INVSLOT_WRIST },
	INVTYPE_HAND = { INVSLOT_HAND },
	INVTYPE_FINGER = { INVSLOT_FINGER1, INVSLOT_FINGER2 },
	INVTYPE_TRINKET = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
	INVTYPE_CLOAK = { INVSLOT_BACK },
	INVTYPE_WEAPON = { INVSLOT_MAINHAND, INVSLOT_OFFHAND },
	INVTYPE_2HWEAPON = { INVSLOT_MAINHAND },
	INVTYPE_WEAPONMAINHAND = { INVSLOT_MAINHAND },
	INVTYPE_WEAPONOFFHAND = { INVSLOT_OFFHAND },
	INVTYPE_SHIELD = { INVSLOT_OFFHAND },
	INVTYPE_HOLDABLE = { INVSLOT_OFFHAND },
	INVTYPE_RANGED = { INVSLOT_RANGED },
	INVTYPE_RANGEDRIGHT = { INVSLOT_RANGED },
	INVTYPE_THROWN = { INVSLOT_RANGED },
	INVTYPE_RELIC = { INVSLOT_RANGED },
}

-- Body armor, lightest first; the index is its weight. Cloaks get none.
local ARMOR = { Enum.ItemArmorSubclass.Cloth, Enum.ItemArmorSubclass.Leather, Enum.ItemArmorSubclass.Mail, Enum.ItemArmorSubclass.Plate }
local WEIGHT = {}
for weight, subclass in ipairs(ARMOR) do WEIGHT[subclass] = weight end

function ns.ArmorName(weight)
	return (C_Item.GetItemSubClassInfo(Enum.ItemClass.Armor, ARMOR[weight]))
end

local cache, keyCache = {}, {}
local patterns, dualPatterns, levelPattern, durabilityPattern, effects

-- Turns a line format into a pattern capturing its sign and number (positional "%1$d" and float "%1$.1f%%" included).
local CAPTURE = { c = "([%+%-])", s = "([%d%.,]+)", d = "(%d+)", f = "([%d%.,]+)" }
local function Pattern(format)
	local p = format:gsub("%%%%", "\1"):gsub("%%%d+%$", "%%"):gsub("%%%.%d+f", "%%f")
	p = p:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
	p = p:gsub("%%([csdf])", CAPTURE):gsub("\1", "%%%%")
	return "^" .. p .. "$"
end

local function Patterns()
	patterns, dualPatterns = {}, {}
	for _, line in ipairs(LINES) do
		local fmt = _G[line[2]]
		if type(fmt) == "string" and fmt ~= "" then
			patterns[#patterns + 1] = { key = line[1], pattern = Pattern(fmt) }
		end
	end
	for _, line in ipairs(DUAL_LINES) do
		local fmt = _G[line[3]]
		if type(fmt) == "string" and fmt ~= "" then
			dualPatterns[#dualPatterns + 1] = { key1 = line[1], key2 = line[2], pattern = Pattern(fmt) }
		end
	end
	levelPattern = Pattern(ITEM_MIN_LEVEL)
	durabilityPattern = Pattern(DURABILITY_TEMPLATE)
	effects = {}
	for _, word in ipairs({ ITEM_SPELL_TRIGGER_ONEQUIP, ITEM_SPELL_TRIGGER_ONUSE, ITEM_SPELL_TRIGGER_ONPROC }) do
		if type(word) == "string" and word ~= "" then effects[#effects + 1] = word end
	end
end

-- Parses a localized number; called with (sign, digits) or (digits).
local function Amount(a, b)
	local sign, digits = a, b
	if not digits then sign, digits = nil, a end
	local plain = digits
	if DECIMAL_SEPERATOR ~= "." then
		plain = plain:gsub("%.", ""):gsub(DECIMAL_SEPERATOR, ".")
	else
		plain = plain:gsub(LARGE_NUMBER_SEPERATOR, "")
	end
	local n = tonumber(plain)
	if not n then return end
	return sign == "-" and -n or n
end

local function Red(color)
	return color ~= nil and color.r > 0.9 and color.g < 0.3 and color.b < 0.3
end

local function StartsWith(text, word)
	return text:sub(1, #word) == word
end

-- Returns false when the tooltip can't be read.
local function ReadTooltipData(item, data)
	if not data or not data.lines then return false end
	if not patterns then Patterns() end
	local shown = {}
	item.usable = true
	for _, line in ipairs(data.lines) do
		local text, right = line.leftText, line.rightText
		if issecretvalue(text) or issecretvalue(right) then return false end
		if type(text) == "string" then
			local matched = false
			for _, p in ipairs(patterns) do
				local a, b = text:match(p.pattern)
				local n = a and Amount(a, b)
				if n then
					shown[p.key] = (shown[p.key] or 0) + n
					matched = true
				end
			end
			for _, p in ipairs(dualPatterns) do
				local a, b = text:match(p.pattern)
				local n1, n2 = a and Amount(a), b and Amount(b)
				if n1 and n2 then
					shown[p.key1] = (shown[p.key1] or 0) + n1
					shown[p.key2] = (shown[p.key2] or 0) + n2
					matched = true
				end
			end
			if not matched then
				for _, word in ipairs(effects) do
					if StartsWith(text, word) then item.extra = true end
				end
			end
			if Red(line.leftColor) and not text:match(durabilityPattern) then
				local level = tonumber(text:match(levelPattern))
				if level then
					item.later = level
				else
					item.usable, item.why = false, item.why or text
				end
			end
		end
		-- Armor type and weapon type are the right-hand text of the slot line.
		if type(right) == "string" and Red(line.rightColor) then
			item.usable, item.why = false, item.why or right
		end
	end
	if not item.usable then item.later = nil end
	-- The tooltip includes random enchantments and enchants that GetItemStats can omit.
	for key, n in pairs(shown) do
		if n > (item.stats[key] or 0) then item.stats[key] = n end
	end
	return true
end

local function ReadTooltip(item)
	return ReadTooltipData(item, C_TooltipInfo.GetHyperlink(item.link))
end

local function FillStats(item, link)
	local stats = link and C_Item.GetItemStats and C_Item.GetItemStats(link)
	if not stats then return end
	for key, n in pairs(stats) do
		local to = STAT[key]
		if to then
			item.stats[to] = (item.stats[to] or 0) + n
		elseif not COVERED[key] then
			item.unread = item.unread or {}
			item.unread[#item.unread + 1] = key
		end
	end
end

function ns.Read(link)
	if type(link) ~= "string" or issecretvalue(link) then return end
	local item = cache[link]
	if item then return item end
	local name, _, quality, ilvl, reqLevel, _, kind, _, equipLoc, icon, sell, classID, subclassID = C_Item.GetItemInfo(link)
	if not name then
		-- Not loaded yet: GET_ITEM_INFO_RECEIVED follows for it, and only then are verdicts asked again.
		local id = C_Item.GetItemInfoInstant(link)
		if id then ns.awaited[id] = true end
		return
	end
	item = {
		link = link, id = C_Item.GetItemInfoInstant(link), name = name, quality = quality,
		ilvl = ilvl, reqLevel = reqLevel, icon = icon, subclassID = subclassID,
		sell = sell or 0, equipLoc = equipLoc, slots = SLOTS[equipLoc], classID = classID, stats = {},
	}
	if classID == Enum.ItemClass.Armor and equipLoc ~= "INVTYPE_CLOAK" and WEIGHT[subclassID] then
		item.weight, item.kind = WEIGHT[subclassID], kind
	end
	if item.slots then
		FillStats(item, link)
		-- No tooltip yet: don't cache, and ask again soon.
		if not ReadTooltip(item) then
			ns.Later(link)
			return
		end
	end
	cache[link] = item
	return item
end

-- Reads an Auction House itemKey ({ itemID, itemLevel, itemSuffix }), including random-suffix gear via C_TooltipInfo.GetItemKey.
function ns.ReadKey(key)
	if type(key) ~= "table" or not key.itemID or issecretvalue(key.itemID) then return end
	local id = key.itemID
	local ilvl = (not issecretvalue(key.itemLevel) and key.itemLevel) or 0
	local suffix = (not issecretvalue(key.itemSuffix) and key.itemSuffix) or 0
	if C_AuctionHouse and C_AuctionHouse.GetItemKeySampleLink then
		local sample = C_AuctionHouse.GetItemKeySampleLink(key)
		if type(sample) == "string" and not issecretvalue(sample) and sample ~= "" then
			return ns.Read(sample)
		end
	end
	local tag = ("%d:%d:%d"):format(id, ilvl, suffix)
	local cached = keyCache[tag]
	if cached then return cached end
	local name, baseLink, quality, baseIlvl, reqLevel, _, kind, _, equipLoc, icon, sell, classID, subclassID = C_Item.GetItemInfo(id)
	if not name then
		ns.awaited[id] = true
		if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
		return
	end
	if suffix == 0 and ilvl == 0 and baseLink and not (C_TooltipInfo and C_TooltipInfo.GetItemKey) then
		return ns.Read(baseLink)
	end
	local keyInfo = C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(key)
	if keyInfo and keyInfo.itemName and not issecretvalue(keyInfo.itemName) then
		name = keyInfo.itemName
		quality = keyInfo.quality or quality
		icon = keyInfo.iconFileID or icon
	end
	local req = (C_AuctionHouse and C_AuctionHouse.GetItemKeyRequiredLevel and C_AuctionHouse.GetItemKeyRequiredLevel(key)) or reqLevel
	local item = {
		link = baseLink or ("item:" .. id), key = key, id = id, name = name, quality = quality,
		ilvl = ilvl > 0 and ilvl or baseIlvl, reqLevel = req, icon = icon, subclassID = subclassID,
		sell = sell or 0, equipLoc = equipLoc, slots = SLOTS[equipLoc], classID = classID, stats = {},
	}
	if classID == Enum.ItemClass.Armor and equipLoc ~= "INVTYPE_CLOAK" and WEIGHT[subclassID] then
		item.weight, item.kind = WEIGHT[subclassID], kind
	end
	if item.slots then
		if suffix == 0 and baseLink then FillStats(item, baseLink) end
		local data
		if C_TooltipInfo and C_TooltipInfo.GetItemKey then
			data = C_TooltipInfo.GetItemKey(id, ilvl, suffix, req)
		elseif suffix == 0 and baseLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
			data = C_TooltipInfo.GetHyperlink(baseLink)
		end
		if not ReadTooltipData(item, data) then
			ns.Later(key)
			return
		end
	end
	keyCache[tag] = item
	return item
end

function ns.Worn(slot)
	local link = GetInventoryItemLink("player", slot)
	return link and ns.Read(link)
end

function ns.Forget()
	wipe(cache)
	wipe(keyCache)
end
