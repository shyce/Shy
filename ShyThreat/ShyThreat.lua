-- Who has aggro and who is about to pull it, for the mob you're fighting.
-- Read.lua reads the game. Meter.lua draws it.
--
-- Public (Shy.addons.Threat):
--   T:Mob()      the unit the meter reads now ("mouseover", "target", "targettarget", "pettarget"), or nil
--   T:Rows()     the rows shown, in order: { unit, name, class, pet, tanking, status, scaled, lead, me, readable }
--   T:IsTank()   whether the meter reads you as the tank (Shy.ThreatRole, shared with the nameplates)
--   T:Piece()    the meter as a piece of a planned screen ({ id, width, height, scale, head, row, rows }), or nil
--                while off. Fires SHY_THREAT_PIECE when it changes.
--   T:Room()     sizes the meter again after a screen layout gave it room for more or fewer rows

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Threat",
	category = "combat",
	rest = { on = false },   -- turned off without a reload
	icon = "Interface\\AddOns\\ShyThreat\\Media\\ShyThreat",
	smallIcon = "Interface\\AddOns\\ShyThreat\\Media\\ShyThreatSmall",
	savedVariables = "ShyThreatDB",
	share = { settings = "hover on pets rows warn when" },   -- the settings a setup code carries
	defaults = {
		on = true,
		when = "combat",      -- "combat" skips fights alone (no group, no pet). "always" keeps the last fight up.
		                      -- "group" shows group fights only. Edit Mode always shows it.
		rows = 6,             -- planned height until you size it. More rows scroll.
		pets = true,
		hover = true,         -- in combat, the nameplate under the mouse picks the mob
		warn = true,          -- the header lights near the pull, or as the next player nears you when tanking
		-- Your role and the warning sound live in ShyCore (Shy.ThreatRole, Shy.ThreatSound).
	},
})
ns.T = T

local appliers = {}
ns.appliers = appliers

-- Choices for T.db.when, shared by the settings and the meter's menu.
ns.WHEN = {
	{ value = "combat", text = "In combat" },
	{ value = "always", text = "Always" },
	{ value = "group",  text = "In group fights" },
}

function ns.Apply()
	-- After a layout switch in combat, SHY_LAYOUT_ARRIVE calls this when combat ends.
	local editor = Shy.HUD.Editor
	if editor and editor.late then return end
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The damage meter's bars can have another size there, and a specialization change may send no EDIT_MODE_LAYOUTS_UPDATED.
Shy:On("SHY_LAYOUT_ARRIVE", function() ns.Apply() end)

function T:IsTank() return Shy.ThreatRole() == "tank" end

function T:Mob() return ns.Read.mob end
function T:Rows() return ns.Read.rows end

function T:OnLoad()
	-- Moves a role saved by an older version into Shy.ThreatRole, and drops its unused sound setting.
	Shy.AdoptThreatRole(self.db.role)
	self.db.role, self.db.sound = nil, nil
end

function T:OnLogin()
	ns.Meter.Start()
end

-- Debug commands. Not listed in the help.
T:Command("test", nil, function()
	ns.Meter.Try()
	T:Print("a made-up fight for ten seconds, so you can see and place the meter.")
end)
T:Command("report", nil, function()
	Shy.UI.ShowCopyBox("ShyThreat", ns.Read.Report())
end)
