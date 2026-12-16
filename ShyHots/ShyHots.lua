-- ShyHots: what your heals over time still have to heal, friend by friend. Registration, defaults, API, commands.
--
-- Other addons ask through ShyCore's Shy.Heals (IsOn, Size, BreakdownOn), filled here as it loads; nil answers while
-- this addon is off or not here. The addon's own methods:
--   :IsOn()              true while casts are being followed
--   :Coming(guid)        healing still to come on that friend (a plain number) and how many of your spells
--                        make it; nil when none
--   :ComingOn(unit)      the same by unit token; nil when the game keeps the unit's identity secret
--   :Breakdown(guid)     each spell's own share, oldest first, as { school, coming, name }, and the total.
--                        The list is one table, filled again by the next call: read it, don't keep it.
--   :BreakdownOn(unit)   the same by unit token
--   :HealSize(spell)     what one cast of that heal (a spell ID, any rank) heals on a friend: the tables' size
--                        with your healing power and talents; nil for a spell that is no heal on one friend
--   :Report()            what is being followed now, as text
-- Bus: SHY_HOTS (guid) when a friend's coming healing changes; SHY_HEAL_SIZES when a heal's size may have.
-- The look is each addon's own: ShyFrames draws it past the end of the health someone has.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Hots",
	category = "combat",
	rest = { on = false },   -- off with no reload: nothing marked
	icon = "Interface\\AddOns\\ShyHots\\Media\\ShyHots",
	smallIcon = "Interface\\AddOns\\ShyHots\\Media\\ShyHotsSmall",
	savedVariables = "ShyHotsDB",
	share = { settings = "on", mine = "family healFamily heals shares spans" },   -- what a code of your setup carries; what it learned stays
	defaults = {
		on = true,
		shares = {},    -- learned: how much more (or less) a spell's tick is than its own numbers say, by spell
		family = {},    -- the same by the spell's family, for a rank not seen yet
		spans = {},     -- learned: the number of ticks, by spell, where one runs longer than its own numbers say
		heals = {},     -- learned: how much more (or less) a heal heals than its own numbers say, by spell
		healFamily = {},   -- the same by the spell's family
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

local function Switch(on)
	T.db.on = on
	T:Apply()
	T:Print(on and "tracking your HoTs." or "off.")
end

T:Command("on", "track your HoTs", function() Switch(true) end)
T:Command("off", "stop tracking your HoTs", function() Switch(false) end)
-- For finding faults: what is tracked, to copy. Not listed.
T:Command("report", nil, function() Shy.UI.ShowCopyBox("ShyHots", T:Report()) end)
T:Command("forget", "forget the heal and tick sizes learned so far", function()
	T:Forget()
	Shy.Settings.Refresh()
	T:Print("learned sizes forgotten.")
end)
