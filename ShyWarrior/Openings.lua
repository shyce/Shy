-- Openings: while an ability is there to be used, its own icon in the cooldown manager lights up in your color,
-- a frame and a sheen across it; one the cooldown manager doesn't show (Raging Blow, or one taken off it) lights
-- on the action bar instead. Execute, Overpower, Revenge, Victory Rush and Raging Blow as the game makes them
-- usable; Overpower also for a few seconds after your target dodges, framed in gold with the stance it needs
-- when you stand in another; Pummel or Shield Bash while your target casts something you can interrupt;
-- Charge or Intercept while your target is in reach; Taunt in red when a mob you were tanking turns to someone
-- else (Threat.lua calls ns.Openings.Aggro). Only what the game answers in a fight is asked: whether a spell is
-- usable and in range, never an aura. The light itself is the family's (Shy.Alerts): this says what is lit.

local ADDON, ns = ...
local T = ns.T
local Alerts = Shy.Alerts

local O = {}
ns.Openings = O

local DODGE = 5              -- seconds Overpower stays open after a dodge
local AGGRO = 8              -- seconds the Taunt cue stays at most
local EVERY = 0.15           -- seconds between looks while a target is there (range changes with no event)
local ORDER = 10             -- a warrior's lights come before an alert's on the same icon
local KEYS = { "execute", "overpower", "revenge", "victoryRush", "ragingBlow", "pummel", "shieldBash",
	"charge", "intercept", "taunt", "mockingBlow", "battleShout", "commandingShout" }
local FALLBACK_STOPS = { "shieldBash", "pummel" }
local REACH_KEYS = { "charge", "intercept" }
local AGGRO_KEYS = { "taunt", "mockingBlow" }
local OPENING_KEYS = { "execute", "revenge", "victoryRush", "ragingBlow" }

local lit = {}               -- key -> { look = "open" | "stance" | "aggro", note } while it should light
local litPool = {}           -- reused per-key light records
local was = {}               -- key -> true for what lit at the last look (for the sound)
local stopKeys = {}          -- scratch list for interrupt spell keys
local byID = {}              -- any rank's spell ID -> key
for _, key in ipairs(KEYS) do
	litPool[key] = {}
	for _, id in ipairs(ns.spells[key].ranks) do byID[id] = key end
end
local dodgedAt = 0
local aggro                  -- { at } while a mob you tanked has turned
local driver

local function Enemy()
	return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
end

local function Usable(id)
	return C_Spell.IsSpellUsable(id) == true
end

-- What should light now, into `lit`.
local function Light(key, look, note)
	local slot = litPool[key]
	if not slot then
		slot = {}
		litPool[key] = slot
	end
	slot.look, slot.note = look, note
	lit[key] = slot
end

-- What you interrupt with, as keys: the family's one reading of what a class stops a cast with (Shy.Stops), the
-- one with the longer cooldown first. A core from before it had that reading: the two it always was.
local function Stops()
	local mine = Shy.Stops and Shy.Stops.Mine()
	if not mine then return FALLBACK_STOPS, #FALLBACK_STOPS end
	local n = 0
	for i = #mine, 1, -1 do
		local key = byID[mine[i].id]
		if key then
			n = n + 1
			stopKeys[n] = key
		end
	end
	return stopKeys, n
end

local function Interrupt()
	local name, _, _, _, _, _, _, notInterruptible = UnitCastingInfo("target")
	if name == nil then
		local channel, _, _, _, _, _, chNot = UnitChannelInfo("target")
		name, notInterruptible = channel, chNot
	end
	if name == nil or issecretvalue(name) or issecretvalue(notInterruptible) or notInterruptible then return end
	local fallbackKey, fallbackStance
	local keys, count = Stops()
	for i = 1, count do
		local key = keys[i]
		local id = ns.Known(key)
		if id and ns.Ready(id) then
			if Usable(id) then return Light(key, "open") end
			local fits, stance = ns.Stance(key)
			if not fits and not fallbackKey then fallbackKey, fallbackStance = key, stance end
		end
	end
	if fallbackKey then Light(fallbackKey, "stance", fallbackStance) end
end

local function Reach()
	for _, key in ipairs(REACH_KEYS) do
		local id = ns.Known(key)
		if id and Usable(id) and ns.Ready(id) and C_Spell.IsSpellInRange(id, "target") == true then
			return Light(key, "open")
		end
	end
end

local function Aggro()
	if not aggro then return end
	if GetTime() - aggro.at > AGGRO then
		aggro = nil
		return
	end
	for _, key in ipairs(AGGRO_KEYS) do
		local id = ns.Known(key)
		if id and ns.Ready(id) then return Light(key, "aggro") end
	end
end

local function Opening(key, dodge)
	local id = ns.Known(key)
	if not id or not ns.Ready(id) then return end
	if Usable(id) then return Light(key, "open") end
	if dodge and GetTime() - dodgedAt < DODGE then
		local fits, stance = ns.Stance(key)
		if not fits then Light(key, "stance", stance) end
	end
end

local function Ask()
	wipe(lit)
	Aggro()
	for _, key in ipairs(ns.Shout.Wanted()) do Light(key, "open") end
	if not T.db.openings.shown or not Enemy() then return end
	if T.db.openings.interrupt then Interrupt() end
	for _, key in ipairs(OPENING_KEYS) do Opening(key) end
	Opening("overpower", true)
	if T.db.openings.charge then Reach() end
end

local function Update()
	Ask()
	local came = false
	for key, light in pairs(lit) do
		if light.look == "open" and not was[key] then came = true end
	end
	wipe(was)
	for key, light in pairs(lit) do was[key] = light.look == "open" end
	if came and T.db.openings.sound then Alerts.Play("ding") end
	Alerts.Paint()
end
O.Update = Update

-- What lights now, for the tests and the report: key -> look.
function O.Lit()
	local out = {}
	for key, light in pairs(lit) do out[key] = light.look end
	return out
end

-- A mob you were tanking has turned (or, with false, you have it back).
function O.Aggro(lost)
	aggro = lost and { at = GetTime() } or nil
	Update()
	if aggro and driver then driver:Wake() end
end

local function Watching()
	return aggro ~= nil or Enemy()
end

local function Tick()
	Update()
	return Watching()
end

function ns.SetupOpenings()
	local host = CreateFrame("Frame")
	driver = Shy.Driver(host, "openings: a look while targeting", Tick, false, EVERY)
	if not Watching() then driver:Rest() end

	local lamp = Alerts.Lamp({ order = ORDER, key = function(id) return byID[id] end,
		placed = function(shown) ns.Shout.Placed(shown) end })
	lamp.lit = lit

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN",
		"UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ACTIONBAR_SLOT_CHANGED" }) do
		events:RegisterEvent(event)
	end
	events:RegisterUnitEvent("UNIT_COMBAT", "target")
	for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
		events:RegisterUnitEvent(event, "target")
	end
	events:SetScript("OnEvent", function(_, event, arg, action)
		if event == "UNIT_COMBAT" then
			if issecretvalue(action) or action ~= "DODGE" then return end
			dodgedAt = GetTime()
		elseif event == "PLAYER_TARGET_CHANGED" then
			dodgedAt = 0
		end
		Update()
		if Watching() then driver:Wake() else driver:Rest() end
	end)
	table.insert(ns.refreshers, Update)
	Update()
end
