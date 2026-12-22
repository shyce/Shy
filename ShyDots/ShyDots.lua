-- ShyDots: the damage your DoTs still have to deal, per mob. Registration, defaults, API, commands.
--
-- API (Shy.addons.Dots):
--   :IsOn()                true while casts are followed
--   :Coming(guid)          damage still to come on that mob and how many of your spells deal it; nil when none
--   :ComingOn(unit)        the same by unit token; nil when the unit's GUID is secret
--   :TickOn(unit, school)  true when a blow in that school landing now is one of your ticks there
--   :Breakdown(guid)       each spell's share, oldest first, as { school, coming, name }, and the total.
--                          The list is one table, refilled by the next call. Read it, don't keep it.
--   :BreakdownOn(unit)     the same by unit token
--   :Report()              what is followed now, as text
-- Bus: SHY_DOTS (guid) when a mob's coming damage changes.
-- Each addon draws it its own way. ShyPlates draws it on nameplates and ShyFrames on the target frame.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Dots",
	category = "combat",
	rest = { on = false },   -- asleep without a reload, nothing is marked
	icon = "Interface\\AddOns\\ShyDots\\Media\\ShyDots",
	smallIcon = "Interface\\AddOns\\ShyDots\\Media\\ShyDotsSmall",
	savedVariables = "ShyDotsDB",
	share = { settings = "on", mine = "spans ticks" },   -- a setup code carries the switch. What's learned stays
	defaults = {
		on = true,
		ticks = {},     -- learned tick size, by spell (and combo points spent)
		spans = {},     -- learned tick count, by spell
	},
})
ns.T = T

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

function T:OnLogin()
	ns.Track.Start()
end

function T:Coming(guid)
	return ns.Track.Coming(guid)
end

function T:ComingOn(unit)
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) then return nil end
	return ns.Track.Coming(guid)
end

function T:TickOn(unit, school)
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) then return false end
	return ns.Track.OnBeat(guid, school)
end

function T:Breakdown(guid)
	return ns.Track.Breakdown(guid)
end

function T:BreakdownOn(unit)
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) then return nil end
	return ns.Track.Breakdown(guid)
end

function T:Report()
	return ns.Track.Report()
end

function T:Forget()
	wipe(self.db.ticks)
	wipe(self.db.spans)
end

function T:Apply()
	ns.Track.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Through the list, so the row's apply runs and the rest of the family hears it.
local function Switch(on)
	Shy.Settings.Change("Dots", "on", on)
	T:Print(on and "tracking your DoTs." or "off.")
end

T:Command("on", "track your DoTs", function() Switch(true) end)
T:Command("off", "stop tracking your DoTs", function() Switch(false) end)
-- For debugging. Not listed.
T:Command("report", nil, function() Shy.UI.ShowCopyBox("ShyDots", T:Report()) end)
T:Command("forget", "forget the tick sizes learned so far", function()
	T:Forget()
	Shy.Settings.Refresh()
	T:Print("learned tick sizes forgotten.")
end)
