-- The game's resting zzz on your frame (ns.Rest, T.db.rest), off the portrait or on the top edge without one.
-- Only our own regions change, so it works in combat. The frame under it takes the clicks.

local ADDON, ns = ...
local T = ns.T

local R = {}
ns.Rest = R

-- The game's zzz flipbook, 6 by 7 frames over 1.5 seconds, as its player frame runs it.
local ART = { atlas = "UI-HUD-UnitFrame-Player-Rest-Flipbook", rows = 7, columns = 6, frames = 42, time = 1.5 }
-- Size is `share` of the portrait side (the game uses 30 on 60), at least `least`. `degrees` from the bars' side picks
-- the spot on the portrait edge (Portrait.Spot). `up` and `on` lift it from there, as shares of its size.
-- With no portrait `bare` is the size and `inset` is its center in from the frame's end.
local SEAT = { share = 0.5, least = 22, degrees = 50, up = 0.3, on = 0.2, bare = 24, inset = 26 }

local fighting = false
local zzz   -- holder on your plate, built when first needed

local function Wanted()
	if not T.db.rest or fighting then return false end
	local resting = IsResting()
	return not issecretvalue(resting) and resting == true
end

local function Build(plate)
	local holder = CreateFrame("Frame", nil, plate.overlay)
	holder:Hide()
	local art = holder:CreateTexture(nil, "ARTWORK")
	art:SetAtlas(ART.atlas)
	art:SetAllPoints()
	local loop = holder:CreateAnimationGroup()
	loop:SetLooping("REPEAT")
	local book = loop:CreateAnimation("FlipBook")
	book:SetTarget(art)
	book:SetDuration(ART.time)
	book:SetSmoothing("NONE")
	book:SetFlipBookRows(ART.rows)
	book:SetFlipBookColumns(ART.columns)
	book:SetFlipBookFrames(ART.frames)
	book:SetFlipBookFrameWidth(0)
	book:SetFlipBookFrameHeight(0)
	holder:SetScript("OnShow", function() loop:Play() end)
	holder:SetScript("OnHide", function() loop:Stop() end)
	holder:SetMouseMotionEnabled(true)
	holder:SetMouseClickEnabled(false)
	holder:SetScript("OnEnter", function(self)
		Shy.Hover.Show(self, { title = "Resting", sections = { { rows = {
			{ text = "You're in an inn or a city. Log out here and you build rested XP." },
		} } } })
	end)
	holder:SetScript("OnLeave", function(self) Shy.Hover.Hide(self) end)
	holder.plate, holder.art, holder.loop = plate, art, loop
	zzz = holder
	return holder
end

-- Runs on every plate layout.
function R.Seat(plate)
	if plate.kind ~= "player" then return end
	local holder = zzz
	if not holder or holder.plate ~= plate then
		if not Wanted() then return end
		if holder then holder:Hide() end
		holder = Build(plate)
		holder:Show()
	end
	local spot = ns.Portrait and ns.Portrait.Spot
	local x, y
	if spot then x, y = spot(plate, SEAT.degrees) end
	local box = plate.portrait
	local size
	if x then
		size = math.max(SEAT.least, box.side * SEAT.share)
		local mirrored = ns.Layout.Mirrored(plate.kind)
		x = x + (mirrored and -1 or 1) * size * SEAT.on
		y = y - size * SEAT.up
	else
		size = SEAT.bare
		x, y = SEAT.inset, 0
	end
	local key = x .. ":" .. y .. ":" .. size
	if holder.at ~= key then
		holder.at = key
		holder:ClearAllPoints()
		holder:SetPoint("CENTER", plate.owner, "TOPLEFT", x, -y)
		holder:SetSize(size, size)
	end
end

function R.Update()
	local frame = ns.Frames and ns.Frames.byKey.player
	if not frame then return end
	local want = Wanted()
	if want and not (zzz and zzz.plate == frame.plate) then R.Seat(frame.plate) end
	if zzz and zzz:IsShown() ~= want then zzz:SetShown(want) end
end

function R.Shown()
	return zzz ~= nil and zzz:IsShown()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:SetScript("OnEvent", Shy.Clocked("ShyFrames rest", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		fighting = true
	elseif event == "PLAYER_REGEN_ENABLED" then
		fighting = false
	elseif event == "PLAYER_ENTERING_WORLD" then
		fighting = InCombatLockdown() == true
	end
	R.Update()
end))
