-- What Judge in Guide.lua asks for gear, gold, skills, cooldowns, auras and the bank: G.checks[command]. Each gets the
-- element and { guide, step, number, latched, bare }, and returns what Judge does.
--
-- These hide the step:
--   itemStat 16,ITEM_MOD_DAMAGE_PER_SECOND_SHORT,<10.9    unless the item in that slot is worse than this
--   money <0.05         while you have under 5 silver
--   money >0.50         once you have 50 silver
--   skill cooking,<10,1      while cooking is under 10
--   skill cooking,10,1       once it's 10
--   subzoneskip 442     while you're in that area. With ",1" while you aren't.
--   cooldown item,6948,>0    while it's on cooldown. With "<" while it's ready.
--   aura 2828           while you have that aura. With -2828 while you don't.
--   equip 16,5579       while that's in that slot. With -16 while it isn't.
--   showwhiledead       unless you're dead
--
-- These are tasks:
--   skill herbalism,15    reach that skill
--   destroy 6948          have none in your bags
--   cast 2383             cast it (latched)
--   gossipoption 136768   have someone offer you that option (GuideTalk.lua latches it)
--   aura, equip           with text: have the aura, wear the item
--   bankdeposit           have none of them in your bags
--   bankwithdraw          have none of them in your bank

local ADDON, ns = ...
local G, L, W = ns.Guide, ns.Log, ns.World
local lib = G.lib
local Args, Ids = lib.Args, lib.Ids
local checks = G.checks

local HEARTHSTONE, ASTRAL_RECALL = 6948, 556
local HEARTH_CASTS = { [8690] = true, [556] = true }   -- the hearthstone's spell and Astral Recall

-- Equipped gear

local worn = {}    -- cache: slot -> { stats, quality, level }, cleared when your gear changes
local asked = {}   -- ids of the worn items whose data we've waited for

local function Worn(slot)
	local entry = worn[slot]
	if entry then return entry end
	entry = {}
	local link = GetInventoryItemLink("player", slot)
	if not link then return entry end
	entry.stats = C_Item.GetItemStats(link)
	entry.quality = GetInventoryItemQuality("player", slot)
	entry.level = C_Item.GetDetailedItemLevelInfo(link)
	if entry.stats and entry.quality and entry.level then
		worn[slot] = entry
		return entry
	end
	-- Just after login the client may not have the item's data. Don't cache that, and check the steps again once it does.
	local id = GetInventoryItemID("player", slot)
	if id and not asked[id] then
		asked[id] = true
		Shy.Load.Item(id, function() ns.Refresh() end)
	end
	return entry
end

-- With an empty slot, or an item without that stat, the step stays.
checks.itemStat = function(element)
	local list = Args(element)
	local slot, stat = tonumber(list[1]), list[2]
	local op, total = (list[3] or ""):match("^([<>]?)(.*)$")
	if not (slot and stat and total and total ~= "") then return false end
	local entry = Worn(slot)
	local value
	if stat == "QUALITY" then
		value = entry.quality
	elseif stat == "LEVEL" then
		value = entry.level
	else
		value = entry.stats and entry.stats[stat]
	end
	if type(value) ~= "number" then return false end
	value = math.floor(value * 10 + 0.5) / 10
	local wanted = tonumber(total) or 0
	local holds = (op == ">" and wanted < value) or (op == "<" and wanted > value) or (op == "" and wanted == value)
	if not holds then return "skip" end
	return false
end

checks.equip = function(element)
	local list = Args(element)
	local slot, item = tonumber(list[1]), tonumber(list[2])
	if not slot then return false end
	local reverse = slot < 0
	local wearing = GetInventoryItemID("player", math.abs(slot))
	local met = (wearing ~= nil and (item == nil or item == wearing)) ~= reverse
	if element.text then return true, met end
	if met then return "skip" end
	return false
end

-- Bags and gold

checks.money = function(element)
	local op, amount = element.args:match("^%s*([<>])%s*([%d.]+)")
	amount = tonumber(amount)
	if not amount then return false end
	local rich = Shy.Money() >= amount * 10000
	if rich == (op == ">") then return "skip" end
	return false
end

checks.destroy = function(element)
	local id = Ids(element)[1]
	if not id then return false end
	return true, C_Item.GetItemCount(id) == 0
end

-- We never make you die on purpose, so this always counts as done.
checks.deathskip = function()
	return true, true
end

checks.bankdeposit = function(element)
	for _, id in ipairs(Ids(element)) do
		if C_Item.GetItemCount(id) > 0 then return true, false end
	end
	return true, true
end

-- Away from the bank, the game counts what was in it when you last opened it.
checks.bankwithdraw = function(element)
	if not element.text then return false end
	for _, id in ipairs(Ids(element)) do
		if C_Item.GetItemCount(id, true) > C_Item.GetItemCount(id) then return true, false end
	end
	return true, true
end

-- Skills and casts

checks.skill = function(element)
	local list = Args(element)
	local name = list[1]
	local below, wanted = (list[2] or ""):gsub("%s", ""):match("(<?)(%d+)")
	wanted = tonumber(wanted)
	if not (name and wanted) then return false end
	local level = lib.SkillLevel(name)
	local met = (level >= wanted) ~= (below == "<")
	if tonumber(list[3]) then
		if met then return "skip" end
		return false
	end
	return true, met
end

checks.cast = function(element, env)
	if not element.text then return false end
	return true, env.latched[env.number] == true
end

checks.gossipoption = function(element, env)
	if not element.text then return false end
	return true, env.latched[env.number] == true
end

-- Place and state

checks.subzoneskip = function(element)
	local list = Args(element)
	local flags = tonumber(list[2]) or 0
	if lib.InArea(tonumber(list[1]), flags % 4 >= 2) == (flags % 2 == 0) then return "skip" end
	return false
end

checks.showwhiledead = function()
	if not UnitIsDeadOrGhost("player") then return "skip" end
	return false
end

-- When a cooldown ends, by GetTime(). 0 when there is none, nil when it can't be read (secret in combat).
local function Ends(kind, id)
	local start, duration
	if kind == "spell" then
		local info = C_Spell.GetSpellCooldown(id)
		if info then start, duration = info.startTime, info.duration end
	elseif kind == "item" then
		start, duration = C_Container.GetItemCooldown(id)
	end
	if start == nil or duration == nil or issecretvalue(start) or issecretvalue(duration) then return nil end
	return start + duration
end

checks.cooldown = function(element)
	local list = Args(element)
	local kind, id = list[1], tonumber(list[2])
	local op, amount, unit = (list[3] or ""):match("([<>]?)%s*(%d+%.?%d*)%s*([ms]?)")
	amount = tonumber(amount)
	if not (kind and id and amount) then return false end
	local ends = Ends(kind, id)
	if not ends then return false end
	-- Astral Recall does the same as a hearthstone.
	if kind == "item" and id == HEARTHSTONE and C_SpellBook.IsSpellKnown(ASTRAL_RECALL) then
		local recall = Ends("spell", ASTRAL_RECALL)
		if recall then ends = math.min(ends, recall) end
	end
	local left = math.max(amount * (unit == "m" and 60 or 1), 2)
	local now = GetTime()
	-- ">" hides the step while more than that is left, "<" while less is.
	if op == "<" then
		if now > ends - left then return "skip" end
	elseif now < ends - left then
		return "skip"
	end
	return false
end

checks.aura = function(element)
	local list = Args(element)
	local id = tonumber(list[1])
	if not id or C_Secrets.ShouldAurasBeSecret() then return false end
	local below, amount, stacks = (list[2] or ""):match("(<?)%s*(%d+)([%-%+]?)")
	local reverse = below == "<" or stacks == "-"
	if id < 0 then id, reverse = -id, not reverse end
	amount = tonumber(amount) or 0
	local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
	local found = false
	if aura then
		if stacks == "+" or stacks == "-" then
			found = (aura.applications or 0) >= amount
		else
			found = aura.duration == 0 or aura.expirationTime - GetTime() > amount
		end
	end
	local met = found ~= reverse
	if element.text then return true, met end
	if met then return "skip" end
	return false
end

-- Events

local watching = false   -- a live step checks a cooldown or an aura
local banked = false     -- a live step counts what's in the bank
local TIMED = { cooldown = true, aura = true }
local BANKED = { bankdeposit = true, bankwithdraw = true }
-- The live steps' cooldown and aura parts, and the last answer of each.
local timed = { parts = {}, said = {}, none = {} }

-- Whether an element counts what's in the bank. A collect does with flag 8.
local function Banks(element)
	if BANKED[element.command] then return true end
	if element.command ~= "collect" then return false end
	local flags = tonumber(Args(element)[5]) or 0
	return flags >= 0 and flags % 16 >= 8
end

-- A check's two returns as one number to compare.
local function Said(a, b)
	if a == "skip" then return 2 end
	if a then return b and 3 or 4 end
	return 1
end

-- Whether any of those answers changed. Most cooldown and aura events in a fight change none.
local function TimedChanged()
	local changed = false
	for i, part in ipairs(timed.parts) do
		local now = Said(checks[part.element.command](part.element))
		if timed.said[i] ~= now then timed.said[i], changed = now, true end
	end
	return changed
end

local function Gather(entry)
	for _, part in ipairs(entry.parts) do
		local element = part.element
		if TIMED[element.command] then timed.parts[#timed.parts + 1] = part end
		if Banks(element) then banked = true end
	end
end

-- No event fires when a cooldown ends or an aura runs low, so this looks every 5 seconds while a live step waits on one.
local function Look()
	if watching and TimedChanged() then ns.Refresh() end
end
Look = Shy.Clocked("guide: a cooldown waited on", Look)

Shy:On("SHY_LOGIN", function()
	G.OnLive(function()
		wipe(timed.parts)
		wipe(timed.said)
		banked = false
		for _, entry in ipairs(G.active) do
			Gather(entry)
			for _, ghost in ipairs(entry.ghosts or timed.none) do Gather(ghost) end
		end
		watching = #timed.parts > 0
		TimedChanged()
		if watching and not timed.ticker then
			timed.ticker = C_Timer.NewTicker(5, Look)
		elseif not watching and timed.ticker then
			timed.ticker:Cancel()
			timed.ticker = nil
		end
	end)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "BANKFRAME_OPENED",
		"BANKFRAME_CLOSED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN" }) do
		events:RegisterEvent(event)
	end
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	events:RegisterUnitEvent("UNIT_AURA", "player")
	events:SetScript("OnEvent", function(_, event, _, _, spell)
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			if spell == nil or issecretvalue(spell) then return end
			if HEARTH_CASTS[spell] then G.Happened("hs") end
			G.Latch(function(element)
				if element.command ~= "cast" then return false end
				for _, id in ipairs(Ids(element)) do
					if id == spell then return true end
				end
				return false
			end)
			return
		elseif event == "PLAYER_EQUIPMENT_CHANGED" then
			wipe(worn)
		elseif event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
			if not banked then return end
		elseif event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" or event == "UNIT_AURA" then
			if not (watching and TimedChanged()) then return end
		end
		ns.Refresh()
	end)
end)
