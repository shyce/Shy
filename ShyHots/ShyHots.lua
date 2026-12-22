-- ShyHots: the healing your heals over time still have to give, per friend. Registration, defaults, API, commands.
--
-- Other addons ask through ShyCore's Shy.Heals (IsOn, Size, BreakdownOn), filled in as this loads. It answers nil
-- while this addon is off or missing. The addon's methods:
--   :IsOn()              true while casts are followed
--   :Coming(guid)        healing still to come on that friend and how many of your spells give it; nil when none
--   :ComingOn(unit)      the same by unit token; nil when the unit's GUID is secret
--   :Breakdown(guid)     each spell's share, oldest first, as { school, coming, name }, and the total.
--                        The list is one table, refilled by the next call. Read it, don't keep it.
--   :BreakdownOn(unit)   the same by unit token
--   :HealSize(spell)     what one cast of that heal (a spell ID, any rank) heals on a friend. The tables' size
--                        with your healing power and talents; nil for a spell that isn't a one-friend heal
--   :Report()            what is followed now, as text
-- Bus: SHY_HOTS (guid) when a friend's coming healing changes. SHY_HEAL_SIZES when a heal's size may have changed.
-- Each addon draws it its own way. ShyFrames draws it past the end of the health bar.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Hots",
	category = "combat",
	rest = { on = false },   -- asleep without a reload, nothing is marked
	icon = "Interface\\AddOns\\ShyHots\\Media\\ShyHots",
	smallIcon = "Interface\\AddOns\\ShyHots\\Media\\ShyHotsSmall",
	savedVariables = "ShyHotsDB",
	share = { settings = "on", mine = "family healFamily heals shares spans" },   -- a setup code carries the switch. What's learned stays
	defaults = {
		on = true,
		shares = {},    -- learned tick size over the tables', by spell
		family = {},    -- the same by family, for a rank not seen yet
		spans = {},     -- learned tick count, by spell, where the aura runs longer than the tables say
		heals = {},     -- learned heal size over the tables', by spell
		healFamily = {},   -- the same by family
	},
})
ns.T = T

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

function T:OnLogin()
	ns.Track.Start()
	ns.Sizes.Start()
end

function T:HealSize(spell)
	return ns.Sizes.Size(spell)
end

function T:Coming(guid)
	return ns.Track.Coming(guid)
end

function T:ComingOn(unit)
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) then return nil end
	return ns.Track.Coming(guid)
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

Shy.Heals.Provide(T, {
	IsOn = function() return T:IsOn() end,
	Size = function(spell) return T:HealSize(spell) end,
	BreakdownOn = function(unit) return T:BreakdownOn(unit) end,
})

function T:Forget()
	wipe(self.db.shares)
	wipe(self.db.family)
	wipe(self.db.spans)
	wipe(self.db.heals)
	wipe(self.db.healFamily)
	Shy:Fire("SHY_HEAL_SIZES")
end

function T:Apply()
	ns.Track.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Through the list, so the row's apply runs and the rest of the family hears it.
local function Switch(on)
	Shy.Settings.Change("Hots", "on", on)
	T:Print(on and "tracking your HoTs." or "off.")
end

T:Command("on", "track your HoTs", function() Switch(true) end)
T:Command("off", "stop tracking your HoTs", function() Switch(false) end)
-- For debugging. Not listed.
T:Command("report", nil, function() Shy.UI.ShowCopyBox("ShyHots", T:Report()) end)
T:Command("forget", "forget the heal and tick sizes learned so far", function()
	T:Forget()
	Shy.Settings.Refresh()
	T:Print("learned sizes forgotten.")
end)
