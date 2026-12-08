-- What you stop a cast with, and your finisher: one reading for the family (a nameplate's cast bar, a class's
-- screen light, a unit frame's health bar). What each class has comes from the game's own tables (Data/Stops.lua).
--
--   Shy.Stops.At(class, level) -> list   what a class can have learned by a level, the surest first: each
--                                        { kind = "interrupt" | "silence" | "stun", cd, ids, levels, pet, talent }.
--                                        A stop no trainer teaches (level 0) is left out: only the game says who has it
--   Shy.Stops.Has(class)                 whether the class stops casts at all
--   Shy.Stops.Mine() -> list             yours, known now: each { id, kind, pet }, id your highest rank. A stun
--                                        stands in only while you know no interrupt and no silence
--   Shy.Stops.Ready(id) -> boolean       off cooldown; the global cooldown counts as ready
--   Shy.Stops.State() -> state, id       "now": one of yours can go off this moment; "wait": yours is on cooldown
--                                        (id: the one to wait for); nil: you have none, or can't use it as you stand
--   Shy.Stops.Left(id) -> duration       how long its cooldown still runs, for a text binding; never read
--   Shy.Stops.Watch(owner, on)           keep State fresh while someone shows it: bus SHY_STOPS (state, id) on a change
--
--   Shy.Finisher.At(class, level) -> share, id    the health share a class's finisher opens at (0.2), nil without one
--   Shy.Finisher.Share() -> share, id             yours, known now
--   Shy.Finisher.Lit(unit) -> 0 or 1              whether the unit is in range of it, for SetAlpha: the game may keep
--                                                 the answer, so it is never read. nil without a finisher
--   bus SHY_FINISHER (share)                      you learned it, or lost it
local DATA = Shy.StopsData
local Stops, Finisher = {}, {}
Shy.Stops, Shy.Finisher = Stops, Finisher

local NONE = {}
local TICK = 0.1          -- seconds between looks while a cooldown is waited for
local known = { list = {}, stale = true, share = nil, finisher = nil }
local watch = { owners = {}, count = 0, state = nil, id = nil, wait = 0, ticking = false }

local function Class()
	local class = UnitClassBase("player")
	if issecretvalue(class) then return nil end
	return class
end

local function Bank(entry)
	return entry.pet and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
end

-- The highest rank of an entry you know.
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

-- What you know is read again after the spellbook, your talents or your pet changed.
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

-- Whether it could be pressed as you stand: power, stance, form. A pet's: the pet is there and alive.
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
	-- A cooldown's end is told by no event: looked for. (Shown or hidden by a test of our own, never a value
	-- handed on: the clock has a script, and a frame with one may not be shown by a value the game keeps.)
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
