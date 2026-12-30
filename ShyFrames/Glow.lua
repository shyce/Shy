-- Status glows on your frame and your pet's (ns.Glow). Gold while you rest, red while you or your pet attack.
-- In the game's art (Plate:DressGame, L.GAME_ART) the game's glows sit where its frames lay them.
-- There the frame also lights in the game's threat color, by the game's rules: yellow, orange, then red while the
-- unit holds a mob. Your target, focus and the bosses show your threat on them. Your pet's shows in our look too, and is green
-- while it tanks, its attack glow with it, unless your group has a tank: then red, as the game's. A secret threat
-- answer leaves the light as it was.
-- In our look the light sits behind the frame, round a ringed portrait or else the housing. The pet's name is never
-- lit.

local ADDON, ns = ...
local T, L, Units = ns.T, ns.Layout, ns.Units
local Secret = Units.Secret
local UI = Shy.UI

local G = {}
ns.Glow = G

local dressed = {}   -- plate -> "game" or "look" while it wears the glows
local attacking, petAttacking = false, false
local tanked = false   -- someone else in your group is the tank (Tanked)
local TANKING = 3                       -- the game's threat status for the one it hits, well ahead
local HELD = Shy.Theme.THREAT.held      -- green: your pet has it
local FOES = { target = true, focus = true, boss = true }   -- frames that show your threat on their unit
local SWAPS = { UNIT_PET = "pet", PLAYER_TARGET_CHANGED = "target", PLAYER_FOCUS_CHANGED = "focus",
	INSTANCE_ENCOUNTER_ENGAGE_UNIT = "boss" }
local ROSTER = { PLAYER_ENTERING_WORLD = true, GROUP_ROSTER_UPDATE = true, PLAYER_ROLES_ASSIGNED = true }
local CUT = { circle = "CircleMask", solid = "Interface\\Buttons\\WHITE8X8", clamp = "CLAMPTOBLACKADDITIVE" }

-- Places a glow texture where the game does. `center` offsets from the game frame's middle. Otherwise it goes from
-- the top left, or the top right when the art is flipped (L.GameArt).
local function Place(t, plate, def, art, k)
	local width, height = ns.Layout.AtlasSize(def[1])
	if not width then return false end
	ns.Plate.Turn(t, art.flip)
	ns.Layout.SetAtlas(t, def[1], art.flip)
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

-- Cuts your pet's glows to the ring and the bars (`lit` in L.GAME_ART), so its name stays unlit. Each glow is two
-- textures, because one mask can't hold both shapes.
local function Cut(plate, g, art, k)
	if not g.masks then
		local holder = plate.gameHolder
		local ring, bars = holder:CreateMaskTexture(), holder:CreateMaskTexture()
		local _, _, file = L.AtlasSize(CUT.circle)
		ring:SetTexture(file, CUT.clamp, CUT.clamp)
		L.SetAtlas(ring, CUT.circle, false, CUT.clamp)
		bars:SetTexture(CUT.solid, CUT.clamp, CUT.clamp)
		g.masks = { ring = ring, bars = bars }
		for i, t in ipairs({ g.flashes, g.statuses }) do
			t[2] = holder:CreateTexture(nil, "OVERLAY", nil, i)
			t[2]:Hide()
			t[1]:AddMaskTexture(ring)
			t[2]:AddMaskTexture(bars)
		end
	end
	for id, mask in pairs(g.masks) do
		local at = art.lit[id]
		mask:ClearAllPoints()
		mask:SetSize(at[3] * k, at[4] * k)
		plate:At(mask, "TOPLEFT", (at[1] - art.at[1]) * k, (art.at[2] - at[2]) * k)
	end
end

-- Threat on this frame: yours against your target or focus on theirs, else the unit's. 0 for none, nil while
-- secret. Your pet's goes with the glow setting. The game's threat warning setting turns every frame's off.
local function Threat(plate)
	local unit = plate.unit
	if plate.kind == "pet" and not T.db.glow then return 0 end
	if not unit or not UnitExists(unit) or not IsThreatWarningEnabled() then return 0 end
	local dead = UI.UnitDead(unit, true)
	if not Secret(dead) and dead then return 0 end
	local status
	if FOES[plate.kind] then
		status = UnitThreatSituation("player", unit)
	else
		status = UnitThreatSituation(unit)
	end
	if Secret(status) then return nil end
	return status or 0
end

-- The last threat the game told us for this frame, so a secret answer changes nothing.
local function Known(plate)
	local status = Threat(plate)
	if status ~= nil then plate.threat = status end
	return plate.threat or 0
end

-- Whether someone else in your group is the tank: by role, or a raid's main tank.
local function Tanked()
	if not IsInGroup() then return false end
	local raid = IsInRaid()
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local unit = (raid and "raid" or "party") .. i
		local me = UnitIsUnit(unit, "player")
		if Secret(me) or not me then
			local role = UnitGroupRolesAssigned(unit)
			if (not Secret(role) and role == "TANK") or Units.Standing(unit) == "MAINTANK" then return true end
		end
	end
	return false
end

-- Your pet tanks, and it's nobody else's job.
local function Holds(threat)
	return threat == TANKING and not tanked
end

-- The color of a threat (1 to 3): the game's, but green while your pet holds a mob as it should.
local function Ink(plate, threat)
	if plate.kind == "pet" and Holds(threat) then return HELD[1], HELD[2], HELD[3] end
	return GetThreatStatusColor(threat)
end

function G.State(plate, threat)
	if not T.db.glow then return nil end
	local colors = UI.colors
	if plate.kind == "player" then
		if attacking then return colors.fight end
		local resting = IsResting()
		if not Secret(resting) and resting then return colors.rest end
	elseif plate.kind == "pet" then
		if petAttacking then return Holds(threat) and HELD or colors.fight end
	end
	return nil
end

-- Set only when the state, threat or portrait changes. G.Dress resets it with the frame.
-- `color` pulses. `threat` (0 to 3) is a steady light under it, colored by Ink.
local function Light(plate, color, threat)
	local box, house = plate.portrait, plate.house
	local held = threat > 0
	local round = (color or held) and box and box.ringed and box.col:IsShown() and box.side or false
	if plate.lit == color and plate.litThreat == threat and plate.litRound == round then return end
	plate.lit, plate.litThreat, plate.litRound = color, threat, round
	local ink
	if held then
		ink = plate.threatInk or {}
		plate.threatInk = ink
		ink[1], ink[2], ink[3] = Ink(plate, threat)
	end
	local col, side = box and box.col, round or 0
	UI.StatusCircle(house, col, side, round and ink or nil, true)
	UI.StatusHalo(house, not round and ink or nil, true)
	UI.StatusCircle(house, col, side, round and color or nil)
	UI.StatusHalo(house, not round and color or nil)
end

-- The game's glows on a frame in its art. 1 is the art's normal strength.
local function Flash(plate, threat)
	for _, t in ipairs(plate.glow.flashes) do
		if threat > 0 then t:SetVertexColor(Ink(plate, threat)) end
		t:SetShown(threat > 0)
	end
end
local function Pulse(g, color)
	for _, t in ipairs(g.statuses) do UI.StatusPulse(t, color, 1) end
end

function G.Update(plate)
	local worn = dressed[plate]
	if not worn then return end
	local g = plate.glow
	local shows = plate.kind == "pet" or (worn == "game" and g.hasFlash)
	local threat = shows and Known(plate) or 0
	local color = G.State(plate, threat)
	if worn == "look" then
		Light(plate, color, threat)
		return
	end
	if g.hasFlash then Flash(plate, threat) end
	Pulse(g, g.hasStatus and color or nil)
end

-- Uses the game's glows while the frame wears its art (`art` from L.GAME_ART, `k` our units per game unit).
-- Otherwise our look's light, on frames with a state to show (yours and your pet's).
function G.Dress(plate, framed, art, k)
	local g = plate.glow
	if framed and art and (art.flash or art.status) and plate.gameHolder then
		if not g then
			g = {}
			plate.glow = g
			g.flashes = { plate.gameHolder:CreateTexture(nil, "OVERLAY", nil, 1) }
			g.statuses = { plate.gameHolder:CreateTexture(nil, "OVERLAY", nil, 2) }
			g.flashes[1]:Hide()
			g.statuses[1]:Hide()
		end
		if art.lit then Cut(plate, g, art, k) end
		g.hasFlash, g.hasStatus = art.flash ~= nil, art.status ~= nil
		for _, t in ipairs(g.flashes) do g.hasFlash = g.hasFlash and Place(t, plate, art.flash, art, k) end
		for _, t in ipairs(g.statuses) do
			g.hasStatus = g.hasStatus and Place(t, plate, art.status, art, k)
			t:SetBlendMode(art.status and art.status.add and "ADD" or "BLEND")
		end
		if not g.hasFlash then Flash(plate, 0) end
		if dressed[plate] == "look" then Light(plate, nil, 0) end
		dressed[plate] = "game"
	else
		if g then
			Flash(plate, 0)
			Pulse(g, nil)
		end
		dressed[plate] = (plate.kind == "player" or plate.kind == "pet") and "look" or nil
		plate.lit = false   -- so Light sets it again
	end
	G.Update(plate)
end

-- A test member's threat (0 to 3) on a frame in the game's art, which has no unit to ask.
function G.Sample(plate, threat)
	local g = plate.glow
	if dressed[plate] == "game" and g and g.hasFlash then Flash(plate, threat) end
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
events:RegisterEvent("PLAYER_FOCUS_CHANGED")
events:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
events:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
events:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
events:RegisterEvent("PET_ATTACK_START")
events:RegisterEvent("PET_ATTACK_STOP")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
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
	if ROSTER[event] then
		local now = Tanked()
		if now ~= tanked then
			tanked = now
			for plate in pairs(dressed) do
				if plate.kind == "pet" then plate.lit = false end   -- so Light sets it again
			end
		end
	end
	-- Another pet, target, focus or boss starts with no threat known.
	local kind = SWAPS[event]
	if kind then
		for plate in pairs(dressed) do
			if plate.kind == kind then plate.threat = nil end
		end
	end
	All()
end))
