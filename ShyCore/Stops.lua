-- Your interrupts ("stops"), and your finisher: the spell that only works on low health targets, like Execute.
-- The spells of each class are in Data/Stops.lua.
--
--   Shy.Stops.At(class, level) -> list   what a class can have learned by a level, best first. Each
--                                        { kind = "interrupt" | "silence" | "stun", cd, ids, levels, pet, talent }.
--                                        Leaves out spells that aren't trained or talents (level 0 in the data).
--   Shy.Stops.Has(class)                 whether the class has any
--   Shy.Stops.Mine() -> list             the ones you know: { id, kind, pet } each, id being your highest rank. Stuns
--                                        are only listed if you have no interrupt or silence.
--   Shy.Stops.Ready(id) -> boolean       off cooldown (the global cooldown is ignored)
--   Shy.Stops.State() -> state, id       "now": you can use this one now. "wait": it's on cooldown. nil: you have
--                                        none, or can't use it right now (no power, wrong stance)
--   Shy.Stops.Left(id) -> duration       a duration object for its cooldown. May be secret: only pass it to a widget.
--   Shy.Stops.Watch(owner, on)           while anyone watches, bus SHY_STOPS (state, id) fires when State changes
--
--   Shy.Finisher.At(class, level) -> share, id    the health a class's finisher works below (0.2 is 20%), or nil
--   Shy.Finisher.Share() -> share, id             the same for you, or nil if you don't know one
--   Shy.Finisher.Lit(unit[, share]) -> 0 or 1     1 if the unit is low enough. May be secret, so only pass it to
--                                                 SetAlpha. nil without a finisher
--   bus SHY_FINISHER (share)                      you learned or lost it
local DATA = Shy.StopsData
local Stops, Finisher = {}, {}
Shy.Stops, Shy.Finisher = Stops, Finisher

local NONE = {}
local TICK = 0.1          -- seconds between checks while waiting for a cooldown
-- stale: read the spellbook again before use. finisher: its spell ID.
local known = { list = {}, stale = true, share = nil, finisher = nil }
-- wait: seconds since the last check. ticking: the clock frame is running.
local watch = { owners = {}, count = 0, state = nil, id = nil, wait = 0, ticking = false }

local function Class()
	local class = UnitClassBase("player")
	if issecretvalue(class) then return nil end
	return class
end

local function Bank(entry)
	return entry.pet and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
end

-- The spell ID of the highest rank you know, or nil.
local function Rank(entry)
	local bank = Bank(entry)
	for i = #entry.ids, 1, -1 do
		local has = C_SpellBook.IsSpellKnown(entry.ids[i], bank)
		if not issecretvalue(has) and has then return entry.ids[i] end
	end
end

function Stops.Has(class)
	return DATA.stops[class] ~= nil
end

function Stops.At(class, level)
	local out = {}
	for _, entry in ipairs(DATA.stops[class] or NONE) do
		local first = entry.levels[1]
		if first > 0 and first <= level then out[#out + 1] = entry end
	end
	return out
end

function Finisher.At(class, level)
	local entry = DATA.finishers[class]
	if not entry then return nil end
	local id
	for i, at in ipairs(entry.levels) do
		if at <= level then id = entry.ids[i] end
	end
	if id then return entry.under / 100, id end
end

-- Refills known.list, reusing its tables. Relies on the data listing stuns last.
local function Learn()
	known.stale = false
	local list, n, sure = known.list, 0, false
	local class = Class()
	for _, entry in ipairs(DATA.stops[class] or NONE) do
		local id = Rank(entry)
		if id and (entry.kind ~= "stun" or not sure) then
			n = n + 1
			local mine = list[n] or {}
			mine.id, mine.kind, mine.pet = id, entry.kind, entry.pet or false
			list[n] = mine
			if entry.kind ~= "stun" then sure = true end
		end
	end
	for i = n + 1, #list do list[i] = nil end
	local finisher = DATA.finishers[class]
	local id = finisher and Rank(finisher) or nil
	local share = id and finisher.under / 100 or nil
	known.finisher = id
	if share ~= known.share then
		known.share = share
		Shy:Fire("SHY_FINISHER", share)
	end
end

function Stops.Mine()
	if known.stale then Learn() end
	return known.list
end

function Finisher.Share()
	if known.stale then Learn() end
	return known.share, known.finisher
end

-- A curve that turns a health percent into 1 at or below `share` and 0 above it. Health can be secret, so the game
-- has to do the comparison.
local curves = {}
local function Curve(share)
	local curve = curves[share]
	if not curve then
		curve = C_CurveUtil.CreateCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		curve:AddPoint(0, 1)
		curve:AddPoint(share, 1)
		curve:AddPoint(share + 0.001, 0)
		curve:AddPoint(1, 0)
		curves[share] = curve
	end
	return curve
end

function Finisher.Lit(unit, share)
	share = share or Finisher.Share()
	if not share then return nil end
	return UnitHealthPercent(unit, true, Curve(share))
end

function Stops.Ready(id)
	local cd = C_Spell.GetSpellCooldown(id)
	if not cd or not cd.isActive or cd.isOnGCD then return true end
	local start, duration = cd.startTime, cd.duration
	if issecretvalue(start) or issecretvalue(duration) then return false end
	return start + duration - GetTime() < 0.25
end

-- Whether you have the power and stance for it. For a pet's spell, whether the pet is alive.
local function Usable(mine)
	if mine.pet then
		local dead = UnitIsDead("pet")
		return UnitExists("pet") and not (not issecretvalue(dead) and dead)
	end
	local usable = C_Spell.IsSpellUsable(mine.id)
	return issecretvalue(usable) or usable == true
end

local function Read()
	local wait
	for _, mine in ipairs(Stops.Mine()) do
		local ready = Stops.Ready(mine.id)
		if ready and Usable(mine) then return "now", mine.id end
		if not ready and not wait then wait = mine.id end
	end
	if wait then return "wait", wait end
	return nil, nil
end

function Stops.State()
	if watch.count > 0 then return watch.state, watch.id end
	return Read()
end

function Stops.Left(id)
	return C_Spell.GetSpellCooldownDuration(id, true)
end

local ears, clock = CreateFrame("Frame"), CreateFrame("Frame")
clock:Hide()

local function Look()
	local state, id = Read()
	-- No event fires when a cooldown ends, so check on a timer. Show and Hide, not SetShown: `clock` has a script, and
	-- such a frame can't be shown with a value that might be secret.
	local tick = watch.count > 0 and state == "wait"
	if tick ~= watch.ticking then
		watch.ticking = tick
		if tick then clock:Show() else clock:Hide() end
	end
	if state == watch.state and id == watch.id then return end
	watch.state, watch.id = state, id
	Shy:Fire("SHY_STOPS", state, id)
end

clock:SetScript("OnUpdate", Shy.Clocked("stops: a cooldown waited for", function(_, elapsed)
	watch.wait = watch.wait + elapsed
	if watch.wait < TICK then return end
	watch.wait = 0
	Look()
end))
ears:SetScript("OnEvent", Shy.Clocked("stops: what you stop a cast with", Look))

local EVENTS = { "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PET_BAR_UPDATE_COOLDOWN" }
function Stops.Watch(owner, on)
	on = on and true or nil
	if watch.owners[owner] == on then return end
	watch.owners[owner] = on
	watch.count = watch.count + (on and 1 or -1)
	if watch.count == 1 and on then
		for _, event in ipairs(EVENTS) do ears:RegisterEvent(event) end
		watch.state, watch.id = nil, nil
		Look()
	elseif watch.count == 0 then
		ears:UnregisterAllEvents()
		clock:Hide()
		watch.state, watch.id, watch.ticking = nil, nil, false
	end
end

local function Changed()
	known.stale = true
	Learn()
	if watch.count > 0 then Look() end
end
Shy:On("SHY_SPELLS", Changed)
Shy:On("SHY_LOGIN", Changed)
local pets = CreateFrame("Frame")
pets:RegisterUnitEvent("UNIT_PET", "player")
pets:SetScript("OnEvent", Shy.Clocked("stops: your pet changed", Changed))
