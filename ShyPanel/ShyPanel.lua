-- Info bars: the small things you look at ten times an hour, as plugins on one quiet bar or two. Every part of the
-- family can publish one (Shy.Panel); this addon publishes the base ones (Plugins.lua) and hosts them all (Bars.lua).
--
-- Public (Shy.addons.Panel), API.lua:
--   T:Under()          the bar stands under your action bars, as the last row of ShyXP's piece there
--   T:Line(parent)     a whole bar's line for that row. Hidden: shown once placed
--   T:Room()           what the two bars take under chat and the meter (a bar and its seam), nil unless split
--   T:Refresh()        every line says its plugins again
-- Bus: "SHY_PANEL_PLACE" as where the bars stand changes (ShyXP stands its row again, ShyDock refits).

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Panel",
	category = "interface",
	icon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanel",
	smallIcon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanelSmall",
	savedVariables = "ShyPanelDB",
	-- What a code of your setup carries.
	share = { settings = "place second plugins bars", places = "spots", mine = "carried",
		range = { spots = { 1, 40 } }, items = { spots = { "left", "mid", "right" } } },
	defaults = {
		-- auto (where your layout keeps room for them: ShyDock's PanelPlace) | under (the last row under your action
		-- bars, with ShyXP) | own (one bar, under the map) | split (two: yours under chat, stats under the damage
		-- meter or the map)
		place = "auto",
		second = true,       -- split: the bar under chat
		plugins = {},        -- by id: on or off (unset: as the plugin starts)
		bars = {},           -- by id: "left" or "right" when split (unset: the plugin's own)
		spots = {},          -- by line ("one", "left", "right"), by id: where you dragged it ({ side, n })
		carried = false,     -- the line ShyXP had before, carried over once
	},
})
ns.T = T

function ns.Apply()
	if ns.Bars then ns.Bars.Apply() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The line ShyXP had before this addon, carried over once: where it stood and what it showed.
local function CarryOver(db)
	if db.carried then return end
	db.carried = true
	local xp = Shy.addons.XP
	local old = xp and xp.db and xp.db.facts
	if type(old) ~= "table" then return end
	db.place = old.place == "under" and "under" or "auto"
	for _, id in ipairs({ "friends", "guild", "gold", "durability", "bags", "mail", "fps", "latency", "clock" }) do
		if old[id] == false then db.plugins[id] = false end
	end
end

function T:OnLogin()
	-- (One bar under the map was the default, never a pick: once, where your layout keeps room for them.)
	self:Once("placeByLayout", function(db)
		if db.place == "own" then db.place = "auto" end
	end)
	CarryOver(self.db)
	ns.Bars.Start()
end

function T:OnSleep() ns.Apply() end
function T:OnWake() ns.Apply() end
