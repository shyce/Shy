-- Shows the pins other players share with you (Share.lua). A suggested route is a row in ShyCore's group window
-- (Shy.Party) with Accept and Decline. A ping is a short message at the top of the screen (Shy.Notices).

local Way = Shy.Way
local Share = Way.Share
local UI = Shy.UI
local C = UI.colors

local K = {
	PINGED = 8,                     -- seconds a ping is shown
}
local DOT = "  \194\183  "

local function Minutes(seconds)
	if seconds < 60 then return "under a minute" end
	return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end

local Refresh
-- Always the same function: a journey remembers who to call by it.
local function Timed() Refresh() end

-- Returns "Goldshire  ·  Elwynn Forest 42.1, 65.0  ·  4 min". offer.away caches the last part, false if there's none.
-- While the time is still being worked out it isn't cached, and Timed updates the row.
local function Says(offer)
	local parts = {}
	if offer.title ~= ("%s's pin"):format(offer.from) then parts[#parts + 1] = offer.title end
	parts[#parts + 1] = offer.where
	local away = offer.away
	if away == nil then
		local seconds, yards, working = Share.Away(offer, Timed)
		away = seconds and Minutes(seconds) or yards and ("%d yd"):format(math.floor(yards + 0.5)) or false
		if not working then offer.away = away end
	end
	if away then parts[#parts + 1] = away end
	return table.concat(parts, DOT)
end

local function Accept(row) Share.Accept(row.offer) end
local function Decline(row) Share.Decline(row.offer) end
local function Show(row) Shy.Maps.Open(row.offer.map) end

-- Rebuilds the rows. `what` and `record` come from SHY_WAY_SHARE. A new offer plays a sound once.
Refresh = function(what, record)
	local Party = Shy.Party
	if not Party then return end
	if what == "offer" and record and not record.rung then
		record.rung = true
		PlaySound(SOUNDKIT.UI_WORLDQUEST_START)
	end
	local rows = {}
	for _, offer in ipairs(Share.Offers()) do
		rows[#rows + 1] = { key = offer.key, offer = offer, from = offer.from, color = Share.Color(offer.class),
			says = Says(offer), at = offer.at, till = offer.till, accept = Accept, decline = Decline, show = Show }
	end
	Party.Offers(rows)
end

local function Pinged(ping)
	local head = Shy.Notices
	if not (head and head.Voice) then return end
	local color = Share.Color(ping.class) or C.text
	local mark = ping.mark and ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t "):format(ping.mark) or ""
	head.Voice("shyway-ping", { priority = 6, hold = K.PINGED, glyph = "go", color = color, lamp = color, pulse = true,
		title = mark .. ping.title, under = ping.from .. " pinged it",
		click = function() Share.Lead(ping) end })
end

Shy:On("SHY_WAY_SHARE", function(what, record)
	if what == "offer" or what == "gone" then
		Refresh(what, record)
	elseif what == "ping" then
		Pinged(record)
	end
end)

Shy:On("SHY_LOGIN", function()
	if not Shy.Party then return end
	Shy.Party.Setting("routes", {
		label = "Suggested routes", hint = "Places your friends send you, to take or leave.",
		shown = function() return not Way.asleep end,
		get = Share.On,
		set = function(on) Shy.Settings.Change("Way", "routes", on) end,
	})
	Refresh()
end)

-- nil leaves it out of the /shy list.
Shy.Command("routes", nil, function()
	if Way.asleep then return end
	Shy.Settings.Change("Way", "routes", not Share.On())
	Shy.addons.Way:Print(Share.On() and "suggested routes are on." or "suggested routes are off.")
end)
