-- Your threat on your target as a number on its plate.
--
-- It comes from ShyThreat, so it always matches the threat meter. Without ShyThreat, or where the game hides threat
-- (bosses), there's no number. If the mob is on you it's your lead over the next player. Otherwise it's how close you
-- are to pulling it, where 100 pulls.

local ADDON, ns = ...
local P = ns.Plate

local Threat = {}
ns.Threat = Threat

local EVERY = 0.25   -- seconds between updates

local function Meter()
	local meter = Shy.addons.Threat
	if meter and meter.Rows and meter.Mob then return meter end
end

local function Wanted()
	return ns.T:IsOn() and ns.T.db.threatText == true and Meter() ~= nil and IsInGroup()
end

-- nil when there's nothing to show. The meter can follow a mob that isn't your target.
local function Number()
	local meter = Meter()
	if not meter or meter:Mob() ~= "target" then return nil end
	local rows = meter:Rows()
	for i = 1, #rows do
		local row = rows[i]
		if row.me then
			-- Doing math on a secret value is an error.
			local lead, scaled = row.lead, row.scaled
			if issecretvalue(lead) or issecretvalue(scaled) then return nil end
			if row.holder and type(lead) == "number" then return math.floor(lead + 0.5) end
			if row.readable and type(scaled) == "number" then return math.floor(scaled + 0.5) end
			return nil
		end
	end
end

-- plate.locked means it's your target. Every other plate loses its number.
local function Write(number)
	for plate in pairs(P.all) do
		local mine = number ~= nil and plate.locked and plate.unit ~= nil and plate.mode == "full" and not plate.sample
		local say = mine and number or nil
		if plate.threatSaid ~= say and not plate.sample then
			plate.threatSaid = say
			if say then plate:ThreatWords():SetFormattedText("%d%%", say) end
			if plate.threatText then plate.threatText:SetShown(say ~= nil) end
			plate:NameEnd()   -- cuts a name on the bar short so it doesn't run into the number
		end
	end
end

local driver = CreateFrame("Frame")
driver:Hide()
local wait = 0
driver:SetScript("OnUpdate", Shy.Clocked("plates: your threat as a number", function(_, elapsed)
	wait = wait - elapsed
	if wait > 0 then return end
	wait = EVERY
	Write(Number())
end))

-- Starts or stops the updates.
--
-- `on` is set to a plain true or false because a value from the game can be secret, and a frame with a script can't be
-- shown or hidden by one.
local fighting = false
function Threat.Apply()
	local on = false
	if Wanted() and (fighting or InCombatLockdown()) then on = true end
	if on == driver:IsShown() then return end
	if on then driver:Show() else driver:Hide() end
	wait = 0
	if not on then Write(nil) end
end

local ears = CreateFrame("Frame")
ears:RegisterEvent("PLAYER_REGEN_DISABLED")
ears:RegisterEvent("PLAYER_REGEN_ENABLED")
ears:RegisterEvent("GROUP_ROSTER_UPDATE")
ears:SetScript("OnEvent", Shy.Clocked("plates: a fight or a group, for your threat's number", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then fighting = true elseif event == "PLAYER_REGEN_ENABLED" then fighting = false end
	Threat.Apply()
end))
ns.OnApply(Threat.Apply)
