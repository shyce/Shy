-- What your class keeps up that isn't a buff someone casts on you, and when any of it is worth saying.
-- Your weapon: a shaman's weapon spell, a rogue's poison, or a stone or oil you carry that fits it. Food that leaves
-- a buff, while you carry some. Your pet: gone, dead or unhappy. Each stands in your row of missing buffs
-- (Missing.lua) and a click puts it right, out of a fight. Which spells and items count is the game's own data
-- (Data/Upkeep.lua).
--
-- When: never while you rest in town, ride, fly, are dead, or stand at a bank, mailbox, vendor or auction house.
-- Each reminder is yours to switch (T.db.remind[key]): "all" everywhere, "group" in dungeons and raids only, "off".
-- A ready check shows every one that is on, wherever you are.
-- Auras can't be read in a fight, so there a reminder stands as it last was. A pet or a weapon is no aura: an
-- entry with `fight` is looked at again in one.

local ADDON, ns = ...
local T, B = ns.T, ns.GroupBuffs

local R = {}
ns.Remind = R
R.LIST = {}   -- your class's, made at Start: { key, upkeep, self, fight, Lacks, Attrs, Shows, Why }

local U = ns.Upkeep
local LOW = 60        -- seconds left at which what's on a weapon counts as running out
local READY = 40      -- seconds a ready check counts for when its end isn't heard
local GRACE = 3       -- seconds a pet has to come back after you land or dismount
local PULSE = 5       -- seconds between looks at what fires no event
local UNHAPPY = 1     -- C_PetInfo.GetPetHappiness

local HANDS = {
	{ slot = INVSLOT_MAINHAND, weapon = Enum.WeaponSlot.MainHand, say = "main hand" },
	{ slot = INVSLOT_OFFHAND, weapon = Enum.WeaponSlot.OffHand, say = "off hand" },
}

local class, again
local busy = {}       -- the windows you stand at, by name
local ready           -- when the ready check ends (GetTime)
local grace = 0       -- till when a missing pet isn't said

local function Secret(value) return issecretvalue(value) end

local function Again()
	if again then again() end
end

-- Whether a ready check is running.
local function Ready()
	return ready ~= nil and GetTime() < ready
end

-- Nothing is said here: in town, riding, flying, dead, or at a window you came to use.
function R.Quiet()
	if IsResting() or IsMounted() or UnitOnTaxi("player") then return true end
	local dead = UnitIsDeadOrGhost("player")
	if Secret(dead) or dead then return true end
	return next(busy) ~= nil
end

local function Grouped()
	local inside, kind = IsInInstance()
	return inside and (kind == "party" or kind == "raid") or false
end

-- Something to fight is in front of you.
local function Enemy()
	if not UnitExists("target") then return false end
	local can, dead = UnitCanAttack("player", "target"), UnitIsDead("target")
	if Secret(can) or Secret(dead) then return false end
	return can and not dead
end

-- How a reminder is set: "all", "group" or "off".
function R.How(key)
	return T.db.remind[key] or "all"
end

-- Whether a reminder may show now. `entry`: one of a class's own buffs (GroupBuffs' list) or one of these.
function R.Allows(entry)
	local how = R.How(entry.key)
	if how == "off" then return false end
	if Ready() then return true end
	if R.Quiet() then return false end
	-- (A seal lasts half a minute: only with something to hit in front of you.)
	if entry.brief and not Enemy() then return false end
	return how == "all" or Grouped()
end

-- The same attributes while they say the same, so the button over an icon is set once.
local made = {}
local function Attrs(kind, what, slot)
	local key = kind .. ":" .. what .. ":" .. (slot or "")
	local a = made[key]
	if not a then
		if kind == "item" then
			a = { type1 = "item", item = "item:" .. what, ["target-slot"] = slot }
		elseif kind == "macro" then
			a = { type1 = "macro", macrotext = what }
		else
			a = { type1 = "spell", spell = what, unit = "player" }
		end
		made[key] = a
	end
	return a
end

-- The best of `items` (item -> level, or -> { level, ... }) in your bags that you can use, read once a change of bags.
local held = {}
local function Best(name, items, fits)
	local got = held[name]
	if got == nil then
		got = false
		local mine, top = UnitLevel("player"), -1
		for item, row in pairs(items) do
			local level = type(row) == "table" and row.level or row
			if level <= mine and level >= top and (not fits or fits(row)) and C_Item.GetItemCount(item) > 0
				and (level > top or item > (got or 0)) then
				got, top = item, level
			end
		end
		held[name] = got
	end
	return got or nil
end

local function ItemName(item)
	local name = C_Item.GetItemNameByID(item)
	return name or ""
end

-- A hand's weapon: its kind, or nil with none there (a shield, a fishing pole, nothing).
local function Weapon(hand)
	local id = GetInventoryItemID("player", hand.slot)
	if not id then return nil end
	local _, _, _, _, _, kind, sub = C_Item.GetItemInfoInstant(id)
	if kind ~= Enum.ItemClass.Weapon or sub == Enum.ItemWeaponSubclass.Fishingpole then return nil end
	return sub
end

-- Whether something that wears off is on a hand's weapon. -> on it, running out. (Unreadable counts as on.)
local function Coated(hand)
	local list = C_Item.GetWeaponEnchantInfo(hand.weapon)
	if Secret(list) or type(list) ~= "table" then return true, false end
	for _, enchant in ipairs(list) do
		local has, kind, left = enchant.hasEnchant, enchant.enchantType, enchant.timeLeft
		if Secret(has) or Secret(kind) then return true, false end
		if has and kind ~= Enum.ItemEnchantType.Permanent then
			return true, not Secret(left) and left ~= nil and left > 0 and left < LOW * 1000
		end
	end
	return false, false
end

-- The first of `spells` you know: the one you last used when you know it still.
local function Known(spells, last)
	if last and spells[last] and B.Knows(spells[last]) then return spells[last] end
	for _, id in ipairs(spells) do
		if B.Knows(id) then return id end
	end
end

-- Whether the rogue's own poison box is saying it.
local function RoguesBox()
	local rogue = Shy.addons.Rogue
	return rogue ~= nil and rogue.Poisons ~= nil and rogue:Poisons() and true or false
end
R.RoguesBox = RoguesBox

-- Whether a stone or an oil fits a weapon of kind `sub`: one test a kind, made once.
local fitting = {}
local function Fits(sub)
	local fits = fitting[sub]
	if not fits then
		local kind = bit.lshift(1, sub)
		fits = function(row) return row.fits == 0 or bit.band(row.fits, kind) ~= 0 end
		fitting[sub] = fits
	end
	return fits
end

-- What goes on a hand's weapon of kind `sub`. -> "spell" or "item", which
-- A rogue: a poison, or before poisons a stone that fits. Nothing while the rogue's own poison box says it.
local function Onto(sub)
	if class == "SHAMAN" then
		local id = Known(U.imbues.spells, T.db.wore.imbue)
		if id then return "spell", id end
		return nil
	end
	if class == "ROGUE" then
		if RoguesBox() then return nil end
		local poison = Best("poison", U.poisons)
		if poison then return "item", poison end
	end
	local item = Best("coat" .. sub, U.coats, Fits(sub))
	if item then return "item", item end
end

local function WeaponEntry(key)
	local e = { key = key, upkeep = true, self = true, fight = true }
	function e.Lacks()
		e.hand = nil
		for _, hand in ipairs(HANDS) do
			local sub = Weapon(hand)
			if sub then
				local on, low = Coated(hand)
				if not on or low then
					local kind, what = Onto(sub)
					if kind then
						e.hand, e.kind, e.what, e.low = hand, kind, what, low
						return true, low
					end
				end
			end
		end
		return false, false
	end
	function e.Attrs()
		if not e.hand then return nil end
		if e.kind == "item" then return Attrs("item", e.what, e.hand.slot) end
		return Attrs("spell", B.Name(e.what))
	end
	function e.Shows()
		if e.kind == "item" then return C_Item.GetItemIconByID(e.what), ItemName(e.what) end
		return C_Spell.GetSpellTexture(e.what), B.Name(e.what) or ""
	end
	function e.Why()
		local hand = e.hand and e.hand.say or "weapon"
		local why = e.low and ("Running out on your %s"):format(hand) or ("Nothing on your %s"):format(hand)
		return why, nil, e.kind == "item" and "Put it on" or "Cast it"
	end
	return e
end

-- The names of every buff food leaves, read once.
local fed
local function FedNames()
	if not fed then
		fed = {}
		local seen = {}
		for _, row in pairs(U.feasts) do
			if not seen[row.buff] then
				seen[row.buff] = true
				local name = B.Name(row.buff)
				if name and not seen[name] then
					seen[name] = true
					fed[#fed + 1] = name
				end
			end
		end
	end
	return fed
end

-- Whether a food buff is on you. -> on, running out. (Unreadable counts as on.)
local function Fed()
	for _, name in ipairs(FedNames()) do
		local aura = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
		if Secret(aura) then return true, false end
		if aura then
			local ends = aura.expirationTime
			if Secret(ends) or not ends or ends <= 0 then return true, false end
			return true, ends - GetTime() <= LOW
		end
	end
	return false, false
end

local function FoodEntry()
	local e = { key = "food", upkeep = true, self = true }
	function e.Lacks()
		e.item = Best("feast", U.feasts)
		if not e.item then return false, false end
		local on, low = Fed()
		e.low = low
		return not on or low, low
	end
	function e.Attrs() return e.item and Attrs("item", e.item) or nil end
	function e.Shows() return C_Item.GetItemIconByID(e.item), ItemName(e.item) end
	function e.Why()
		return e.low and "Your food buff is running out" or "No food buff", "The best food in your bags that leaves one.", "Eat it"
	end
	return e
end

local function HunterPet()
	local pets = U.pets.HUNTER
	local e = { key = "pet", upkeep = true, self = true, fight = true }
	function e.Lacks()
		e.state = nil
		if not B.Knows(pets.call) then return false, false end
		if not UnitExists("pet") then
			if GetTime() < grace then return false, false end
			e.state = "gone"
			return true, false
		end
		local dead = UnitIsDead("pet")
		if Secret(dead) then return false, false end
		if dead then
			e.state = "dead"
			return true, false
		end
		local mood = C_PetInfo.GetPetHappiness()
		if mood and not Secret(mood) and mood <= UNHAPPY then
			e.state = "unhappy"
			return true, false
		end
		return false, false
	end
	function e.Attrs()
		if e.state == "unhappy" then return Attrs("spell", B.Name(pets.feed)) end
		if not e.state then return nil end
		return Attrs("macro", ("/cast [@pet,dead][mod:shift] %s; %s"):format(B.Name(pets.revive) or "", B.Name(pets.call) or ""))
	end
	function e.Shows()
		local id = e.state == "unhappy" and pets.feed or e.state == "dead" and pets.revive or pets.call
		return C_Spell.GetSpellTexture(id), B.Name(id) or ""
	end
	function e.Why()
		if e.state == "unhappy" then return "Your pet is unhappy", "An unhappy pet hits for less.", "Feed it" end
		if e.state == "dead" then return "Your pet is dead", nil, "Revive it" end
		return "Your pet isn't with you", "If it died, hold Shift as you click to revive it.", "Call it"
	end
	return e
end

-- Whether you gave your demon up on purpose (its buff is on you). Unreadable counts as given.
local function GaveUp(pets)
	for _, id in ipairs(pets.given) do
		local aura = C_UnitAuras.GetAuraDataBySpellName("player", B.Name(id), "HELPFUL")
		if Secret(aura) or aura then return true end
	end
	return false
end

local function WarlockPet()
	local pets = U.pets.WARLOCK
	local e = { key = "pet", upkeep = true, self = true }
	function e.Lacks()
		e.id = nil
		if UnitExists("pet") or GetTime() < grace then return false, false end
		local id = Known(pets.summons, T.db.wore.demon)
		if not id or GaveUp(pets) then return false, false end
		e.id = id
		return true, false
	end
	function e.Attrs() return e.id and Attrs("spell", B.Name(e.id)) or nil end
	function e.Shows() return C_Spell.GetSpellTexture(e.id), B.Name(e.id) or "" end
	function e.Why() return "No demon with you", nil, "Summon it" end
	return e
end

-- For the settings: your class's reminders of this kind, by key.
function R.Has(key)
	for _, entry in ipairs(R.LIST) do
		if entry.key == key then return true end
	end
	return false
end

-- What changes with no event of its own: a coat running low, a flight begun. Read again only when it differs.
local was
local function Pulse()
	if not T.db.missing then return end
	-- (One number says it all: quiet or not, each hand's coat, the pet.)
	local now = R.Quiet() and 1 or 0
	for _, hand in ipairs(HANDS) do
		local on, low = Coated(hand)
		now = now * 3 + (on and (low and 2 or 1) or 0)
	end
	if class == "HUNTER" and UnitExists("pet") then
		local dead, mood = UnitIsDead("pet"), C_PetInfo.GetPetHappiness()
		now = now * 16 + 8 + ((not Secret(dead) and dead) and 4 or 0) + ((mood and not Secret(mood)) and mood or 0)
	end
	if now ~= was then
		was = now
		Again()
	end
end

local WINDOWS = {
	BANKFRAME_OPENED = "bank", BANKFRAME_CLOSED = "bank", MERCHANT_SHOW = "vendor", MERCHANT_CLOSED = "vendor",
	MAIL_SHOW = "mail", MAIL_CLOSED = "mail", AUCTION_HOUSE_SHOW = "auction", AUCTION_HOUSE_CLOSED = "auction",
}
local OPENS = { BANKFRAME_OPENED = true, MERCHANT_SHOW = true, MAIL_SHOW = true, AUCTION_HOUSE_SHOW = true }

-- Your class's reminders, made (R.LIST).
function R.Make()
	wipe(R.LIST)
	wipe(held)
	if not U then return end
	local _, token = UnitClass("player")
	class = token
	R.LIST[#R.LIST + 1] = WeaponEntry(class == "SHAMAN" and "imbue" or class == "ROGUE" and "poison" or "coat")
	R.LIST[#R.LIST + 1] = FoodEntry()
	if class == "HUNTER" then R.LIST[#R.LIST + 1] = HunterPet() end
	if class == "WARLOCK" then R.LIST[#R.LIST + 1] = WarlockPet() end
end

-- `read`: reads your row again soon (Missing.lua).
function R.Start(read)
	again = read
	R.Make()
	if not U then return end

	local events = CreateFrame("Frame")
	for event in pairs(WINDOWS) do events:RegisterEvent(event) end
	for _, event in ipairs({ "PLAYER_UPDATE_RESTING", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_GAINED", "PLAYER_DEAD",
		"PLAYER_ALIVE", "PLAYER_UNGHOST", "READY_CHECK", "READY_CHECK_FINISHED", "ZONE_CHANGED_NEW_AREA",
		"BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "WEAPON_ENCHANT_CHANGED", "PET_UI_UPDATE" }) do
		events:RegisterEvent(event)
	end
	if class == "PALADIN" then events:RegisterEvent("PLAYER_TARGET_CHANGED") end
	events:RegisterUnitEvent("UNIT_PET", "player")
	events:RegisterUnitEvent("UNIT_HAPPINESS", "pet")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	events:SetScript("OnEvent", function(_, event, a, b, c)
		local window = WINDOWS[event]
		if window then
			busy[window] = OPENS[event] or nil
		elseif event == "READY_CHECK" then
			local length = (not Secret(b) and tonumber(b)) or READY
			ready = GetTime() + length
			C_Timer.After(length + 0.1, Again)
		elseif event == "READY_CHECK_FINISHED" then
			ready = nil
		elseif event == "BAG_UPDATE_DELAYED" then
			wipe(held)
		elseif event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
			grace = GetTime() + GRACE
			C_Timer.After(GRACE + 0.1, Again)
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			-- The weapon spell or the demon you chose: the one a click gives you next time.
			if Secret(c) or not c then return end
			if class == "SHAMAN" and U.imbues.ranks[c] then
				T.db.wore.imbue = U.imbues.ranks[c]
			elseif class == "WARLOCK" then
				for index, id in ipairs(U.pets.WARLOCK.summons) do
					if id == c then T.db.wore.demon = index end
				end
			end
			return
		end
		Again()
	end)
	C_Timer.NewTicker(PULSE, Shy.Clocked("ShyBuffs: reminders", Pulse))
end
