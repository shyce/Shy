-- Shows a hunter's hawks and a shaman's totems. The game draws both on its player frame, which our player frame
-- replaces (Blizzard.lua). While the game's player frame is in use, this file shows nothing.
-- Each hawk or totem is a "round": its icon in the game's totem ring, with a cooldown sweep for the time left and a
-- hawk's health around the icon.
-- Hawks are placed against your pet's portrait. With no pet out, they go side by side under your frame, as totems do.
-- GetTotemInfo returns the icon and the time, but not health. A hawk's health is read from its nameplate. Without one,
-- the icon fills the ring. All of these can be secret in combat, so they are passed straight to setters.
-- The rounds aren't secure, so they can be shown and hidden in combat.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames
local HUD, UI, Theme = Shy.HUD, Shy.UI, Shy.Theme

local M = {}
ns.Totems = M

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local HAWK = 264850       -- the hawk's creature ID
local PLATES = 40         -- nameplate units the game hands out
local LEVEL = 12          -- over the pet's frame
local LOST = 0.2          -- how much of its color the ring's lost part keeps
local BLACK = { 0.02, 0.02, 0.03 }

-- By class:
--   key      the setting
--   frame    the unit frame whose look and Edit Mode piece the rounds use
--   slots    totem slots, in the order drawn
--   life     true shows health
--   samples  { spell, health } for Edit Mode
local KINDS = {
	HUNTER = { key = "hawks", frame = "pet", slots = { 2, 3 }, life = true, samples = { { 1293241, 1 }, { 1293241, 0.6 } } },
	SHAMAN = { key = "totems", frame = "player", slots = { 2, 1, 3, 4 }, samples = { { 8071 }, { 3599 }, { 5394 }, { 8512 } } },
}

local kind, holder, owner
local rounds, bySlot = {}, {}
local hawks = {}           -- nameplate unit -> its GUID, or true where it can't be read
local plates = CreateFrame("Frame")
local watching = false

local function Secret(v) return issecretvalue(v) end

-- Whether to show the rounds: the setting is on and our player frame replaces the game's.
local function On()
	return T.db[kind.key] ~= false and T.db.units.player == true and ns.Blizzard.IsDown("player")
end

---------------------------------------------------------------------------
-- A round
---------------------------------------------------------------------------

local function Tip(self)
	if self.sample then return end
	GameTooltip:SetOwner(self, "ANCHOR_NONE")
	GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPRIGHT", HUD.SEAM, HUD.SEAM)
	GameTooltip:SetTotem(self.slot)
end

local function Untip(self)
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

-- An alpha fade on a round's body, from `a` to `b`.
local function Fade(body, a, b)
	local group = body:CreateAnimationGroup()
	local alpha = group:CreateAnimation("Alpha")
	alpha:SetFromAlpha(a)
	alpha:SetToAlpha(b)
	alpha:SetDuration(UI.MOTION.slow)
	group:SetToFinalAlpha(true)
	return group
end

local function Disc(owner, layer, sub)
	local t = owner:CreateTexture(nil, layer, nil, sub)
	t:SetTexture(CIRCLE)
	t:SetPoint("CENTER", owner, "CENTER")
	UI.Concentric(t)
	return t
end

local function Make(slot)
	local m = CreateFrame("Frame", nil, holder)
	m:Hide()
	m.slot, m.at = slot, 0
	m:SetMouseMotionEnabled(true)
	m:SetMouseClickEnabled(false)
	m:SetScript("OnEnter", Tip)
	m:SetScript("OnLeave", Untip)
	local body = CreateFrame("Frame", nil, m)
	body:SetAllPoints()
	m.body, m.come, m.go = body, Fade(body, 0, 1), Fade(body, 1, 0)
	m.go:SetScript("OnFinished", function() m:Hide() end)
	m.ground = Disc(body, "ARTWORK", 1)
	m.ground:SetVertexColor(BLACK[1], BLACK[2], BLACK[3])
	m.lost = Disc(body, "ARTWORK", 2)
	-- Health: a bar that fills upward, masked to a ring.
	local life = CreateFrame("StatusBar", nil, body)
	life:SetOrientation("VERTICAL")
	life:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	life:SetPoint("CENTER")
	local round = life:CreateMaskTexture()
	round:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetAllPoints(life)
	life:GetStatusBarTexture():AddMaskTexture(round)
	m.life = life
	-- The picture and the sweep.
	local face = CreateFrame("Frame", nil, body)
	face:SetAllPoints()
	m.face, m.well, m.icon = face, Disc(face, "BACKGROUND"), face:CreateTexture(nil, "ARTWORK")
	m.well:SetVertexColor(BLACK[1], BLACK[2], BLACK[3])
	m.icon:SetPoint("CENTER")
	m.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	UI.Concentric(m.icon)
	local cut = face:CreateMaskTexture()
	cut:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	cut:SetAllPoints(m.icon)
	m.icon:AddMaskTexture(cut)
	local sweep = CreateFrame("Cooldown", nil, face, "CooldownFrameTemplate")
	sweep:SetAllPoints(m.icon)
	sweep:SetDrawBling(false)
	sweep:SetDrawEdge(false)
	sweep:SetHideCountdownNumbers(true)
	sweep:SetReverse(true)
	sweep:SetSwipeTexture(CIRCLE, unpack(Theme.SWIPE))
	m.sweep = sweep
	-- The game's totem ring, over the picture's edge.
	m.over = CreateFrame("Frame", nil, body)
	m.over:SetAllPoints()
	m.metal = m.over:CreateTexture(nil, "ARTWORK")
	m.metal:SetPoint("TOPLEFT")
	UI.Concentric(m.metal)
	m:SetScript("OnEvent", function(self) M.Life(self) end)
	return m
end

-- Sizes a round's textures for a ring `ring` wide, and tints the game's ring art with the theme's metal color.
local function Wear(m, ring)
	local S, level = L.TOTEMS, m:GetFrameLevel()
	local k = ring / S.span
	m:SetSize(ring, ring)
	m.life:SetFrameLevel(level + 2)
	m.face:SetFrameLevel(level + 3)
	m.sweep:SetFrameLevel(level + 4)
	m.over:SetFrameLevel(level + 5)
	L.SetAtlas(m.metal, S.atlas)
	m.metal:SetSize(S.art * k, S.art * k)
	if UI.ForeverTint then UI.ForeverTint(m.metal) end
	m.whole = S.icon * k
	m.ground:SetSize(m.whole, m.whole)
	local across = (S.span - 2 * (S.rim + S.line)) * k
	m.lost:SetSize(across, across)
	m.life:SetSize(across, across)
	across = across - 2 * S.band * k
	m.well:SetSize(across, across)
	m.small = across - 2 * S.line * k
end

-- Sets the health ring's color. With r = nil (health unknown) the ring is hidden and the icon fills its space.
local function Ink(m, r, g, b)
	local known = r ~= nil
	m.life:SetShown(known)
	m.lost:SetShown(known)
	m.well:SetShown(known)
	local across = known and m.small or m.whole
	m.icon:SetSize(across, across)
	if known then
		m.lost:SetVertexColor(r * LOST, g * LOST, b * LOST)
		m.life:SetStatusBarColor(r, g, b)
	end
end

---------------------------------------------------------------------------
-- Placing the rounds
---------------------------------------------------------------------------

-- Distance from the frame's edge out to a round's center, for a round `off` away from the frame's middle. With a round
-- portrait the round touches the portrait's ring, otherwise the frame's edge.
-- `R` is half the frame's height, `r` how far the round reaches from its center.
local function Past(frame, R, r, off)
	if ns.Portrait.Mode(frame) == "none" or not ns.Portrait.Ringed() then return r end
	return math.sqrt((R + r) * (R + r) - off * off) - R
end

-- The place of hawk `i` with your pet out. Both hawks go on one side of its frame, picked by Place.HawkSide. If that
-- side is the top and you have a focus, they go on top of the focus frame instead, because it's right above the pet's.
local function Hawk(i, count, S)
	local pet = F.byKey.pet.button
	local width, height = L.Size("pet")
	local off, r = (i - (count + 1) / 2) * S.pitch, S.ring / 2 - S.lap
	local k = pet:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local side = ns.Place.HawkSide((S.ring - S.lap) * k)
	if side == "outer" then return pet, -Past("pet", height / 2, r, off), height / 2 + off end
	if side == "inner" then return pet, width + ns.MoodRoom() + r, height / 2 + off end
	if not T.db.units.focus or not (UnitExists("focus") or HUD.IsUnlocked()) then
		return pet, height / 2 + off, -Past("pet", height / 2, r, off)
	end
	local s = L.Scale("focus") / L.Scale("pet")
	width, height = L.Size("focus")
	width, height = width * s, height * s
	return F.byKey.focus.button, width - height / 2 + off, -Past("focus", height / 2, r, off)
end

-- The place of round `i` without a pet frame: side by side where the pet frame would be, which every layout keeps free,
-- and against your frame. The row starts at the pet portrait's end. If the pet's place is left of your frame, it ends
-- at your frame instead.
local function Row(i, count, S)
	local width, height = L.Size("pet")
	local ring = S.row.ring
	local pitch = count > 1 and math.min(S.row.pitch, (width - ring) / (count - 1)) or 0
	local r = ring / 2 - S.lap
	local x, y = ring / 2 + (i - 1) * pitch, height / 2
	local Place = ns.Place
	local l, b, _, t = Place.Edges(Place.boxes.player)
	local _, pb, pr, pt = Place.Edges(Place.boxes.pet)
	if l and pr then
		if pt <= b + HUD.SEAM then y = r elseif pb >= t - HUD.SEAM then y = height - r end
		if pr <= l + HUD.SEAM then x = width - ring / 2 - (count - i) * pitch end
	end
	return F.byKey.pet.button, x, y, ring
end

-- Whether your pet's frame is showing, including its Edit Mode example.
local function Petted()
	return T.db.units.pet == true and (UnitExists("pet") or HUD.Sampling(ns.Place.boxes.pet) == true)
end

-- The place of round `i` of `count`. `key` is "hawks" or "totems". Returns the frame's button to anchor to, x and y of
-- the round's center from that button's top left (y down), and the round's width. In the pet frame's units.
function M.Spot(key, i, count)
	local S = L.TOTEMS
	if key ~= "hawks" or not Petted() then return Row(i, count, S) end
	local host, x, y = Hawk(i, count, S)
	return host, x, y, S.ring
end

-- Places, sizes and colors every round. Call after a change to the frames' place, size or look.
local petted
function M.Fit()
	if not holder then return end
	petted = Petted()
	local button = F.byKey.pet.button
	holder:SetScale(button:GetEffectiveScale() / UIParent:GetEffectiveScale())
	holder:SetFrameStrata(button:GetFrameStrata())
	holder:SetFrameLevel(button:GetFrameLevel() + LEVEL)
	for i, m in ipairs(rounds) do
		local host, x, y, ring = M.Spot(kind.key, i, #rounds)
		m:ClearAllPoints()
		m:SetPoint("CENTER", host, "TOPLEFT", x, -y)
		m:SetFrameLevel(holder:GetFrameLevel() + 1)
		Wear(m, ring)
		M.Draw(m)
	end
end

---------------------------------------------------------------------------
-- Reading the totem slots
---------------------------------------------------------------------------

local function Come(m)
	if m.up then return end
	m.up = true
	m.go:Stop()
	m:Show()
	m.come:Play()
end

local function Leave(m, now)
	if not m.up and not now then return end
	m.up = nil
	m.come:Stop()
	if now then
		m.go:Stop()
		m:Hide()
	else
		m.go:Play()
	end
end

-- A hawk's health changed. One that died goes at once, whatever time it had left.
function M.Life(m)
	if not m.unit then return end
	if UI.UnitDead(m.unit) then
		m.dead = true
		return M.Draw(m)
	end
	m.life:SetMinMaxValues(0, UnitHealthMax(m.unit))
	m.life:SetValue(UnitHealth(m.unit))
end

-- The health ring's color, the same as your pet's health bar: green with the game's fill, else by reaction. Hawks have
-- your own reaction, which is never secret.
local function Living()
	local U, plate = ns.Units, F.Built(owner)
	if plate and plate:Worn("fill") == "game" then return U.Tone(unpack(U.FRIENDLY)) end
	return U.Tone(U.HostileColor("player"))
end

-- Fills and colors an Edit Mode example's health ring.
local function Example(m)
	local life = m.sample[2]
	if not life then return Ink(m) end
	Ink(m, Living())
	m.life:SetMinMaxValues(0, 1)
	m.life:SetValue(life)
end

-- Shows a round as its slot and its nameplate have it.
function M.Draw(m)
	if m.sample then return Example(m) end
	if not m.out or m.dead then return Leave(m) end
	if m.unit then
		Ink(m, Living())
		M.Life(m)
		if m.dead then return end
	else
		Ink(m)
	end
	Come(m)
end

-- Shows the time left. Uses a duration object, because the start and end times can be secret.
local function Wind(m)
	local ok, left = pcall(GetTotemDuration, m.slot)
	if ok and not Secret(left) and left then m.sweep:SetCooldownFromDurationObject(left) else m.sweep:Clear() end
end

function M.Unseat(m)
	m.unit = nil
	m:UnregisterAllEvents()
end

-- Clears a dead hawk from its round, once the slot is empty or has a new hawk.
local function Fresh(m)
	if not m.dead then return end
	m.dead = nil
	M.Unseat(m)
end

-- Reads one slot. `news` is true if the game just reported a change to it. In combat, whether the slot is filled can be
-- secret. Then the round stays shown and SetAlphaFromBoolean hides it if the slot is empty.
local function Read(m, news)
	local have, _, start, _, icon = GetTotemInfo(m.slot)
	if Secret(have) then
		if news then Fresh(m) end
		m.out, m.unsure, m.start = true, true, nil
		m:SetAlphaFromBoolean(have, 1, 0)
	else
		if have and not Secret(start) then
			-- A dead hawk can stay in its slot for a while. A different start time means it's a new hawk.
			if m.start and m.start ~= start then Fresh(m) end
			m.start = start
		end
		m.out, m.unsure = have == true, nil
		m:SetAlpha(1)
	end
	if m.out then
		m.icon:SetTexture(icon)
		Wind(m)
	else
		Fresh(m)
		m.start = nil
	end
end

---------------------------------------------------------------------------
-- The hawks' nameplates
---------------------------------------------------------------------------

-- Whether a nameplate unit is one of your own hawks. False if the answer is secret.
local function IsHawk(unit)
	if UnitIsMinion(unit) ~= true then return false end
	local id = UnitCreatureID(unit)
	if Secret(id) or id ~= HAWK then return false end
	local mine = UnitIsOwnerOrControllerOfUnit("player", unit)
	return not Secret(mine) and mine == true
end

-- Assigns each hawk that has a nameplate to a round: the one it had before, else the newest round without a hawk.
local function Seat()
	for unit, guid in pairs(hawks) do
		local seat
		for _, m in ipairs(rounds) do
			if m.unit == unit then seat = false break end
			if m.out and not m.unit and not m.dead then
				if guid ~= true and m.guid == guid then seat = m break end
				if not seat or m.at > seat.at then seat = m end
			end
		end
		if seat and not UI.UnitDead(unit) then
			seat.unit, seat.guid = unit, guid ~= true and guid or nil
			seat:RegisterUnitEvent("UNIT_HEALTH", unit)
			seat:RegisterUnitEvent("UNIT_MAXHEALTH", unit)
		end
	end
end

local function Came(unit)
	if not IsHawk(unit) then return false end
	local guid = UnitGUID(unit)
	hawks[unit] = not Secret(guid) and guid or true
	return true
end

local function Went(unit)
	if not hawks[unit] then return false end
	hawks[unit] = nil
	for _, m in ipairs(rounds) do
		if m.unit == unit then
			if UI.UnitDead(unit) then m.dead = true end
			M.Unseat(m)
		end
	end
	return true
end

local function Draw()
	Seat()
	for _, m in ipairs(rounds) do M.Draw(m) end
end

plates:SetScript("OnEvent", Shy.Clocked("frames: your hawks' nameplates", function(_, event, unit)
	local changed
	if event == "NAME_PLATE_UNIT_ADDED" then changed = Came(unit) else changed = Went(unit) end
	if changed then Draw() end
end))

-- Watches nameplates only while a hawk may be out.
local function Watch(on)
	if on == watching then return end
	watching = on
	if on then
		plates:RegisterEvent("NAME_PLATE_UNIT_ADDED")
		plates:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
		for i = 1, PLATES do
			local unit = "nameplate" .. i
			if UnitExists(unit) then Came(unit) end
		end
		return
	end
	plates:UnregisterAllEvents()
	wipe(hawks)
	for _, m in ipairs(rounds) do
		M.Unseat(m)
		m.guid = nil
	end
end

---------------------------------------------------------------------------
-- All of them
---------------------------------------------------------------------------

-- Shows or hides the Edit Mode examples. They only show while no hawk or totem is out.
local function Sample(on)
	for i, m in ipairs(rounds) do
		if on then
			m.sample = kind.samples[i]
			m.icon:SetTexture(C_Spell.GetSpellTexture(m.sample[1]))
			m.sweep:Clear()
			m:SetAlpha(1)
			Come(m)
		elseif m.sample then
			m.sample = nil
			Leave(m, true)
		end
	end
end

local function Show()
	local out = false
	for _, m in ipairs(rounds) do out = out or m.out == true end
	if kind.life then Watch(out) end
	if petted ~= Petted() then M.Fit() end
	Sample(not out and On() and HUD.Sampling(ns.Place.boxes[kind.frame]) == true)
	Draw()
end

local function ReadAll()
	local on = On()
	for _, m in ipairs(rounds) do
		if on then Read(m) else m.out, m.dead, m.start, m.unsure = false, nil, nil, nil end
	end
	Show()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", Shy.Clocked("frames: your totem slots", function(_, event, slot)
	if event == "PLAYER_TOTEM_UPDATE" then
		local m = bySlot[slot]
		if not m then return end
		m.at = GetTime()
		Read(m, true)
		return Show()
	end
	if event == "PLAYER_FOCUS_CHANGED" or event == "UNIT_PET" then return M.Fit() end
	-- After a fight the slots can be read again.
	if event ~= "PLAYER_ENTERING_WORLD" then
		local unsure = false
		for _, m in ipairs(rounds) do unsure = unsure or m.unsure == true end
		if not unsure then return end
	end
	ReadAll()
end))

local function Listen(on)
	if on == M.listening then return end
	M.listening = on
	if not on then return events:UnregisterAllEvents() end
	events:RegisterEvent("PLAYER_TOTEM_UPDATE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	if kind.key == "hawks" then
		events:RegisterEvent("PLAYER_FOCUS_CHANGED")
		events:RegisterUnitEvent("UNIT_PET", "player")
	end
end

-- Call after a change to the hawks, totems or player frame settings.
function M.Apply()
	if not holder then return end
	Listen(On())
	M.Fit()
	ReadAll()
end

function M.Start()
	kind = KINDS[UnitClassBase("player")]
	if not kind then return end
	owner = F.byKey[kind.frame]
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetSize(1, 1)
	holder:SetPoint("CENTER")
	for i, slot in ipairs(kind.slots) do
		rounds[i] = Make(slot)
		bySlot[slot] = rounds[i]
	end
	HUD.Sample(ns.Place.boxes[kind.frame], Show)
	Shy:On("SHY_THEME", function() M.Fit() end)
end
