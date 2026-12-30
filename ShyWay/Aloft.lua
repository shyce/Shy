-- Shows your flight or ride on screen (Flight.lua and Ride.lua track it):
--   - flight times in the flight master's tooltips
--   - the "plate", a small countdown bar at the top of the screen (Shy.Top). It's hidden when ShyQuest is loaded,
--     because ShyQuest's arrow shows the countdown.
--   - the message at a boat stop: get off, or stay aboard (Shy.Notices)

local Shy = Shy
local UI, HUD, Maps, Flight = Shy.UI, Shy.HUD, Shy.Maps, Shy.Way.Flight
local T = Shy.Way
local C = UI.colors

local PLATE = { w = 232, h = 36, mark = 22, pad = 8, track = 3, clock = 34, every = 1 }   -- every: seconds between writes
local SAMPLE = { "Flying to Booty Bay", 0.62, "about 1:24" }   -- the example shown in Edit Mode
local OVER_SAID = 4          -- seconds "Landed" stays up

-- The flight master's tooltips

local function SayOffer(owner, slot)
	if T.asleep or GameTooltip:GetOwner() ~= owner then return end
	local seconds, timed = Flight.Offer(slot)
	if not seconds then return end
	local said = Flight.Clock(seconds) .. " in the air"
	if not timed then said = "About " .. said end
	local color = Shy.Theme.TRAVEL.flight
	GameTooltip:AddLine(said, color[1], color[2], color[3])
	GameTooltip:Show()
end

-- The flight master opens one of two maps. Each is hooked when its addon loads.
local hooked = {}
local function Hover(name)
	if hooked[name] then return end
	if name == "Blizzard_UIPanels_Game" then
		hooksecurefunc("TaxiNodeOnButtonEnter", function(button) SayOffer(button, button:GetID()) end)
	elseif name == "Blizzard_FlightMap" then
		-- Pins copy the mixin's functions when created, so this has to run before the first one.
		hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", function(pin)
			if pin.taxiNodeData then SayOffer(pin, pin.taxiNodeData.slotIndex) end
		end)
	else
		return
	end
	hooked[name] = true
end

-- The plate

-- Turns `f` into a plate. Fill it with f:Say(text, share, said, sign, hue): share is how much of the bar is filled
-- (0 to 1), said the time in words. sign and hue default to the flight's.
local function Plate(f)
	local color = Shy.Theme.TRAVEL.flight
	f:SetSize(PLATE.w, PLATE.h)
	UI.Panel(f, { hud = true, brackets = false })
	local wash = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	wash:SetPoint("TOPLEFT", 1, -1)
	wash:SetPoint("BOTTOMRIGHT", -1, 1)
	wash:SetColorTexture(1, 1, 1, 1)
	local mark = Maps.Mark(f, PLATE.mark)
	mark:SetPoint("CENTER", f, "LEFT", PLATE.pad + PLATE.mark / 2, 0)
	local inset = PLATE.pad * 2 + PLATE.mark
	local label = UI.Text(f, "", UI.TYPE.body, false, C.text)
	label:SetPoint("TOPLEFT", inset, -6)
	label:SetWordWrap(false)
	local clock = UI.Text(f, "", UI.TYPE.label, true, color)
	clock:SetPoint("TOPRIGHT", -PLATE.pad, -5)
	local words = UI.Text(f, "", UI.TYPE.small, false, C.dim)
	words:SetPoint("RIGHT", f, "BOTTOMRIGHT", -PLATE.pad, 8.5)
	local track = f:CreateTexture(nil, "ARTWORK")
	track:SetHeight(PLATE.track)
	track:SetPoint("BOTTOMLEFT", inset, 7)
	UI.Paint(track, C.rowEdge, 1)
	local fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
	fill:SetPoint("TOPLEFT", track, "TOPLEFT")
	fill:SetHeight(PLATE.track)
	f.label, f.clock, f.words, f.fill = label, clock, words, fill
	local function Wear(sign, hue)
		if sign == f.sign and hue == f.hue then return end
		f.sign, f.hue = sign, hue
		Shy.Gradient(wash, "HORIZONTAL", hue[1], hue[2], hue[3], 0.16, hue[1], hue[2], hue[3], 0.03)
		mark:Set(sign, hue, false)
		UI.Ink(clock, hue)
		UI.Paint(fill, hue, 1)
	end
	function f:Say(text, share, said, sign, hue)
		Wear(sign or "flight", hue or color)
		if text == self.text and share == self.share and said == self.said then return end
		self.text, self.share, self.said = text, share, said
		-- Splits "about 1:23" or "1:05 so far" to show the time large and the words small. "landing" has no time.
		local before, time, after = said:match("^(.-)%s*(%d+:%d%d)%s*(.*)$")
		if not time then before, time, after = "", said, "" end
		local small = before ~= "" and before or after
		label:SetText(text)
		clock:SetText(time)
		words:SetText(small)
		local room = PLATE.w - inset - PLATE.pad
		label:SetWidth(math.max(20, room - math.max(PLATE.clock, clock:GetStringWidth()) - 8))
		local span = math.max(20, room - (small ~= "" and words:GetStringWidth() + 5 or 0))
		track:SetWidth(span)
		fill:SetWidth(math.max(0.01, span * share))
		fill:SetShown(share > 0)
	end
	return f
end

local function Sample(parent)
	local f = Plate(CreateFrame("Frame", nil, parent))
	f:Say(SAMPLE[1], SAMPLE[2], SAMPLE[3])
	return f
end

local box, face
local over                   -- the "Landed" message: { text, sign, color, till }
local riding                 -- the last ride from SHY_RIDE

local function Over()
	if over and GetTime() < over.till then return over end
	over = nil
	return nil
end

-- The ride to count down. nil for a tram whose time is up: it has arrived.
local function Riding()
	local ride = T.Riding()
	if ride and ride.tram and not T.RideLeft() then return nil end
	return ride
end

local function Up()
	if T.asleep then return false end
	return Flight.Now() ~= nil or Riding() ~= nil or Over() ~= nil
end

local function Fill()
	local label, _, share, said = Flight.Left()
	if label then
		face:Say(label, share, said)
		return
	end
	if Flight.Now() then
		-- Left() is nil after asking to land early on a path we don't have: no telling where it lands.
		face:Say("Landing early", 0, "")
		return
	end
	local ride = Riding()
	if ride then
		label, _, share, said = T.RideLeft()
		local look = T.RIDES[ride.by] or T.RIDES.boat
		local via = T.RideNext and T.RideNext()
		if label and via then label = label .. ", via " .. via.name end
		face:Say(label or look.word, share or 0, said or "", look.sign or "flight", look.color)
		return
	end
	local said = Over()
	if said then
		face:Say(said.text, 0, "", said.sign, said.color)
		return
	end
	face:Say(SAMPLE[1], SAMPLE[2], SAMPLE[3])
end

local function Again()
	HUD.Update(box)
	Shy.Top.Apply()
	Fill()
end

-- The message once a flight or ride is over.
local function Say(text, sign, color)
	over = { text = text, sign = sign, color = color, till = GetTime() + OVER_SAID }
	C_Timer.After(OVER_SAID + 0.1, Again)
end

local function Build()
	box = HUD.Create({
		id = "shy.flight", title = "Flight or ride",
		group = "trackers",
		width = PLATE.w, height = PLATE.h,
		point = { "TOP", "TOP", 0, -4 },
		shown = function() return Up() and Shy.addons.Quest == nil end,
		away = function() return Shy.addons.Quest ~= nil end,
		sample = function() if box then Again() end end,
		top = { order = 25, sample = Sample, passing = true,
			empty = function() return not Up() and not HUD.Sampling(box) end },
	})
	face = Plate(CreateFrame("Frame", nil, box))
	face:SetPoint("TOPLEFT")
	HUD.Manage(box, face)
	-- Only the time left needs this. Everything else calls Again. A tram's time runs out with no event, so the plate is
	-- hidden from here then.
	local wait = 0
	local Write = Shy.Clocked("flight plate: the time left", function()
		if Up() or HUD.Sampling(box) then Fill() else Again() end
	end)
	face:SetScript("OnUpdate", function(_, elapsed)
		wait = wait - elapsed
		if wait > 0 then return end
		wait = PLATE.every
		Write()
	end)
	local flying
	Shy:On("SHY_FLIGHT", function(flight)
		if flight then
			flying = true
		elseif flying then
			flying = nil
			Say("Landed", "flight", Shy.Theme.TRAVEL.flight)
		end
		Again()
	end)
	Shy:On("SHY_RIDE", function(ride)
		if ride then
			riding = ride
		elseif riding then
			local look = T.RIDES[riding.by] or T.RIDES.boat
			riding = nil
			Say("Off the " .. look.word:lower(), look.sign or "flight", look.color)
		end
		Again()
	end)
	-- "way": ShyWay was turned off or on.
	Shy:On("SHY_TERRAIN", function(why) if why == "way" then Again() end end)
	Again()
end

-- The message at a boat stop (Shy.Way.RideHalt). If we don't know where you're going, it gives you both choices.
-- off and stay are the seconds it's shown.
local HALT = { id = "shyway-halt", priority = 15, off = 10, stay = 8 }
local halted                 -- the stop last shown: { stop, off = whether you get off there }

local function Halt()
	if not Shy.Notices or T.asleep then return end
	local halt = T.RideHalt and T.RideHalt()
	if halt and halted and halted.stop == halt.stop and halted.off == halt.off then return end
	if not halt then
		-- "Stay aboard" goes once the boat leaves. "Get off here" stays until its time is up.
		if halted and not halted.off then Shy.Notices.Voice(HALT.id, nil) end
		halted = nil
		return
	end
	halted = { stop = halt.stop, off = halt.off }
	local ride = T.Riding()
	local look = ride and T.RIDES[ride.by] or T.RIDES.boat
	local voice = { priority = HALT.priority, color = look.color }
	local here = halt.stop.name or ""
	if halt.off then
		voice.glyph, voice.color, voice.pulse, voice.hold = "alert", C.alert, true, HALT.off
		voice.title, voice.under = "Get off here", here
		PlaySound(SOUNDKIT.ALARM_CLOCK_WARNING_2, "Master")
	else
		local onward = halt.onward and halt.onward.name or ""
		voice.glyph, voice.hold = "go", HALT.stay
		if halt.goal then
			voice.title, voice.under = "Stay aboard", "Your stop is " .. onward
		else
			voice.title, voice.under = here, "Get off, or stay on for " .. onward
		end
	end
	Shy.Notices.Voice(HALT.id, voice)
end

Shy:On("SHY_RIDE", Halt)
Shy:On("SHY_TERRAIN", function(why)
	if why ~= "way" or not (T.asleep and halted and Shy.Notices) then return end
	Shy.Notices.Voice(HALT.id, nil)
	halted = nil
end)

Shy:On("SHY_LOGIN", function()
	for _, name in ipairs({ "Blizzard_UIPanels_Game", "Blizzard_FlightMap" }) do
		if C_AddOns.IsAddOnLoaded(name) then Hover(name) end
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("ADDON_LOADED")
	events:SetScript("OnEvent", function(_, _, name) Hover(name) end)
	Build()
end)
