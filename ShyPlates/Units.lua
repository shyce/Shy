-- Everything a plate asks the game about a unit. A plate uses this table as its `reader`. Sample plates have another
-- one with the same functions (Test.lua).
--
-- The game can return a unit's health, name, class, threat, raid mark, casts and UnitIsUnit as secret values. You can
-- pass those to a setter but not compare or test them. Where that can happen, the function also returns `isSecret`.
-- Level, classification, reaction, UnitCanAttack, UnitIsPlayer and tapped are never secret.

local ADDON, ns = ...
local L = ns.Layout
local C = L.COLORS

local U = {}
ns.Units = U

-- True if any of the values is secret.
function ns.Secret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end
local Secret = ns.Secret

-- Curves
--
-- The game can run a secret value through a curve and give back an opacity, so we never have to read the value.

local curves
function ns.Curves()
	if curves then return curves end
	-- 0 at full health, 1 when any is missing.
	curves = { hurt = Shy.UI.HurtCurve() }
	return curves
end

-- For the i-th of `count` combo points: 1 if you have it, 0 if not.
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

-- Returns `name, isSecret`, and for a player with a surname also `surname, true`. Test that last flag, not the surname,
-- which can be secret. Don't join the two names: that makes a new string for every player you pass.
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

-- Returns `name, isYourGuild, isSecret`. The name is nil for no guild, and also when it's secret.
function U.Guild(unit)
	local guild = GetGuildInfo(unit)
	if Secret(guild) then return nil, false, true end
	if not guild or guild == "" then return nil, false, false end
	local yours = UnitIsInMyGuild(unit)
	return guild, not Secret(yours) and yours == true, false
end

-- nil if it's secret.
function U.Guid(unit)
	local guid = UnitGUID(unit)
	if guid == nil or Secret(guid) then return nil end
	return guid
end

function U.CanAttack(unit)
	return UnitCanAttack("player", unit) and true or false
end

-- A player who can attack you right now. If the game won't say, assume they can.
function U.Threatens(unit)
	if not U.IsPlayer(unit) then return false end
	local can = UnitCanAttack(unit, "player")
	if Secret(can) then return true end
	return can and true or false
end

-- A neutral NPC you can't attack, like a guard in a goblin town.
function U.Bystander(unit)
	return not UnitPlayerControlled(unit) and U.Stance(unit) == "neutral" and not U.CanAttack(unit)
end

-- From the other faction.
local function Foreign(unit)
	local theirs, mine = UnitFactionGroup(unit), UnitFactionGroup("player")
	if Secret(theirs) or Secret(mine) or not theirs or not mine then return false end
	return theirs ~= mine
end

-- Returns "hostile", "neutral" or "friendly".
function U.Stance(unit)
	if UnitIsPlayer(unit) or UnitPlayerControlled(unit) then
		-- Players of the other faction are neutral until you can attack them, as on the game's nameplates.
		if UnitCanAttack("player", unit) then return "hostile" end
		if Foreign(unit) then return "neutral" end
		return "friendly"
	end
	local reaction = UnitReaction(unit, "player")
	if not reaction or reaction >= 5 then return "friendly" end
	if reaction == 4 then return "neutral" end
	return "hostile"
end

-- The crest for a player flagged for PvP, or nil.
function U.Crest(unit)
	return Shy.UI.PvPCrest(unit)
end

function U.Tapped(unit)
	return not UnitPlayerControlled(unit) and UnitIsTapDenied(unit) and true or false
end

-- 0 if the level is hidden (bosses and units far above you).
function U.Level(unit)
	local level = UnitEffectiveLevel(unit)
	if not level or level <= 0 then return 0 end
	return level
end

function U.LevelColor(level)
	local color = GetCreatureDifficultyColor(level)
	-- The client's grey for mobs that give no experience is 0.5, too dark for small digits over the world.
	if color.r == color.g and color.g == color.b then return math.max(color.r, 0.7), math.max(color.g, 0.7), math.max(color.b, 0.7) end
	return color.r, color.g, color.b
end

-- Returns "boss", "rareelite", "elite", "rare" or nil.
function U.Rank(unit)
	return Shy.UI.UnitRank(unit)
end

-- A pet, totem, guardian or weak mob. The game's nameplates use the same test.
function U.Minor(unit)
	if U.Minion(unit) then return true end
	local class = UnitClassification(unit)
	return not Secret(class) and class == "minus"
end

-- Returns `r, g, b`. They can be secret, so pass them straight to a color setter.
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

-- Returns `value, isSecret`.
local function Same(unit, other)
	local same = UnitIsUnit(unit, other)
	if Secret(same) then return same, true end
	return same and true or false, false
end

function U.IsTarget(unit) return Same(unit, "target") end
function U.IsFocus(unit) return Same(unit, "focus") end
function U.IsMouseover(unit) return Same(unit, "mouseover") end

-- Health

-- `smooth` is an Enum.StatusBarInterpolation. nil sets the bar at once.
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

-- Health run through `curve`. Without one you get the percent, 0 to 100. Can be secret.
function U.HealthThrough(unit, curve)
	return UnitHealthPercent(unit, true, curve or CurveConstants.ScaleTo100)
end

function U.HealthValue(unit)
	return AbbreviateNumbers(UnitHealth(unit))
end

-- The health your finisher works at, from 0 to 1. nil if you don't have one.
function U.Finisher()
	return (Shy.Finisher.Share())
end

-- 1 if the unit's health is under `share`, else 0. Can be secret, so only use it for SetAlpha.
function U.Finish(unit, share)
	return Shy.Finisher.Lit(unit, share)
end

-- Returns `margin, fighting, tanking, flip`. See Shy.Threat in ShyCore. No margin outside a group.
function U.Threat(unit, mode)
	return Shy.Threat(unit, mode)
end

-- The damage your DoTs have left to do, from ShyDots. Returns a list of { school, coming }, oldest first, and the
-- total. nil if there's none.
function U.Breakdown(unit)
	local dots = Shy.addons.Dots
	if not dots or not dots:IsOn() then return nil end
	return dots:BreakdownOn(unit)
end

-- Marks

-- Returns `index, hasMark`. The index can be secret, so test hasMark.
function U.RaidMark(unit)
	local index = GetRaidTargetIndex(unit)
	if Secret(index) then return index, true end
	return index, index ~= nil
end

-- Returns `text, isSecret` for the line under a unit's name in its tooltip. That's the second line, unless it's the
-- level. Slow, because the game builds a whole tooltip for it. Cache the result.
local LEVEL_LINE = TOOLTIP_UNIT_LEVEL:match("^(.-)%%s") or ""
local Under = Shy.Clocked("plates: the line under a name, read off its tooltip", function(unit)
	local data = C_TooltipInfo.GetUnit(unit)
	local line = data and data.lines and data.lines[2]
	local text = line and line.leftText
	if Secret(text) then return nil, true end
	if text and text ~= "" and not (LEVEL_LINE ~= "" and text:sub(1, #LEVEL_LINE) == LEVEL_LINE) then return text, false end
	return nil, false
end)

-- The most titles, and the most owner lines, to keep.
local TITLES = 1000
-- By NPC name. false means it has no title.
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

-- True if U.Title won't have to build a tooltip.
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

-- For a pet, totem or guardian: "mine" or "theirs". nil for anything else. It's "theirs" if the game hides whose it is.
function U.Minion(unit)
	local minion = UnitIsMinion(unit)
	if Secret(minion) or not minion then return nil end
	local mine = UnitIsOwnerOrControllerOfUnit("player", unit)
	if not Secret(mine) and mine then return "mine" end
	return "theirs"
end

-- Returns `line, isSecret` for a minion's owner line ("<Player>'s Pet"). Cached by GUID, with false for no line. A GUID
-- that's secret isn't cached.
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

-- Call this when the unit's name updates. The owner line can arrive late.
function U.ForgetOwner(guid)
	if guid and not Secret(guid) and owners[guid] ~= nil then
		owners[guid] = nil
		owned = math.max(0, owned - 1)
	end
end

-- True if U.Owner won't have to build a tooltip.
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

-- True if the game's Simplify Nameplates is on for minions. Their nameplates, and everything on them, are smaller then.
function U.Simplified()
	return C_CVar.GetCVarBitfield("nameplateSimplifiedTypes", Enum.NamePlateSimplifiedType.Minion) == true
end

-- Combo points

-- Returns `points, source` for your target. The points can be secret. `source` is "player", or "vehicle" in one.
function U.Combo()
	local source = UnitHasVehicleUI("player") and "vehicle" or "player"
	return GetComboPoints(source, "target"), source
end

-- True if you use energy (rogue or cat form) and can attack the unit.
function U.BuildsCombo(unit)
	return UnitPowerType("player") == Enum.PowerType.Energy and UnitCanAttack("player", unit) and true or false
end

-- Opacity for the i-th combo point, 1 if you have it. Can be secret.
function U.ComboLit(source, i, count)
	return UnitPowerPercent(source, Enum.PowerType.ComboPoints, false, ns.ComboCurve(i, count))
end

-- Health bar color

-- Returns `r, g, b, margin, tanking, flip`. The last three are what Shy.Threat gave, if the color came from threat. The
-- color and `tanking` can be secret, so pass them straight to a setter.
function U.Color(unit, db, reader)
	reader = reader or U
	if reader.Tapped(unit) then return C.tapped[1], C.tapped[2], C.tapped[3] end
	local stance = reader.Stance(unit)
	local margin, fighting, tanking, inverted = nil, false, nil, false
	if stance ~= "friendly" then
		margin, fighting, tanking, inverted = reader.Threat(unit, db.threat)
	end
	if margin == "theirs" then return C.theirs[1], C.theirs[2], C.theirs[3] end
	if margin then
		local r, g, b = L.ThreatColor(margin, not inverted)
		return r, g, b, margin
	end
	-- No margin, only whether you're tanking. That can be secret, so the game picks the color.
	if Secret(tanking) or tanking ~= nil then
		local yes, no = C.tanked, C.lost
		if inverted then yes, no = C.lost, C.held end
		local Pick = C_CurveUtil.EvaluateColorValueFromBoolean
		return Pick(tanking, yes[1], no[1]), Pick(tanking, yes[2], no[2]), Pick(tanking, yes[3], no[3]), nil, tanking, inverted
	end
	local colored = (stance == "friendly" and db.classColors) or (stance ~= "friendly" and db.enemyColors)
	if colored and reader.IsPlayer(unit) then
		local r, g, b = reader.ClassColor(unit)
		if Secret(r) or r then return r, g, b end
	end
	-- A neutral mob fighting you is red.
	if stance == "neutral" and fighting then stance = "hostile" end
	local c = C[stance]
	return c[1], c[2], c[3]
end
