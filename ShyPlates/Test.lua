-- Test plates: sample plates in the middle of your screen, one for each thing a plate tells you, so every setting
-- can be seen without a fight. On only while asked for (ns.Test.Toggle, `/shy plates test`): a plate has no place
-- on the screen to arrange, so Edit Mode leaves them out. Never kept past a reload, and gone the moment a real
-- fight starts.
--
-- A sample is a real plate (Plate.lua) read through a reader of its own: the same code draws it, so what a setting
-- does to it is what it does to a mob. Nameplates are drawn in the world; these stand on the screen (a nameplate
-- can't be made up), at the size a plate has.
-- Only what your class has is shown: no sample of an interrupt or a finisher you can't have.

local ADDON, ns = ...
local L, U, P = ns.Layout, ns.Units, ns.Plate

local Test = {}
ns.Test = Test

local asked, shown = false, false
-- made: every sample plate made, kept for the next time. plates: the ones that stand now.
local stage, made, plates = nil, {}, {}

-- Spells the samples borrow a name and a picture from.
local FIREBALL, IMMOLATE, CORRUPTION, REND, POLYMORPH, RENEW = 133, 348, 172, 772, 118, 139

-- The samples, in the order they stand. `needs`: only for a class that has it.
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
		{ needs = finisher, name = "In finisher range", level = 60, hp = 0.14 },
		{ name = "Your debuffs", level = 60, hp = 0.6, auras = {
			{ kind = "mine", icon = Icon(CORRUPTION), time = "14s" }, { kind = "mine", icon = Icon(REND), time = "9s" },
			{ kind = "mine", icon = Icon(IMMOLATE), time = "6s", count = "2" }, { kind = "steal", icon = Icon(RENEW), time = "11s" } } },
		{ name = "Crowd controlled", level = 60, hp = 1, auras = { { kind = "control", icon = Icon(POLYMORPH), time = "38s" } } },
		{ name = "Yours, held", level = 60, hp = 0.75, margin = 1 },
		{ name = "About to change hands", level = 60, hp = 0.75, margin = 0.2 },
		{ name = "Another tank's", level = 60, hp = 0.75, margin = "theirs" },
		{ name = "Quest mob", level = 58, hp = 1, tag = { texture = "Interface\\GossipFrame\\AvailableQuestIcon", count = 4 } },
		{ name = "Rare", level = 59, rank = "rare", hp = 1 },
		{ name = "Boss", level = 0, rank = "boss", hp = 1 },
	}
	local out = {}
	for _, sample in ipairs(list) do
		if sample.needs == nil or sample.needs then out[#out + 1] = sample end
	end
	return out
end

-- The samples' reader: what the game would say of each, from its sample. Anything a sample doesn't say is as for
-- a plain enemy that fights you.
local samples = {}   -- unit -> sample
local R = setmetatable({}, { __index = U })
local function No() return false end
local function None() return nil end
function R.Exists(unit) return samples[unit] ~= nil end
function R.Name(unit) return samples[unit].name, false end
function R.Guid() return nil end
function R.Guild() return nil, false, false end
R.IsPlayer, R.Tapped, R.Threatens, R.Bystander, R.BuildsCombo, R.Simplified = No, No, No, No, No, No
R.Minion, R.Crest, R.Title, R.Owner, R.ClassColor, R.Breakdown, R.PetHold = None, None, None, None, None, None, None
function R.CanAttack() return true end
function R.Fighting() return true end
function R.Stance() return "hostile" end
function R.Level(unit) return samples[unit].level end
function R.Rank(unit) return samples[unit].rank end
function R.IsTarget() return false, false end
function R.IsFocus() return false, false end
function R.IsMouseover() return false, false end
function R.RaidMark() return nil, false end
function R.Combo() return 0, "player" end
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
	return samples[unit].margin, true
end
function R.Finisher()
	return (Shy.Finisher.At(UnitClassBase("player"), GetMaxPlayerLevel()))
end
function R.Finish(unit, share)
	return samples[unit].hp <= share and 1 or 0
end

-- Each sample hangs from a seat of the stage's: the seats are laid in the screen's units, whatever size a plate is.
local seats = {}
local function Place()
	local t = L.TEST
	local n = #plates
	local rows = math.ceil(n / t.across)
	stage:SetSize(t.across * t.w, rows * t.h)
	for i, plate in ipairs(plates) do
		local row, col = math.floor((i - 1) / t.across), (i - 1) % t.across
		-- (A last row that isn't full stands in the middle.)
		local inRow = math.min(t.across, n - row * t.across)
		local left = (t.across - inRow) * t.w / 2
		local seat = seats[i]
		if not seat then
			seat = CreateFrame("Frame", nil, stage)
			seat:SetSize(1, 1)
			seats[i] = seat
		end
		seat:ClearAllPoints()
		seat:SetPoint("BOTTOM", stage, "TOPLEFT", left + (col + 0.5) * t.w, -(row + 1) * t.h + t.foot)
		plate.root:ClearAllPoints()
		plate.root:SetPoint("BOTTOM", seat, "BOTTOM", 0, 0)
	end
end

-- fresh: the plate was built just now, and laid out as it was built.
local function Dress(plate, unit, sample, fresh)
	samples[unit] = sample
	plate.sample = sample
	plate.alone = true   -- (never dimmed beside your target: there to be looked at)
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

-- Whether samples should stand now: asked for, the plates on, and no fight.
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

-- For the rest of the family (setup's pages): Shy.addons.Plates:Test(on), :Testing().
function ns.T:Test(on) return Test.Toggle(on and true or false) end
function ns.T:Testing() return asked end

-- A setting changed: the samples are told again, whole, so each shows what it does.
Shy:OnFor("SHY_SETTING", ns.T, function() if shown then Test.Apply() end end)
ns.OnApply(function() if shown or asked then Test.Apply() end end)

-- A real fight: the samples go, and the asking with them.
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
		ns.T:Print("the test plates are up. /shy plates test again puts them away.")
	else
		ns.T:Print("the test plates are put away.")
	end
end)
