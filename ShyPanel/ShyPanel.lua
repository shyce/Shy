-- ShyPanel: info bars that render small status plugins (gold, friends, mail, the clock). One or two main bars, plus
-- up to six extra bars made from a bar's menu or by dragging a plugin off its bar. Any addon of the family registers
-- plugins through Shy.Panel. This addon registers the base plugins (Plugins.lua) and renders all of them (Bars.lua).
--
-- Public (Shy.addons.Panel), API.lua:
--   T:Under()          whether the bar is rendered as the last row of ShyXP's piece under the action bars
--   T:Line(parent)     creates the line for that row, parented to `parent`. Hidden until the caller shows it
--   T:Room()           the height the bars docked under chat, the second chat window or the meter need there (the
--                      taller stack, seams included). nil when none is docked under any. Then the meter's alone
--   T:Refresh()        re-renders every plugin on every bar
-- Bus: "SHY_PANEL_PLACE" fires when the main layout or that room changes (ShyXP lays its row out again, ShyDock
-- refits).

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Panel",
	category = "interface",
	icon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanel",
	smallIcon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanelSmall",
	savedVariables = "ShyPanelDB",
	-- Which saved keys a shared setup code includes (Shy's Share.lua): `settings` are copied into the code (the
	-- second bar and each plugin's switch go through their rows), `mine` is never copied.
	share = { settings = "place second plugins", mine = "carried layouts" },
	-- The newer set of the layout in use, offered once (Shy.Recommend).
	recommend = function() return ns.Sets.Offer() end,
	defaults = {
		-- The main layout: where the main bars are made to dock. A bar you dock somewhere else yourself stays there.
		--   auto   the layout ShyDock's PanelPlace picks for the current screen layout
		--   own    both bars under the minimap, one under the other
		--   split  one bar under chat, one under the damage meter (under the minimap without the meter)
		--   under  one bar, the last row of ShyXP's piece under the action bars
		--   top    one bar across the top of the screen
		--   foot   one bar across the bottom of the screen
		place = "auto",
		-- Layout -> the revision of its set you're on, and your own bars there (Sets.lua). Your own bars hold:
		--   second   in "own" and "split": whether the second bar is shown. Off, its plugins join the first
		--   plugins  plugin id -> true or false. Unset: off with `only`, else the plugin's own default
		--   bars     plugin id -> the bar it is assigned to. "bar1" to "bar6": an extra bar, which exists while an
		--            enabled plugin is assigned to it. "left" or "right": a main bar. Unset: its default
		--   spots    bar key -> plugin id -> { side, n }, saved when a plugin is dropped. Bar keys: "one" (a main bar
		--            that holds every plugin), "left", "right", "bar1" ...
		--   tones    bar key -> "grey" or "accent". Unset: each plugin in its own colors
		--   tone     plugin id -> "color", "grey" or "accent". Unset: as its bar
		--   glass    bar key -> the bar's own background strength, 0 to 100. Unset: the Background setting
		layouts = {},
		carried = false,     -- true once CarryOver has copied the old ShyXP settings
	},
})
ns.T = T

function ns.Apply()
	if ns.Bars then ns.Bars.Apply() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- One-time migration. ShyXP used to draw this line itself. Copies its saved layout and its disabled plugins.
local function CarryOver(db)
	if db.carried then return end
	db.carried = true
	local xp = Shy.addons.XP
	local old = xp and xp.db and xp.db.facts
	if type(old) ~= "table" then return end
	db.place = old.place == "under" and "under" or "auto"
	-- (Written as the old keys were: the sorting below makes them your own bars.)
	for _, id in ipairs({ "friends", "guild", "gold", "durability", "bags", "mail", "fps", "latency", "clock" }) do
		if old[id] == false then
			db.plugins = type(db.plugins) == "table" and db.plugins or {}
			db.plugins[id] = false
		end
	end
end

-- The one-time steps an older save takes, in order, before the bars are made.
function ns.Migrate()
	local self = T
	-- (One-time migration: "own" was the old default, not a choice the player made. It becomes "auto".)
	self:Once("placeByLayout", function(db)
		if db.place == "own" then db.place = "auto" end
	end)
	CarryOver(self.db)
	-- (One-time migration: the single bar's own piece is gone. A place you gave that bar goes to the first bar, and
	-- the second bar is switched off, so you still see one bar where you put it.)
	self:Once("oneBarPiece", function(db)
		local hud = Shy.HUD
		-- (One bar you had moved, or put in an order of your own, stays one bar.)
		local moved = hud.Inherit and hud.Inherit("shypanel.right", "shypanel")
		if moved or (type(db.spots) == "table" and db.spots.one ~= nil) then db.second = false end
	end)
	-- (The same for its "when it shows" rule: the first bar takes it, unless it has one of its own.)
	self:Once("oneBarShows", function()
		local V = Shy.Visible
		local was = V and V.Saved and V.SetRule and V.Saved("shypanel")
		if not was then return end
		if not V.Saved("shypanel.right") then V.SetRule("shypanel.right", was) end
		V.SetRule("shypanel", nil)
	end)
	-- (One-time migration: the bars are kept by layout. An old save with nothing you chose is on the defaults;
	-- anything else is your own bars, kept as they were in every layout (Sets.lua).)
	self:Once("barsByLayout", function(db) ns.Sets.Migrate(db, ns.Sets.Ships) end)
	ns.Sets.Fresh()
end

function T:OnLogin()
	ns.Migrate()
	ns.Bars.Start()
	if ns.Row then ns.Row.Start() end
end

function T:OnSleep() ns.Apply() end
function T:OnWake() ns.Apply() end
