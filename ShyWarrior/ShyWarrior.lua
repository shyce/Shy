-- ShyWarrior: lights abilities while you can use them (Openings.lua), times your shout (Shout.lua), and lights the
-- screen's edge for full rage and threat (Light.lua, Threat.lua). Lays your keys out for every level (Keys.lua).
-- Sunder Armor and your shout times are bars in the cooldown manager (ShyCore's lineups). Loads only for warriors.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyWarrior\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Warrior",
	category = "combat",
	icon = MEDIA .. "ShyWarrior",
	smallIcon = MEDIA .. "ShyWarriorSmall",
	savedVariables = "ShyWarriorDB",
	share = { settings = "openings rage shout threat" },   -- what a setup code carries
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {
		openings = { shown = true, interrupt = true, charge = true, sound = false },
		shout = { shown = true, battle = true, commanding = true, warnSeconds = 20 },
		rage = { shown = true, from = 0.8 },   -- the share of your rage where the light starts
		-- The threat role and aggro sound live in ShyCore (Shy.ThreatRole, Shy.ThreatSound).
		threat = { glow = true, strength = 0.7, alarm = true },
	},
})
ns.T = T
ns.MEDIA = MEDIA

ns.isWarrior = select(2, UnitClass("player")) == "WARRIOR"

-- Returns the highest rank you know, or nil. Cached until your spells change.
local known = {}
function ns.Known(key)
	local id = known[key]
	if id == nil then
		id = false
		local spell = ns.spells[key]
		for i = #(spell and spell.ranks or {}), 1, -1 do
			if C_SpellBook.IsSpellKnown(spell.ranks[i]) then
				id = spell.ranks[i]
				break
			end
		end
		known[key] = id
	end
	return id or nil
end

-- Returns true if your stance allows it. Else false and the name of the first stance that does.
function ns.Stance(key)
	local need = ns.spells[key].stances
	if #need == 0 then return true end
	local form = GetShapeshiftFormID()
	for _, f in ipairs(need) do
		if f == form then return true end
	end
	return false, C_Spell.GetSpellName(ns.stances[need[1]])
end

-- Returns true when off cooldown. The global cooldown counts as ready. So does a cooldown kept secret in combat.
function ns.Ready(id)
	local cd = C_Spell.GetSpellCooldown(id)
	if not cd or cd.isOnGCD or not cd.isActive then return true end
	local start, duration = cd.startTime, cd.duration
	if issecretvalue(start) or issecretvalue(duration) then return true end
	return start + duration - GetTime() < 0.25
end

-- Shy.ThreatRole reads your pick, else your group role. With no role at all, Defensive Stance says you tank.
function ns.IsTank() return Shy.ThreatRole() == "tank" end
if ns.isWarrior then
	Shy.TankHint(function() return GetShapeshiftFormID() == ns.forms.defensive end)
end

-- Each module adds a refresh function. Any option change calls them all.
ns.refreshers = {}
function ns.Refresh()
	for _, fn in ipairs(ns.refreshers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLoad()
	-- The threat role and alarm sound used to be saved here. Hand them to ShyCore once.
	local threat = self.db.threat
	Shy.AdoptThreatRole(threat.role)
	if threat.sound == false then Shy.SetThreatSound(false) end
	threat.role, threat.sound = nil, nil
end

function T:OnLogin()
	if not ns.isWarrior then return end
	local spells = CreateFrame("Frame")
	spells:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
	local function Learned()
		wipe(known)
		ns.Refresh()
	end
	spells:SetScript("OnEvent", Learned)
	Shy:On("SHY_SPELLS", Learned)   -- ShyCore fires it only when the spellbook really changed
	ns.SetupOpenings()
	ns.SetupShout()
	ns.SetupThreat()
end

if ns.isWarrior then
	T:Command("light", "preview the light for rage and threat", function()
		if ns.Threat then ns.Threat.Try() end
	end)
end
