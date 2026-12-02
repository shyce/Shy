-- The game's glows on a frame wearing the game's own art (Plate:DressGame), as its frames show them: the whole
-- frame's flash in the threat color while you, your target or your pet hold threat (with the game's threat warning
-- on); your frame's glow round the portrait and the name, red while you attack, gold while you rest; your pet's
-- added glow, red while it attacks. The two glows pulse as the game's do. Each where the game lays it (L.GAME_ART).
-- An answer the game keeps secret leaves the flash as it was.

local ADDON, ns = ...
local L, Units = ns.Layout, ns.Units
local Secret = Units.Secret

local G = {}
ns.Glow = G

-- The pulse, as the game's: the alpha from LOW to HIGH and back, SPAN seconds each way (out of 255).
local PULSE = { span = 0.5, low = 55, high = 255, rate = 400 }
local ATTACK, REST = { 1, 0, 0 }, { 1, 0.88, 0.25 }

local dressed = {}   -- plate -> true while it wears the glows
local attacking, petAttacking = false, false

-- A glow's texture where the game lays it: on the game frame's middle (`center`: off it), or from its top left.
local function Place(t, plate, def, art, k)
	local info = C_Texture.GetAtlasInfo(def[1])
	if not info then return false end
	t:SetAtlas(def[1])
	t:SetSize(info.width * k, info.height * k)
	t:ClearAllPoints()
	if def.center then
		local x = art.frame[1] / 2 - art.at[1] + def.center[1]
		local y = -(art.frame[2] / 2 - art.at[2]) + def.center[2]
		plate:At(t, "CENTER", x * k, y * k)
	else
		plate:At(t, "TOPLEFT", (def[2] - art.at[1]) * k, -(def[3] - art.at[2]) * k)
	end
	return true
end

-- The game's threat standing this frame shows: yours against your target on your target's frame, else the unit's own.
-- nil while it can't be told.
local function Threat(plate)
	local status
	if plate.kind == "target" then
		status = UnitThreatSituation("player", "target")
	else
		status = UnitThreatSituation(plate.unit)
	end
	if Secret(status) then return nil end
	return status or 0
end

local pulse = CreateFrame("Frame")
pulse.counter, pulse.sign = 0, -1

-- Every shown glow's alpha, as the game counts it.
local function Pulse(_, elapsed)
	local counter = pulse.counter + elapsed
	if counter > PULSE.span then pulse.sign = -pulse.sign end
	counter = math.fmod(counter, PULSE.span)
	pulse.counter = counter
	local value = pulse.sign == 1 and (PULSE.low + counter * PULSE.rate) or (PULSE.high - counter * PULSE.rate)
	local alpha = value / PULSE.high
	for plate in pairs(dressed) do
		local status = plate.glow.status
		if status:IsShown() then status:SetAlpha(alpha) end
	end
end

-- The pulse runs only while a glow shows.
local function Beat()
	local any = false
	for plate in pairs(dressed) do
		if plate.glow.status:IsShown() then any = true end
	end
	pulse:SetScript("OnUpdate", any and Pulse or nil)
end

-- A plate's glows as things stand.
function G.Update(plate)
	local g = plate.glow
	if not (g and dressed[plate]) then return end
	local unit = plate.unit
	if g.hasFlash then
		local live = unit and UnitExists(unit) and IsThreatWarningEnabled()
		local dead = live and Shy.UI.UnitDead(unit, true)
		if not live or (not Secret(dead) and dead) then
			g.flash:Hide()
		else
			local status = Threat(plate)
			if status ~= nil then
				if status > 0 then
					g.flash:SetVertexColor(GetThreatStatusColor(status))
					g.flash:Show()
				else
					g.flash:Hide()
				end
			end
		end
	end
	if g.hasStatus then
		local color
		if plate.kind == "player" then
			color = attacking and ATTACK or (IsResting() and REST) or nil
		elseif plate.kind == "pet" then
			color = petAttacking and ATTACK or nil
		end
		if color then g.status:SetVertexColor(color[1], color[2], color[3]) end
		g.status:SetShown(color ~= nil)
	end
	Beat()
end

-- Dressed in the game's glows while the frame wears its art (`art`, its L.GAME_ART; k of ours a unit of the game's),
-- else none.
function G.Dress(plate, framed, art, k)
	local g = plate.glow
	if framed and art and (art.flash or art.status) and plate.gameHolder then
		if not g then
			g = {}
			plate.glow = g
			g.flash = plate.gameHolder:CreateTexture(nil, "OVERLAY", nil, 1)
			g.status = plate.gameHolder:CreateTexture(nil, "OVERLAY", nil, 2)
			g.flash:Hide()
			g.status:Hide()
		end
		g.hasFlash = art.flash ~= nil and Place(g.flash, plate, art.flash, art, k)
		g.hasStatus = art.status ~= nil and Place(g.status, plate, art.status, art, k)
		g.status:SetBlendMode(art.status and art.status.add and "ADD" or "BLEND")
		if not g.hasFlash then g.flash:Hide() end
		if not g.hasStatus then g.status:Hide() end
		dressed[plate] = true
		G.Update(plate)
	elseif g then
		dressed[plate] = nil
		g.flash:Hide()
		g.status:Hide()
		Beat()
	end
end

local function All()
	for plate in pairs(dressed) do G.Update(plate) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("PLAYER_ENTER_COMBAT")
events:RegisterEvent("PLAYER_LEAVE_COMBAT")
events:RegisterEvent("PLAYER_UPDATE_RESTING")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
events:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
events:RegisterEvent("PET_ATTACK_START")
events:RegisterEvent("PET_ATTACK_STOP")
events:RegisterUnitEvent("UNIT_PET", "player")
events:SetScript("OnEvent", Shy.Clocked("ShyFrames glow", function(_, event)
	if event == "PLAYER_ENTER_COMBAT" then
		attacking = true
	elseif event == "PLAYER_LEAVE_COMBAT" or event == "PLAYER_ENTERING_WORLD" then
		attacking = false
		if event == "PLAYER_ENTERING_WORLD" then petAttacking = false end
	elseif event == "PET_ATTACK_START" then
		petAttacking = true
	elseif event == "PET_ATTACK_STOP" or event == "UNIT_PET" then
		petAttacking = false
	end
	All()
end))
