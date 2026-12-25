-- Sample nameplates in the middle of your screen, so you can see what each setting does without a fight.
--
-- You turn them on with `/shy plates test` or in the settings. They go away in combat and after a reload. Edit Mode
-- doesn't show them, because nameplates have no fixed place on screen.
--
-- Each sample is a real plate from Plate.lua. The only difference is its reader (R): the functions a plate normally
-- uses to ask the game about a unit (Units.lua) answer from a table here.

local ADDON, ns = ...
local L, U, P = ns.Layout, ns.Units, ns.Plate

local Test = {}
ns.Test = Test

local asked, shown = false, false
local laid = nil   -- P.arranged when the samples were last laid out
-- `made` holds every plate created, to use again. `plates` holds the ones on screen.
local stage, made, plates = nil, {}, {}

-- Spell IDs, for a name and an icon.
local FIREBALL, IMMOLATE, CORRUPTION, REND, POLYMORPH, RENEW = 133, 348, 172, 772, 118, 139

-- The samples in order.
--   needs   false leaves it out (your class has no interrupt or finisher)
--   hp      health from 0 to 1
--   margin  threat, as U.Threat returns it: near 0 is about to change, "theirs" is on another tank
--   target  it's your target
--   minor   a weak mob, for Smaller minor mobs
--   friend  on your side. `player` is a player's class, `title` an NPC's title, `minion` as U.Minion returns it
--   cast    `at` is how full the bar is, `stand` is "now" (you can interrupt) or "wait" (yours is on cooldown)
local function Samples()
	local class = UnitClassBase("player")
	local stops = Shy.Stops.Has(class) and ns.T.db.stops == true
	local finisher = Shy.Finisher.At(class, GetMaxPlayerLevel()) ~= nil
	local me = UnitName("player")
	if issecretvalue(me) or not me then me = "You" end
	local function Icon(spell) return C_Spell.GetSpellTexture(spell) end
	local function Spell(spell) return C_Spell.GetSpellName(spell) or "" end
	local list = {
		{ name = stops and "A cast you can stop" or "A cast", level = 60, hp = 1,
			cast = { name = Spell(FIREBALL), icon = Icon(FIREBALL), stand = stops and "now" or nil, left = "1.4", at = 0.5 } },
		{ needs = stops, name = "Yours is on cooldown", level = 60, hp = 0.8,
			cast = { name = Spell(FIREBALL), icon = Icon(FIREBALL), stand = "wait", wait = "3.2", left = "0.9", at = 0.7 } },
		{ name = "A cast nobody stops", level = 61, rank = "elite", hp = 0.9,
			cast = { name = Spell(IMMOLATE), icon = Icon(IMMOLATE), locked = true, left = "2.0", at = 0.3 } },
		{ name = "Casting at you", level = 60, hp = 0.7,
			cast = { name = Spell(FIREBALL), icon = Icon(FIREBALL), stand = stops and "now" or nil, left = "1.1", at = 0.6,
				aim = me, me = true } },
		{ name = "Casting at a pet", level = 27, hp = 0.72,
			cast = { name = Spell(IMMOLATE), icon = Icon(IMMOLATE), left = "0.8", at = 0.7, aim = "Skeletal Fiend",
				class = "WARLOCK" } },
		{ needs = finisher, name = "In finisher range", level = 60, hp = 0.14 },
		{ name = "Your debuffs", level = 60, hp = 0.6, auras = {
			{ kind = "mine", icon = Icon(CORRUPTION), time = "14s" }, { kind = "mine", icon = Icon(REND), time = "9s" },
			{ kind = "mine", icon = Icon(IMMOLATE), time = "6s", count = "2" }, { kind = "steal", icon = Icon(RENEW), time = "11s" } } },
		{ name = "Crowd controlled", level = 60, hp = 1, auras = { { kind = "control", icon = Icon(POLYMORPH), time = "38s" } } },
		{ name = "Yours, held", level = 60, hp = 0.75, margin = 1 },
		{ name = "About to change hands", level = 60, hp = 0.75, margin = 0.2 },
		{ name = "On the wrong player", level = 60, hp = 0.75, margin = 0 },
		{ name = "Another tank's", level = 60, hp = 0.75, margin = "theirs" },
		{ name = "Quest mob", level = 58, hp = 1, tag = { texture = "Interface\\GossipFrame\\AvailableQuestIcon", count = 4 } },
		{ name = "Rare", level = 59, rank = "rare", hp = 1 },
		{ name = "Boss", level = 0, rank = "boss", hp = 1 },
		{ name = "Your target", level = 60, hp = 0.65, target = true },
		{ name = "Weak mob", level = 55, hp = 0.5, minor = true },
		{ name = "Enemy player", level = 60, hp = 0.85, player = "MAGE" },
		{ name = "Friendly player", level = 60, hp = 0.55, player = "PALADIN", friend = true },
		{ name = "Innkeeper", level = 30, hp = 1, friend = true, title = "Innkeeper" },
		{ name = "Your pet", level = 60, hp = 0.9, friend = true, minion = "mine" },
	}
	local out = {}
	for _, sample in ipairs(list) do
		if sample.needs == nil or sample.needs then out[#out + 1] = sample end
	end
	return out
end

-- The reader. Same functions and return values as Units.lua. Whatever a sample doesn't set is what you'd get for a
-- normal enemy fighting you.
local samples = {}   -- unit -> sample
local R = setmetatable({}, { __index = U })
local function No() return false end
local function None() return nil end
-- One sample is always your target.
function R.Exists(unit) return unit == "target" or samples[unit] ~= nil end
function R.Name(unit) return samples[unit].name, false end
function R.Guid() return nil end
function R.Guild() return nil, false, false end
local function Yes() return true end
R.Tapped, R.Threatens, R.Bystander, R.Simplified = No, No, No, No
R.Crest, R.Owner, R.Breakdown = None, None, None
R.TitleKnown, R.OwnerKnown = Yes, Yes
function R.IsPlayer(unit) return samples[unit].player ~= nil end
function R.Minor(unit) return samples[unit].minor == true end
function R.Minion(unit) return samples[unit].minion end
function R.Title(unit) return samples[unit].title end
function R.ClassColor(unit)
	local class = samples[unit].player
	if class then return Shy.Theme.ClassRGB(class) end
end
function R.CanAttack(unit) return not samples[unit].friend end
function R.Fighting(unit) return not samples[unit].friend end
function R.Stance(unit) return samples[unit].friend and "friendly" or "hostile" end
function R.Level(unit) return samples[unit].level end
function R.Rank(unit) return samples[unit].rank end
function R.IsTarget(unit) return samples[unit].target == true, false end
function R.IsFocus() return false, false end
function R.IsMouseover() return false, false end
function R.RaidMark() return nil, false end
-- Only classes with combo points have some on their target.
local COMBO = { ROGUE = 3, DRUID = 3 }
function R.Combo() return COMBO[UnitClassBase("player")] or 0, "player" end
function R.BuildsCombo(unit) return samples[unit].target == true and R.Combo() > 0 end
function R.FillHealth(bar, unit)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(samples[unit].hp)
end
function R.HealthThrough(unit, curve)
	local hp = samples[unit].hp
	if curve then return curve:Evaluate(hp) end
	return hp * 100
end
function R.HealthValue(unit) return tostring(math.floor(samples[unit].hp * 4200 + 0.5)) end
function R.Threat(unit, mode)
	if mode == "off" then return nil, false end
	return samples[unit].margin, true, nil, Shy.ThreatRole() ~= "tank"
end
function R.Finisher()
	return (Shy.Finisher.At(UnitClassBase("player"), GetMaxPlayerLevel()))
end
function R.Finish(unit, share)
	return samples[unit].hp <= share and 1 or 0
end

-- Plates are scaled, and offsets on them would be scaled too. So each is anchored to an unscaled 1x1 frame
-- (its seat), and the seats are what we position.
local seats = {}
local function Place()
	local t = L.TEST
	local n = #plates
	-- A nameplate style can be wider than the cell, and so can your size setting.
	local w, h = t.w, t.h
	for _, plate in ipairs(plates) do
		local _, left, right, top, half, _, tall = plate:Room()
		w = math.max(w, 2 * half + left + right + t.gap)
		h = math.max(h, top + tall + t.foot + t.gap)
	end
	local rows = math.ceil(n / t.across)
	stage:SetSize(t.across * w, rows * h)
	for i, plate in ipairs(plates) do
		local row, col = math.floor((i - 1) / t.across), (i - 1) % t.across
		-- Centers a last row that isn't full.
		local inRow = math.min(t.across, n - row * t.across)
		local left = (t.across - inRow) * w / 2
		local seat = seats[i]
		if not seat then
			seat = CreateFrame("Frame", nil, stage)
			seat:SetSize(1, 1)
			seats[i] = seat
		end
		seat:ClearAllPoints()
		seat:SetPoint("BOTTOM", stage, "TOPLEFT", left + (col + 0.5) * w, -(row + 1) * h + t.foot)
		plate.root:ClearAllPoints()
		plate.root:SetPoint("BOTTOM", seat, "BOTTOM", 0, 0)
	end
end

-- `fresh` is true for a plate just created. Creating it already arranged it.
local function Dress(plate, unit, sample, fresh)
	samples[unit] = sample
	plate.sample = sample
	if not fresh then plate:Arrange() end
	plate:SetUnit(unit)
	plate:SetTag(sample.tag)
	plate:Fade()
end

local function Show()
	if not stage then
		stage = CreateFrame("Frame", nil, UIParent)
		stage:SetFrameStrata("LOW")
		stage:SetPoint("CENTER", UIParent, "CENTER", 0, L.TEST.up)
	end
	local list = Samples()
	laid = P.arranged
	wipe(plates)
	for i, sample in ipairs(list) do
		local plate, fresh = made[i], false
		if not plate then
			plate, fresh = P.Create(stage, R), true
			made[i] = plate
		end
		plates[i] = plate
		Dress(plate, "shysample" .. i, sample, fresh)
	end
	for i = #list + 1, #made do
		if made[i].unit then made[i]:Clear() end
	end
	Place()
	stage:Show()
end

local function Hide()
	for _, plate in ipairs(made) do
		if plate.unit then plate:Clear() end
	end
	wipe(plates)
	if stage then stage:Hide() end
end

local fighting = false
local function Wanted()
	return asked and ns.T:IsOn() and not fighting and not InCombatLockdown()
end

function Test.Apply()
	local want = Wanted()
	if want then
		Show()
	elseif shown then
		Hide()
	end
	shown = want
end

function Test.On() return asked end
function Test.Shown() return shown end
function Test.Plates() return plates end

function Test.Toggle(on)
	if on == nil then on = not asked end
	asked = on and true or false
	Test.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
	return asked
end

-- For other addons: Shy.addons.Plates:Test(on) and :Testing().
function ns.T:Test(on) return Test.Toggle(on and true or false) end
function ns.T:Testing() return asked end

-- Redraws the samples after any settings change.
Shy:OnFor("SHY_SETTING", ns.T, function() if shown then Test.Apply() end end)
ns.OnApply(function() if shown or asked then Test.Apply() end end)

-- Driver.lua lays out only the nameplates again when the UI scale or a theme's sizes change, so the samples do it here.
-- P.arranged goes up with each such change. The check waits a frame, because Driver.lua may get the event after us.
local waiting = false
local Relay = Shy.Clocked("plates: the test plates laid again", function()
	waiting = false
	if shown and laid ~= P.arranged then Test.Apply() end
end)
local function RelaySoon()
	if waiting or not shown then return end
	waiting = true
	C_Timer.After(0, Relay)
end
Shy:On("SHY_THEME", RelaySoon)
local rescaled = CreateFrame("Frame")
rescaled:RegisterEvent("UI_SCALE_CHANGED")
rescaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
rescaled:SetScript("OnEvent", RelaySoon)

-- Combat turns the samples off for good, they don't return after it.
local ears = CreateFrame("Frame")
ears:RegisterEvent("PLAYER_REGEN_DISABLED")
ears:RegisterEvent("PLAYER_REGEN_ENABLED")
ears:SetScript("OnEvent", Shy.Clocked("plates: the test plates and a fight", function(_, event)
	fighting = event == "PLAYER_REGEN_DISABLED"
	if fighting and not shown and not asked then return end
	if fighting then asked = false end
	Test.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end))

ns.T:Command("test", "show sample nameplates, to set them up without a fight", function()
	if not ns.T:IsOn() then
		ns.T:Print("these nameplates are off, so there are no samples to show.")
	elseif InCombatLockdown() then
		ns.T:Print("not in a fight. Try again after it.")
	elseif Test.Toggle() then
		ns.T:Print("samples are up. /shy plates test again puts them away.")
	else
		ns.T:Print("samples are put away.")
	end
end)
