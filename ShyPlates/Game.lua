-- The game's own nameplate settings (Options > Nameplates) and the plates. Where a plate setting and one of the
-- game's say the same thing, they are one setting: a change in either place shows in both. The game's settings with
-- no row here are read as they are: its Size, what its cast bars say, the room under its debuffs.
--
--   Game.Sync(db)       out of a fight, while the plates are on (Driver's Settings): a shared setting changed in the
--                       game since it was last read is taken in, then the plates' values are written to the game
--   Game.Heard(name)    CVAR_UPDATE: true when the setting is one the plates read. A shared one changed by someone
--                       else is taken in, and the plates are laid out again a frame later
--   Game.Quiet(fn)      what fn changes in the shared settings isn't yours (another addon handing them back)
--   Game.Restore(db)    Shy.Leave: each shared setting as it was before the plates, unless you changed it since
--   Game.Forget()       a row here wrote one of the settings read as they are: read again
--   Game.Size()         the game's Size as a share of its default: every plate is that much bigger or smaller
--   Game.Selected()     how much your target's plate grows: the game's scale for it, or ours where it has none
--   Game.Simple()       how small a minor mob's plate is, the same way
--   Game.Rise()         how far the debuff row stands over the name, with the game's Debuff Padding past its default
--   Game.Cast(part)     whether the game's Cast Bar Information shows a part: "name" | "icon" | "you"

local ADDON, ns = ...
local L = ns.Layout

local Game = {}
ns.Game = Game

local THREAT, CAST = "nameplateThreatDisplay", "nameplateCastBarDisplay"
local NPC_AURAS, PLAYER_AURAS = "nameplateEnemyNpcAuraDisplay", "nameplateEnemyPlayerAuraDisplay"
local INFO, AURA_SCALE = "nameplateInfoDisplay", "nameplateAuraScale"
local SIZE, PADDING = "nameplateSize", "nameplateDebuffPadding"

-- Each shared setting: the game's name (`cvar`), what the game reads now (`now`), what the plates want (`want`),
-- how the plates' value is written (`write`) and how the game's is taken in (`take`).
local TWINS, BY = {}, {}
local function Twin(twin)
	TWINS[#TWINS + 1] = twin
	BY[twin.cvar] = BY[twin.cvar] or {}
	table.insert(BY[twin.cvar], twin)
end

-- A game switch twinned with db[key]: one of several packed in one setting (`bit`), or a setting of its own
-- ("1" / "0"). `yes` is the plate value that means on, `no` the one off takes in (true and false unless given).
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

-- (A game build without a setting's switches has no twin for them.)
local threat = Enum.NamePlateThreatDisplay
if threat then
	-- Health Bar Color: the plates' threat colors. Progressive: the light just before a mob changes hands.
	Switch(THREAT, threat.HealthBarColor, "threat", "auto", "off")
	Switch(THREAT, threat.Progressive, "threatWarn")
end
local cast = Enum.NamePlateCastBarDisplay
if cast then Switch(CAST, cast.SpellTarget, "castTarget") end
-- Buffs, your debuffs and crowd control: one switch each for every enemy (a plate's row can't change in a fight),
-- so the game's NPC and player settings move together.
local npc, player = Enum.NamePlateEnemyNpcAuraDisplay, Enum.NamePlateEnemyPlayerAuraDisplay
if npc and player then
	Switch(NPC_AURAS, npc.Buffs, "steal")
	Switch(PLAYER_AURAS, player.Buffs, "steal")
	Switch(NPC_AURAS, npc.Debuffs, "auras")
	Switch(PLAYER_AURAS, player.Debuffs, "auras")
	Switch(NPC_AURAS, npc.CrowdControl, "control")
	Switch(PLAYER_AURAS, player.LossOfControl, "control")
end
-- Class colors: friends' bars and names, and enemy players' bars.
Switch("nameplateShowFriendlyClassColor", nil, "classColors")
Switch("nameplateUseClassColorForFriendlyPlayerUnitNames", nil, "classColors")
Switch("nameplateShowClassColor", nil, "enemyColors")
Switch("nameplateShowOnlyNameForFriendlyPlayerUnits", nil, "friendPlayers", "name", "bar")

-- Buff/Debuff Scale: the icons' size.
Twin({
	cvar = AURA_SCALE,
	now = function() return tonumber(GetCVar(AURA_SCALE)) end,
	want = function(db) return db.auraSize end,
	write = function(v) SetCVar(AURA_SCALE, tostring(v)) end,
	take = function(db, v)
		if v then db.auraSize = math.max(L.AURA_SCALE.min, math.min(L.AURA_SCALE.max, v)) end
	end,
})

-- Nameplate Information: the health text. The game's one setting is an enemy's; taken in, it is every kind's.
-- Percent when hurt is a percent to the game, and stays as it is when the game says percent.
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

-- Our own writes are told back by the game (CVAR_UPDATE): not a change of yours.
local writing = false

-- Every twin of a setting takes the game's value in. It's yours now: Leave keeps it.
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
				-- (The first time: what the game had is kept for Leave.)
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

-- The settings read as they are, kept until the game says one changed (or a row here wrote one: Game.Forget).
local cached = {}
function Game.Forget() wipe(cached) end
local SELECTED, SIMPLE = "nameplateSelectedScale", "nameplateSimplifiedScale"
local READ = { [SIZE] = true, [PADDING] = true, [CAST] = true, [SELECTED] = true, [SIMPLE] = true }

-- A number setting against its default (the game's own, else `fallback`).
local function Number(cvar, fallback)
	return tonumber(GetCVar(cvar)) or fallback, tonumber(C_CVar.GetCVarDefault(cvar)) or fallback
end

function Game.Size()
	local size = cached.size
	if size then return size end
	local scales = NamePlateConstants and NamePlateConstants.NAME_PLATE_SCALES
	local now, default = Number(SIZE, Enum.NamePlateSize and Enum.NamePlateSize.Medium)
	local a, b = scales and scales[now], scales and scales[default]
	size = (a and b and b.horizontal > 0) and a.horizontal / b.horizontal or 1
	if size == 1 then size = 1 end   -- (as it is: the plates' sizes stay whole numbers where they were)
	cached.size = size
	return size
end

function Game.Selected()
	local grown = cached.selected
	if not grown then
		grown = tonumber(GetCVar(SELECTED)) or 1
		if grown <= 1 then grown = L.SWELL.target end
		cached.selected = grown
	end
	return grown
end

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
	-- (The game's part is kept; ours is read each time, since a nameplate style may set it.)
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

-- A shared setting changed by someone else: taken in, and the plates laid out again once the game is done
-- writing it (it may write one switch at a time).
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
