-- Status glows on your frame and your pet's (ns.Glow). Gold while you rest, red while you or your pet attack.
-- In the game's art (Plate:DressGame, L.GAME_ART) the game's glows sit where its frames lay them.
-- There the frame also flashes the threat color. A secret threat answer leaves the flash as it was.
-- In our look the light sits behind the frame, round a ringed portrait or else the housing.

local ADDON, ns = ...
local T, L, Units = ns.T, ns.Layout, ns.Units
local Secret = Units.Secret
local UI = Shy.UI

local G = {}
ns.Glow = G

local dressed = {}   -- plate -> "game" or "look" while it wears the glows
local attacking, petAttacking = false, false

-- Places a glow texture where the game does. `center` offsets from the game frame's middle. Otherwise it goes from
-- the top left, or the top right when the art is flipped (L.GameArt).
local function Place(t, plate, def, art, k)
	local width, height = ns.Layout.AtlasSize(def[1])
	if not width then return false end
	ns.Plate.Turn(t, art.flip)
	t:SetAtlas(def[1])
	t:SetSize(width * k, height * k)
	t:ClearAllPoints()
	local y = -(def[3] or 0) + art.at[2]
	if def.center then
		local x = art.frame[1] / 2 - art.at[1] + (art.flip and -def.center[1] or def.center[1])
		y = -(art.frame[2] / 2 - art.at[2]) + def.center[2]
		plate:At(t, "CENTER", x * k, y * k)
	elseif art.flip then
		plate:At(t, "TOPRIGHT", (art.frame[1] - def[2] - art.at[1]) * k, y * k)
	else
		plate:At(t, "TOPLEFT", (def[2] - art.at[1]) * k, y * k)
	end
	return true
end

-- Threat on this frame: yours against your target on the target frame, else the unit's own. nil while secret.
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

function G.State(plate)
	if not T.db.glow then return nil end
	local colors = UI.colors
	if plate.kind == "player" then
		if attacking then return colors.fight end
		local resting = IsResting()
		if not Secret(resting) and resting then return colors.rest end
	elseif plate.kind == "pet" then
		if petAttacking then return colors.fight end
	end
	return nil
end

-- Set only when the state or portrait changes. G.Dress resets it with the frame.
local function Light(plate, color)
	local box = plate.portrait
	local round = color and box and box.ringed and box.col:IsShown() and box.side or false
	if plate.lit == color and plate.litRound == round then return end
	plate.lit, plate.litRound = color, round
	UI.StatusCircle(plate.house, box and box.col, round or 0, round and color or nil)
	UI.StatusHalo(plate.house, not round and color or nil)
end

function G.Update(plate)
	local worn = dressed[plate]
	if not worn then return end
	local color = G.State(plate)
	if worn == "look" then
		Light(plate, color)
		return
	end
	local g, unit = plate.glow, plate.unit
	if g.hasFlash then
		local live = unit and UnitExists(unit) and IsThreatWarningEnabled()
		local dead = live and UI.UnitDead(unit, true)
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
	-- 1 keeps the game's art at its own strength.
	UI.StatusPulse(g.status, g.hasStatus and color or nil, 1)
end

-- Uses the game's glows while the frame wears its art (`art` from L.GAME_ART, `k` our units per game unit).
-- Otherwise our look's light, on frames with a state to show (yours and your pet's).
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
		if dressed[plate] == "look" then Light(plate, nil) end
		dressed[plate] = "game"
	else
		if g then
			g.flash:Hide()
			UI.StatusPulse(g.status, nil)
		end
		dressed[plate] = (plate.kind == "player" or plate.kind == "pet") and "look" or nil
		plate.lit = false   -- so Light sets it again
	end
	G.Update(plate)
end

function G.All()
	for plate in pairs(dressed) do G.Update(plate) end
end
local All = G.All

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
