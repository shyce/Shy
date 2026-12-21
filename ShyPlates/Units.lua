-- Unit reads for a plate. A plate reads through a "reader": this table.
--
-- Secret values (per UnitDocumentation.lua): health, name, class, threat, raid mark, casts and UnitIsUnit
-- can be secret; level, classification, attackability, reaction, tapped and UnitIsPlayer cannot.
-- Readers return a secret untouched with a flag; the plate passes it to a setter or leaves the piece out.

local ADDON, ns = ...
local L = ns.Layout
local C = L.COLORS

local U = {}
ns.Units = U

function ns.Secret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end
local Secret = ns.Secret

-- Curves: let the game evaluate a secret value for us

local curves
function ns.Curves()
	if curves then return curves end
	-- 1 while any health is missing, 0 at full (ShyCore's, shared with the hover plate).
	curves = { hurt = Shy.UI.HurtCurve() }
	return curves
end

-- 0 below the i-th of `count` points, 1 from it on.
local comboCurves = {}
function ns.ComboCurve(i, count)
	if not comboCurves[i] then
		local curve = C_CurveUtil.CreateCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		local at = (i - 0.5) / count
		curve:AddPoint(0, 0)
		curve:AddPoint(at - 0.001, 0)
		curve:AddPoint(at, 1)
		curve:AddPoint(1, 1)
		comboCurves[i] = curve
	end
	return comboCurves[i]
end

-- Identity

function U.Exists(unit)
	return UnitExists(unit)
end

-- On this client UnitName returns first name and surname. Returns `name, isSecret`, and for a player with a surname
-- the surname too and `true` (both: a plain flag to test, the surname may be secret). The plate formats the two
-- together and never joins them: a joined name would be a new string for every player who comes (Plate:UpdateName).
function U.Name(unit)
	local name, surname = UnitName(unit)
	if Secret(name, surname) then
		local player = UnitIsPlayer(unit)
		if not Secret(player) and player and (Secret(surname) or (surname ~= nil and surname ~= "")) then
			return name, true, surname, true
		end
		return name, true
	end
	if name and surname and surname ~= "" and UnitIsPlayer(unit) then return name, false, surname, true end
	return name or "", false
end

function U.IsPlayer(unit)
	return UnitIsPlayer(unit) and true or false
end

-- A player's guild: `name, yours, isSecret`; no name for none. A secret name is not handed on (whether there is
-- one at all can't be told): the plate keeps the last it read (Plate:Guild).
function U.Guild(unit)
	local guild = GetGuildInfo(unit)
	if Secret(guild) then return nil, false, true end
	if not guild or guild == "" then return nil, false, false end
	local yours = UnitIsInMyGuild(unit)
	return guild, not Secret(yours) and yours == true, false
end

-- The unit's GUID, or nil while the game keeps it secret.
function U.Guid(unit)
	local guid = UnitGUID(unit)
	if guid == nil or Secret(guid) then return nil end
	return guid
end

function U.CanAttack(unit)
	return UnitCanAttack("player", unit) and true or false
end

-- A player who can attack you now: an enemy in a contested zone on a PvP server, one flagged as you are, a duel. One
-- the game keeps secret is taken as one who can.
function U.Threatens(unit)
	if not U.IsPlayer(unit) then return false end
	local can = UnitCanAttack(unit, "player")
	if Secret(can) then return true end
	return can and true or false
end

-- An NPC that is neither friend nor foe and that you can't fight, as a goblin port's guards.
function U.Bystander(unit)
	return not UnitPlayerControlled(unit) and U.Stance(unit) == "neutral" and not U.CanAttack(unit)
end

-- "hostile", "neutral" or "friendly".
-- A player or pet of the other faction: no friend, even while you can't attack them (no PvP flag on either of you).
local function Foreign(unit)
	local theirs, mine = UnitFactionGroup(unit), UnitFactionGroup("player")
	if Secret(theirs) or Secret(mine) or not theirs or not mine then return false end
	return theirs ~= mine
end

function U.Stance(unit)
	if UnitIsPlayer(unit) or UnitPlayerControlled(unit) then
		-- Red while they can fight you (flagged); the other faction unflagged is yellow, as the game has it.
		if UnitCanAttack("player", unit) then return "hostile" end
		if Foreign(unit) then return "neutral" end
		return "friendly"
	end
	local reaction = UnitReaction(unit, "player")
	if not reaction or reaction >= 5 then return "friendly" end
	if reaction == 4 then return "neutral" end
	return "hostile"
end

-- The crest of a player's PvP flag (Shy.UI.PvPCrest), or nil.
function U.Crest(unit)
	return Shy.UI.PvPCrest(unit)
end

function U.Tapped(unit)
	return not UnitPlayerControlled(unit) and UnitIsTapDenied(unit) and true or false
end

-- 0 for a hidden level (a boss, or far above the player).
function U.Level(unit)
	local level = UnitEffectiveLevel(unit)
	if not level or level <= 0 then return 0 end
	return level
end

function U.LevelColor(level)
	local color = GetCreatureDifficultyColor(level)
	return color.r, color.g, color.b
end

-- "boss", "rareelite", "elite", "rare" or nil (Shy.UI.UnitRank: a boss the game says is one, whatever its class).
function U.Rank(unit)
	return Shy.UI.UnitRank(unit)
end

-- The class, and so the color, can be secret: pass the result straight to a color setter. A plain class's is the
-- theme's, asked of the game once a class.
function U.ClassColor(unit)
	local _, class = UnitClass(unit)
	if Secret(class) then
		local color = C_ClassColor.GetClassColor(class)
		if not Secret(color) and color then return color.r, color.g, color.b end
		return nil
	end
	return Shy.Theme.ClassRGB(class)
end

function U.Fighting(unit)
	return UnitAffectingCombat(unit) and true or false
end

-- UnitIsUnit can be secret: returns `value, isSecret`.
local function Same(unit, other)
	local same = UnitIsUnit(unit, other)
	if Secret(same) then return same, true end
	return same and true or false, false
end

function U.IsTarget(unit) return Same(unit, "target") end
function U.IsFocus(unit) return Same(unit, "focus") end
function U.IsMouseover(unit) return Same(unit, "mouseover") end

-- Health

-- Health and max may be secret, so the bar gets both raw. `smooth`: interpolation, or nil for immediate.
function U.FillHealth(bar, unit, smooth)
	local max = UnitHealthMax(unit)
	if not Secret(max) and max == 0 then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
	else
		bar:SetMinMaxValues(0, max)
		bar:SetValue(UnitHealth(unit), smooth)
	end
end

-- Health percent evaluated through `curve`; nil gives 0 to 100.
function U.HealthThrough(unit, curve)
	return UnitHealthPercent(unit, true, curve or CurveConstants.ScaleTo100)
end

function U.HealthValue(unit)
	return AbbreviateNumbers(UnitHealth(unit))
end

-- Your finisher: the health share it opens at (nil: you know none), and whether the unit is under it, as 1 or 0
-- for SetAlpha. The game may keep that answer: it is handed over, never read.
function U.Finisher()
	return (Shy.Finisher.Share())
end

function U.Finish(unit, share)
	return Shy.Finisher.Lit(unit, share)
end

-- Threat, in a group only: Shy.Threat's answer (`margin, fighting, tanking, flip`; ShyCore/Core.lua).
function U.Threat(unit, mode)
	return Shy.Threat(unit, mode)
end

-- What your damage over time still has to deal (ShyDots): each spell's share, oldest first, as
-- { school, coming }, and the total; nil when nothing is coming.
function U.Breakdown(unit)
	local dots = Shy.addons.Dots
	if not dots or not dots:IsOn() then return nil end
	return dots:BreakdownOn(unit)
end

-- The segments and the check's meter get the unit's health raw: it can be secret (Doom.lua). Each segment
-- is one spell's share over the most health, the last also what more than them have; the meter the whole
-- over the health left. Returns how many segments are in use.
function U.FillDoom(doom, unit, list, total)
	local max, hp = UnitHealthMax(unit), UnitHealth(unit)
	local dead = not Secret(max) and max == 0
	local segs = doom.segs
	local used = math.min(#list, #segs)
	for i = 1, used do
		local coming = list[i].coming
		if i == used then
			for j = used + 1, #list do coming = coming + list[j].coming end
		end
		local seg = segs[i]
		if dead then
			seg:SetMinMaxValues(0, 1)
			seg:SetValue(0)
		else
			seg:SetMinMaxValues(0, max)
			seg:SetValue(coming)
		end
	end
	if dead then
		doom.meter:SetMinMaxValues(0, 1)
		doom.meter:SetValue(0)
	else
		doom.meter:SetMinMaxValues(0, hp)
		doom.meter:SetValue(total)
	end
	return used
end

-- Marks

-- `index, isThere`; the index may be secret.
function U.RaidMark(unit)
	local index = GetRaidTargetIndex(unit)
	if Secret(index) then return index, true end
	return index, index ~= nil
end

-- The line the game writes under a unit's name: the second tooltip line unless that is its level. `text, isSecret`.
local LEVEL_LINE = TOOLTIP_UNIT_LEVEL:match("^(.-)%%s") or ""
-- (The game builds a whole tooltip to answer: its own clock, so the monitor says what it costs a crowd.)
local Under = Shy.Clocked("plates: the line under a name, read off its tooltip", function(unit)
	local data = C_TooltipInfo.GetUnit(unit)
	local line = data and data.lines and data.lines[2]
	local text = line and line.leftText
	if Secret(text) then return nil, true end
	if text and text ~= "" and not (LEVEL_LINE ~= "" and text:sub(1, #LEVEL_LINE) == LEVEL_LINE) then return text, false end
	return nil, false
end)

-- An NPC's title. Cached per name: bounded at TITLES entries and cleared on memory cleanup.
local TITLES = 1000
local titles, held = {}, 0

function U.Title(unit, name)
	if Secret(name) or name == "" or UnitIsPlayer(unit) then return nil end
	local title = titles[name]
	if title == nil then
		local text, secret = Under(unit)
		if secret then return nil end
		title = text or false
		if held >= TITLES then
			wipe(titles)
			held = 0
		end
		titles[name] = title
		held = held + 1
	end
	return title or nil
end

-- Whether U.Title answers an NPC's name without building a tooltip.
function U.TitleKnown(name)
	return Secret(name) or name == "" or titles[name] ~= nil
end

if Shy.Memory then
	Shy.Memory.Cache("NPC titles on nameplates", function()
		wipe(titles)
		held = 0
	end, function() return held end)
end

-- Minions

-- A player's pet, totem or guardian (a minion, as the game's own nameplates tell one): "mine" for yours, "theirs"
-- for anyone else's, nil for any other unit. Whether it is yours can be secret: it is then taken for another's.
function U.Minion(unit)
	local minion = UnitIsMinion(unit)
	if Secret(minion) or not minion then return nil end
	local mine = UnitIsOwnerOrControllerOfUnit("player", unit)
	if not Secret(mine) and mine then return "mine" end
	return "theirs"
end

-- Whether a tank is there to hold things for your pet: a dungeon or a raid, or a tank by role in your group. Looked
-- up at most once a second.
local tanked = { at = -1, is = false }
function U.Tanked()
	local now = GetTime()
	if now - tanked.at < 1 then return tanked.is end
	tanked.at, tanked.is = now, false
	local _, kind = IsInInstance()
	if kind == "party" or kind == "raid" then
		tanked.is = true
	elseif IsInGroup() then
		local raid = IsInRaid()
		for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
			local role = UnitGroupRolesAssigned((raid and "raid" or "party") .. i)
			if not Secret(role) and role == "TANK" then tanked.is = true end
		end
	end
	return tanked.is
end

-- How your pet stands with what it fights (Shy.Holds: 1 as it should be, 0 trouble): the pet against its own
-- target. On its own with you it is the tank: held, down through slipping as your threat closes on its, to lost.
-- With a tank there (U.Tanked) it is the other way round: fine while it is far from pulling, trouble when it has
-- what it fights. nil when it fights nothing (the game has no answer for a target that is no foe of its). In a
-- fight the game keeps the standing to itself: then `nil, has, flip`, whether it has what it fights (a boolean of
-- the game's, for a setter that takes one) and whether that means trouble (a tank is there).
-- Cached "<unit>target" token strings for nameplate/pet units to avoid repeated string concatenation.
local TARGET_OF = {}
local function TargetOf(unit)
	local mob = TARGET_OF[unit]
	if not mob then
		mob = unit .. "target"
		TARGET_OF[unit] = mob
	end
	return mob
end

function U.PetHold(unit)
	local mob = TargetOf(unit)
	local there = UnitExists(mob)
	if Secret(there) or not there then return nil end
	local tanked = U.Tanked()
	local margin, has = Shy.Holds(unit, mob, tanked)
	return margin, has, tanked
end

-- How near the pull is on what your pet fights, where the game keeps that to itself: a number of the game's own
-- (0 far off, 100 at the pull), for a bar to be given and never read, as the threat meter gives its bars theirs.
-- Yours, while your pet is the one to hold it (how near you are to taking it); your pet's, with a tank there.
-- nil when it fights nothing, isn't your pet, or the game does tell (the bar's color then says it: U.Color).
function U.PetNear(unit, db)
	if not (db.ownPet and db.threat ~= "off") or U.Minion(unit) ~= "mine" then return nil end
	local mob = TargetOf(unit)
	local there = UnitExists(mob)
	if Secret(there) or not there then return nil end
	local _, _, near = UnitDetailedThreatSituation(U.Tanked() and unit or "player", mob)
	if Secret(near) then return near end
	return nil
end

-- Minion owner line ("<Player>'s Pet"): returns `line, isSecret`. Cached by non-secret GUID
-- (including `false` when no owner line is present, cleared on UNIT_NAME_UPDATE via U.ForgetOwner)
-- to avoid repeated C_TooltipInfo.GetUnit allocations in busy cities.
local owners, owned = {}, 0
function U.Owner(unit)
	local guid = UnitGUID(unit)
	if guid == nil or Secret(guid) then return Under(unit) end
	local line = owners[guid]
	if line ~= nil then return line or nil, false end
	local secret
	line, secret = Under(unit)
	if secret then return nil, true end
	if owned >= TITLES then
		wipe(owners)
		owned = 0
	end
	owners[guid] = line or false
	owned = owned + 1
	return line, false
end

-- Clears a cached minion owner entry when the unit's name updates (the owner line may arrive late).
function U.ForgetOwner(guid)
	if guid and not Secret(guid) and owners[guid] ~= nil then
		owners[guid] = nil
		owned = math.max(0, owned - 1)
	end
end

-- Whether U.Owner answers without building a tooltip.
function U.OwnerKnown(unit)
	local guid = UnitGUID(unit)
	return guid ~= nil and not Secret(guid) and owners[guid] ~= nil
end

if Shy.Memory then
	Shy.Memory.Cache("Pets' owners on nameplates", function()
		wipe(owners)
		owned = 0
	end, function() return owned end)
end

-- True while the game draws a minion's nameplate smaller itself (its "simplified nameplates" setting, which its
-- own frame tells the nameplate): what stands on it is then smaller already.
function U.Simplified()
	return C_CVar.GetCVarBitfield("nameplateSimplifiedTypes", Enum.NamePlateSimplifiedType.Minion) == true
end

-- Combo points on the target: `points, source`. The count can be secret.

function U.Combo()
	local source = UnitHasVehicleUI("player") and "vehicle" or "player"
	return GetComboPoints(source, "target"), source
end

-- True while the player uses energy (rogue, cat form) and can attack the unit.
function U.BuildsCombo(unit)
	return UnitPowerType("player") == Enum.PowerType.Energy and UnitCanAttack("player", unit) and true or false
end

function U.ComboLit(source, i, count)
	return UnitPowerPercent(source, Enum.PowerType.ComboPoints, false, ns.ComboCurve(i, count))
end

-- Health bar color: `r, g, b`, possibly secret (class color, or a threat the game keeps to a boolean), so for
-- a color setter only. A fourth result is the threat margin behind a plain threat color (Plate.lua glides
-- between margins and lights the bar when a tank's hold becomes secure).

function U.Color(unit, db, reader)
	reader = reader or U
	if reader.Tapped(unit) then return C.tapped[1], C.tapped[2], C.tapped[3] end
	local stance = reader.Stance(unit)
	local margin, fighting, tanking, inverted = nil, false, nil, false
	if stance ~= "friendly" then
		margin, fighting, tanking, inverted = reader.Threat(unit, db.threat)
	end
	-- Your own pet's bar: how well it holds what it fights.
	if stance == "friendly" and db.ownPet and db.threat ~= "off" and reader.PetHold and reader.Minion(unit) == "mine" then
		local has, flip
		margin, has, flip = reader.PetHold(unit)
		if margin == nil and (Secret(has) or has ~= nil) then tanking, inverted = has, flip end
	end
	if margin == "theirs" then return C.theirs[1], C.theirs[2], C.theirs[3] end
	if margin then
		local r, g, b = L.ThreatColor(margin)
		return r, g, b, margin
	end
	if Secret(tanking) or tanking ~= nil then
		local yes, no = C.held, C.lost
		if inverted then yes, no = no, yes end
		local Pick = C_CurveUtil.EvaluateColorValueFromBoolean
		return Pick(tanking, yes[1], no[1]), Pick(tanking, yes[2], no[2]), Pick(tanking, yes[3], no[3])
	end
	-- (A friend's bar in their class color; an enemy player's is red, their class in their name: red is always a foe.
	-- Unless enemies' bars are in class color too: the game's Nameplate Class Color, Enemy Players.)
	local colored = (stance == "friendly" and db.classColors) or (stance ~= "friendly" and db.enemyColors)
	if colored and reader.IsPlayer(unit) then
		local r, g, b = reader.ClassColor(unit)
		if Secret(r) or r then return r, g, b end
	end
	-- A neutral creature in combat with you counts as hostile.
	if stance == "neutral" and fighting then stance = "hostile" end
	local c = C[stance]
	return c[1], c[2], c[3]
end
