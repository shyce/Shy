-- A hunter's pet mood on its frame (ns.Mood, T.db.mood). A heart leads its name and the portrait ring takes its color.
-- Only our own regions change, so it works in combat. The face takes no click. The frame under it does.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme

local M = {}
ns.Mood = M

-- Hearts by the game's mood, 1 to 3. Each is drawn at every size (Theme.Mark), so one shows a texel per pixel.
local FACES = {}
for m = 1, 3 do FACES[m] = "Interface\\AddOns\\ShyFrames\\Media\\ShyFramesMood" .. m .. "Mark" end
-- Rich colors, not the theme's soft ones, so a heart reads at a glance.
local INKS = { { 1.00, 0.36, 0.28 }, { 1.00, 0.80, 0.28 }, { 0.42, 0.92, 0.30 } }
-- Shine levels. `fade` is in seconds.
local LIGHT = { hover = 0.35, flash = 0.8, fade = 0.6 }
local WORDS = { PET_HAPPINESS1, PET_HAPPINESS2, PET_HAPPINESS3 }
local HAPPY = 3

local mood, damage, loyalty   -- last read. mood is nil with no hunter pet out.

local function Read()
	if not T.db.mood then return nil end
	local _, hunters = HasPetUI()
	if issecretvalue(hunters) or not hunters then return nil end
	local m, d, l = C_PetInfo.GetPetHappiness()
	if m == nil or issecretvalue(m) or not FACES[m] then return nil end
	if issecretvalue(d) then d = nil end
	if issecretvalue(l) then l = nil end
	return m, d, l
end

-- Portrait ring color for a unit: the mood's while your pet isn't happy. Returns nil to leave the ring as picked.
function M.Ring(unit)
	if unit ~= "pet" or not mood or mood == HAPPY then return nil end
	return mood == 1 and UI.colors.bad or UI.colors.alert
end

local function Content()
	local rows = {}
	if damage then rows[#rows + 1] = { text = PET_DAMAGE_PERCENTAGE:format(damage) } end
	if loyalty and loyalty > 0 then
		rows[#rows + 1] = { text = GAINING_LOYALTY, color = UI.colors.good }
	elseif loyalty and loyalty < 0 then
		rows[#rows + 1] = { text = LOSING_LOYALTY, color = UI.colors.bad }
	end
	local diet = C_PetInfo.GetPetFoodTypes()
	rows[#rows + 1] = { text = PET_DIET_TEMPLATE:format(#diet > 0 and table.concat(diet, PET_FOOD_DELIMIT) or NONE) }
	return { title = WORDS[mood], sections = { { rows = rows } } }
end

-- A UI.Dial with the heart, past the frame. Leading the name it's the heart alone. M.Seat switches the two.
local function Build(plate)
	local L = ns.Layout
	local medal = UI.Dial(plate.overlay, L.MOOD_OUT.ring)
	medal:Hide()
	local heart = medal.inside:CreateTexture(nil, "ARTWORK")
	heart:SetPoint("CENTER")
	UI.Concentric(heart)
	UI.Shine(heart, medal.inside, "ARTWORK", 1)
	medal.heart = heart
	local hit = CreateFrame("Frame", nil, medal)
	hit:SetAllPoints()
	hit:SetMouseMotionEnabled(true)
	hit:SetMouseClickEnabled(false)
	hit:SetScript("OnEnter", function(self)
		if not medal.flash then UI.SetShine(heart, LIGHT.hover) end
		if mood then Shy.Hover.Show(self, Content()) end
	end)
	hit:SetScript("OnLeave", function(self)
		if not medal.flash then UI.SetShine(heart, 0) end
		Shy.Hover.Hide(self)
	end)
	plate.lead, plate.moodHit = medal, hit
	M.Seat(medal, false)
	plate:ArrangeName()
end

-- Shows mood `m` (1 to 3, or nil for none) with its damage `d` and loyalty `l`. Sets the heart, name and ring.
function M.Dress(plate, m, d, l)
	mood, damage, loyalty = m, d, l
	if not plate.moodHit then Build(plate) end
	local medal = plate.lead
	if m and medal.mood ~= m then
		local was = medal.mood
		medal.mood = m
		Theme.Mark(medal.heart, FACES[m])
		local ink = INKS[m]
		medal.heart:SetVertexColor(ink[1], ink[2], ink[3])
		if was then M.Flash(plate) end
	end
	local shown = m ~= nil
	if shown ~= medal:IsShown() then
		medal:SetShown(shown)
		plate:ArrangeName()
	end
	if ns.Portrait then ns.Portrait.Retint(plate) end
end

function M.Flash(plate)
	local medal, hit = plate.lead, plate.moodHit
	medal.flash = 0
	hit:SetScript("OnUpdate", function(self, elapsed)
		medal.flash = medal.flash + elapsed
		local k = 1 - medal.flash / LIGHT.fade
		if k <= 0 then
			medal.flash = nil
			self:SetScript("OnUpdate", nil)
			UI.SetShine(medal.heart, self:IsMouseOver() and LIGHT.hover or 0)
			return
		end
		UI.SetShine(medal.heart, LIGHT.flash * k)
	end)
end

-- Ringed: the dial past the frame, with the heart inside the ring's inner line. Not ringed: the heart alone,
-- leading the name at its height. Theme.Mark picks the drawn size nearest the heart's size on screen.
function M.Seat(medal, ringed)
	if medal.ringed == ringed then return end
	medal.ringed = ringed
	medal.face:SetShown(ringed)   -- the look's ring follows it (UI.LookRing)
	local side = ringed and medal.inner or ns.Layout.MOOD_IN
	medal:SetSize(ringed and medal.across or side, ringed and medal.across or side)
	local heart = medal.heart
	Theme.Plain(heart)
	heart:SetSize(side, side)
	if medal.mood then Theme.Mark(heart, FACES[medal.mood]) end
end

function M.Update()
	local frame = ns.Frames and ns.Frames.byKey.pet
	if not frame then return end
	local m, d, l = Read()
	-- A plate not built yet stays bare when there's no mood.
	if m == nil and not ns.Frames.Built(frame) then return end
	M.Dress(frame.plate, m, d, l)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("PET_UI_UPDATE")
events:RegisterUnitEvent("UNIT_PET", "player")
events:RegisterUnitEvent("UNIT_HAPPINESS", "pet")
events:SetScript("OnEvent", Shy.Clocked("ShyFrames mood", M.Update))
