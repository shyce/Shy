-- Works with the game's nameplate settings (Options > Nameplates).
--
-- Some of them mean the same as one of ours. Those are shared: change one and the other follows. The rest, like
-- Size and Debuff Padding, we only read.
--
--   Game.Sync(db)       takes in what you changed in the game, then writes ours to the game. Out of combat only
--   Game.Heard(name)    call on CVAR_UPDATE. Returns true if it's a setting we use
--   Game.Quiet(fn)      runs fn without counting its changes to shared settings as yours
--   Game.Restore(db)    puts the shared settings back as they were, except those you changed since
--   Game.Forget()       clears the cache. Call it after writing a setting that's only read here
--   Game.Size()         the game's Size compared to its default (1 is the default)
--   Game.Selected()     scale for your target's plate
--   Game.Simple()       scale for a minor mob's plate
--   Game.Rise()         distance from the name to the debuffs above it
--   Game.Cast(part)     whether cast bars show "name", "icon" or "you" (a highlight when you're the target)

local ADDON, ns = ...
local L = ns.Layout

local Game = {}
ns.Game = Game

local THREAT, CAST = "nameplateThreatDisplay", "nameplateCastBarDisplay"
local NPC_AURAS, PLAYER_AURAS = "nameplateEnemyNpcAuraDisplay", "nameplateEnemyPlayerAuraDisplay"
local INFO, AURA_SCALE = "nameplateInfoDisplay", "nameplateAuraScale"
local SIZE, PADDING = "nameplateSize", "nameplateDebuffPadding"

-- A twin links one of our settings to one of the game's:
--   cvar             the game's setting
--   now()            the game's value
--   want(db)         our value, in the same form as now()
--   write(value)     sets the game's
--   take(db, value)  sets ours
-- One cvar can have several twins. BY lists them by cvar.
local TWINS, BY = {}, {}
local function Twin(twin)
	TWINS[#TWINS + 1] = twin
	BY[twin.cvar] = BY[twin.cvar] or {}
	table.insert(BY[twin.cvar], twin)
end

-- Links an on/off setting to db[key]. `bit` is for a cvar that holds several switches. Leave it nil for a "1"/"0" cvar.
-- `yes` and `no` are our values for on and off, true and false if left out.
local function Switch(cvar, bit, key, yes, no)
	if yes == nil then yes, no = true, false end
	Twin({
		cvar = cvar,
		now = bit and function() return C_CVar.GetCVarBitfield(cvar, bit) == true end
			or function() return GetCVar(cvar) == "1" end,
		want = function(db) return db[key] == yes end,
		write = bit and function(on) Shy.SetFlags(cvar, { [bit] = on }) end
			or function(on) SetCVar(cvar, on and "1" or "0") end,
		take = function(db, on) db[key] = on and yes or no end,
	})
end

local threat = Enum.NamePlateThreatDisplay
if threat then
	Switch(THREAT, threat.HealthBarColor, "threat", "auto", "off")
	Switch(THREAT, threat.Progressive, "threatWarn")
end
local cast = Enum.NamePlateCastBarDisplay
if cast then Switch(CAST, cast.SpellTarget, "castTarget") end
-- The game has separate switches for NPCs and players. We have one for both, because a plate's icons can't be set up
-- differently in combat.
local npc, player = Enum.NamePlateEnemyNpcAuraDisplay, Enum.NamePlateEnemyPlayerAuraDisplay
if npc and player then
	Switch(NPC_AURAS, npc.Buffs, "steal")
	Switch(PLAYER_AURAS, player.Buffs, "steal")
	Switch(NPC_AURAS, npc.Debuffs, "auras")
	Switch(PLAYER_AURAS, player.Debuffs, "auras")
	Switch(NPC_AURAS, npc.CrowdControl, "control")
	Switch(PLAYER_AURAS, player.LossOfControl, "control")
end
Switch("nameplateShowFriendlyClassColor", nil, "classColors")
Switch("nameplateUseClassColorForFriendlyPlayerUnitNames", nil, "classColors")
Switch("nameplateShowClassColor", nil, "enemyColors")
Switch("nameplateShowOnlyNameForFriendlyPlayerUnits", nil, "friendPlayers", "name", "bar")

Twin({
	cvar = AURA_SCALE,
	now = function() return tonumber(GetCVar(AURA_SCALE)) end,
	want = function(db) return db.auraSize end,
	write = function(v) SetCVar(AURA_SCALE, tostring(v)) end,
	take = function(db, v)
		if v then db.auraSize = math.max(L.AURA_SCALE.min, math.min(L.AURA_SCALE.max, v)) end
	end,
})

-- Health text. We write the enemies' choice to the game. A change in the game sets it for every kind of plate.
-- The game has no "hurt" (percent only when hurt), so that's written as "percent" and kept when the game says percent.
local info = Enum.NamePlateInfoDisplay
if info then
	local PERCENT, VALUE = info.CurrentHealthPercent, info.CurrentHealthValue
	local WANT = { hurt = "percent", percent = "percent", value = "value", both = "both", off = "off" }
	Twin({
		cvar = INFO,
		now = function()
			local p, v = C_CVar.GetCVarBitfield(INFO, PERCENT) == true, C_CVar.GetCVarBitfield(INFO, VALUE) == true
			if p and v then return "both" end
			return p and "percent" or v and "value" or "off"
		end,
		want = function(db) return WANT[db.health] or "off" end,
		write = function(mode)
			Shy.SetFlags(INFO, { [PERCENT] = mode == "percent" or mode == "both", [VALUE] = mode == "value" or mode == "both" })
		end,
		take = function(db, mode)
			for _, look in ipairs({ db, db.player, db.npc, db.pet }) do
				if type(look) == "table" and not (mode == "percent" and look.health == "hurt") then look.health = mode end
			end
		end,
	})
end

local function Same(a, b)
	if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.001 end
	return a == b
end

-- True while we write, so Heard can tell our changes from yours.
local writing = false

-- Copies the game's value into our settings. It's your choice now, so Restore must leave it alone.
local function Take(db, cvar)
	for _, twin in ipairs(BY[cvar]) do twin.take(db, twin.now()) end
	db.gameWas[cvar] = nil
end

function Game.Sync(db)
	if not db.on then return end
	local seen, was = db.seen, db.gameWas
	for cvar in pairs(BY) do
		local raw = GetCVar(cvar)
		if raw ~= nil and seen[cvar] ~= nil and raw ~= seen[cvar] then Take(db, cvar) end
	end
	writing = true
	for _, twin in ipairs(TWINS) do
		local cvar = twin.cvar
		local raw = GetCVar(cvar)
		if raw ~= nil then
			local want = twin.want(db)
			if not Same(twin.now(), want) then
				-- Our first write, so remember what was there for Restore.
				if seen[cvar] == nil and was[cvar] == nil then was[cvar] = raw end
				twin.write(want)
			end
		end
	end
	writing = false
	for cvar in pairs(BY) do seen[cvar] = GetCVar(cvar) end
end

function Game.Quiet(fn)
	local db = ns.T.db
	local before = {}
	for cvar in pairs(BY) do before[cvar] = GetCVar(cvar) or false end
	writing = true
	fn()
	writing = false
	for cvar in pairs(BY) do
		local raw = GetCVar(cvar)
		if raw ~= nil and raw ~= before[cvar] and db.seen[cvar] ~= nil then db.seen[cvar] = raw end
	end
end

function Game.Restore(db)
	for cvar, raw in pairs(db.gameWas) do
		if GetCVar(cvar) ~= nil and GetCVar(cvar) == db.seen[cvar] then SetCVar(cvar, raw) end
	end
	wipe(db.gameWas)
	wipe(db.seen)
end

-- The settings we only read, kept until one changes.
local cached = {}
function Game.Forget() wipe(cached) end
local SELECTED, SIMPLE = "nameplateSelectedScale", "nameplateSimplifiedScale"
local READ = { [SIZE] = true, [PADDING] = true, [CAST] = true, [SELECTED] = true, [SIMPLE] = true }

-- Returns the setting's value and its default.
local function Number(cvar, fallback)
	return tonumber(GetCVar(cvar)) or fallback, tonumber(C_CVar.GetCVarDefault(cvar)) or fallback
end

function Game.Size()
	local size = cached.size
	if size then return size end
	local scales = NamePlateConstants and NamePlateConstants.NAME_PLATE_SCALES
	local now, default = Number(SIZE, Enum.NamePlateSize and Enum.NamePlateSize.Medium)
	local a, b = scales and scales[now], scales and scales[default]
	size = 1
	if a and b and a ~= b and b.horizontal > 0 then size = a.horizontal / b.horizontal end
	cached.size = size
	return size
end

-- The game's scale, or ours if the game's wouldn't make it bigger.
function Game.Selected()
	local grown = cached.selected
	if not grown then
		grown = tonumber(GetCVar(SELECTED)) or 1
		if grown <= 1 then grown = L.SWELL.target end
		cached.selected = grown
	end
	return grown
end

-- The game's scale, or ours if the game's wouldn't make it smaller.
function Game.Simple()
	local small = cached.simple
	if not small then
		small = tonumber(GetCVar(SIMPLE)) or 1
		if small <= 0 or small >= 1 then small = L.SWELL.small end
		cached.simple = small
	end
	return small
end

function Game.Rise()
	-- L.AURA_RISE isn't cached because the theme can change it.
	local more = cached.rise
	if not more then
		local now, default = Number(PADDING, 0)
		more = now - default
		cached.rise = more
	end
	return math.max(0, L.AURA_RISE + more)
end

local PARTS = cast and { name = cast.SpellName, icon = cast.SpellIcon, you = cast.HighlightWhenCastTarget } or {}
function Game.Cast(part)
	local key = "cast." .. part
	local on = cached[key]
	if on == nil then
		local bit = PARTS[part]
		on = not (bit and GetCVar(CAST) ~= nil) or C_CVar.GetCVarBitfield(CAST, bit) == true
		cached[key] = on
	end
	return on
end

-- After a change in the game's options, plates update on the next frame. The game can write several settings in a row.
local soon = false
local function Again()
	soon = false
	ns.Apply()
end

function Game.Heard(name)
	local read, twin = READ[name], BY[name]
	if not (read or twin) then return false end
	if read then wipe(cached) end
	local db = ns.T.db
	if twin and not writing and db.on and not ns.left then
		Take(db, name)
		db.seen[name] = GetCVar(name)
		if not soon then
			soon = true
			C_Timer.After(0, Again)
		end
	elseif name == CAST then
		ns.Driver.Tell(ns.Cast.Paint)
	elseif read then
		ns.Driver.Relay()
	end
	return true
end
