-- ShyWarrior: lights an ability's own icon in the cooldown manager (or its action button) while it is open
-- (Openings.lua), times your shout and lights it when it's due (Shout.lua), and a light round the screen in
-- your look (Light.lua) for full rage and threat, with an alarm when a mob turns off you (Threat.lua), and lays
-- your keys out once for every level (Keys.lua). Sunder Armor and your shouts' times are the
-- cooldown manager's tracked bars (ShyCore's lineups). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyWarrior\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Warrior",
	category = "combat",
	icon = MEDIA .. "ShyWarrior",
	smallIcon = MEDIA .. "ShyWarriorSmall",
	savedVariables = "ShyWarriorDB",
	share = { settings = "openings rage shout threat" },   -- what a code of your setup carries
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {
		openings = { shown = true, interrupt = true, charge = true, sound = false },
		shout = { shown = true, battle = true, commanding = true, warnSeconds = 20 },
		rage = { shown = true, from = 0.8 },   -- the light rises from this share of your rage
		-- (How you are read, and the aggro sound, are the family's: Shy.ThreatRole, Shy.ThreatSound.)
		threat = { glow = true, strength = 0.7, alarm = true },
	},
})
ns.T = T
ns.MEDIA = MEDIA

ns.isWarrior = select(2, UnitClass("player")) == "WARRIOR"

-- The highest rank of an ability you know, or nil. Kept until your spells change.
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

-- Whether the stance you stand in lets you use it; else the name of the first stance that does.
function ns.Stance(key)
	local need = ns.spells[key].stances
	if #need == 0 then return true end
	local form = GetShapeshiftFormID()
	for _, f in ipairs(need) do
		if f == form then return true end
	end
	return false, C_Spell.GetSpellName(ns.stances[need[1]])
end

-- Off cooldown, as far as the game will say: the global cooldown counts as ready, and a cooldown the game
-- keeps secret in a fight is taken as ready too.
function ns.Ready(id)
	local cd = C_Spell.GetSpellCooldown(id)
	if not cd or cd.isOnGCD or not cd.isActive then return true end
	local start, duration = cd.startTime, cd.duration
	if issecretvalue(start) or issecretvalue(duration) then return true end
	return start + duration - GetTime() < 0.25
end

-- Whether you are the tank: as the family reads you (Shy.ThreatRole: the pick, else your role), and with no role
-- to go by, Defensive Stance says so.
function ns.IsTank() return Shy.ThreatRole() == "tank" end
if ns.isWarrior then
	Shy.TankHint(function() return GetShapeshiftFormID() == ns.forms.defensive end)
end

-- Each module adds a refresh function; any option change calls them all.
ns.refreshers = {}
function ns.Refresh()
	for _, fn in ipairs(ns.refreshers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLoad()
	-- How you were read, and the alarm's sound, were this addon's own before the family had one of each: carried
	-- over once.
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
	Shy:On("SHY_SPELLS", Learned)   -- (the spellbook, said by ShyCore only when it really changed)
	ns.SetupOpenings()
	ns.SetupShout()
	ns.SetupThreat()
	if ns.SetupKeys then ns.SetupKeys() end
end

if ns.isWarrior then
	T:Command("light", "show the threat light from held to lost", function()
		if ns.Threat then ns.Threat.Try() end
	end)
	if Shy.Keys then
		T:Command("keys", "lay out your keys and macros, for every level", function(rest) ns.Keys.Run(rest) end)
		T:Command("keys force", "lay out every key, even ones you kept or moved", function() ns.Keys.Run("force") end)
	end
end
