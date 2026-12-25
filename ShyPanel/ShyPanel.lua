-- Info bars that show small plugins: gold, friends, mail, the clock.
--
-- There are one or two main bars, and up to six extra bars you make yourself. Any Shy addon can add a plugin through
-- Shy.Panel (ShyCore). Plugins.lua adds the basic ones, Bars.lua draws the bars, and Sets.lua holds what each layout
-- shows by default.
--
-- "Place" means where the main bars go (db.place). "Layout" means ShyDock's screen layout.
--
-- For other addons, as Shy.addons.Panel:
--   T:Under()          true while the bar is the bottom row of ShyXP's bars, under the action bars
--   T:Line(parent)     creates the frame for that row, hidden
--   T:Room()           two heights: the tallest stack of bars docked under chat, the second chat or the damage meter,
--                      then the meter's stack alone. Each is nil when there's no bar
--   T:Refresh()        redraws every plugin
-- Fires SHY_PANEL_PLACE when the place or those heights change. ShyXP and ShyDock lay themselves out again.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Panel",
	category = "interface",
	icon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanel",
	smallIcon = "Interface\\AddOns\\ShyPanel\\Media\\ShyPanelSmall",
	savedVariables = "ShyPanelDB",
	-- For shared setup codes: `settings` are included, `mine` is left out.
	share = { settings = "place second plugins", mine = "carried layouts" },
	recommend = function() return ns.Sets.Offer() end,
	defaults = {
		-- Where the main bars dock by default. One you dock somewhere else stays there.
		--   auto   whichever suits the screen layout
		--   own    two bars under the minimap
		--   split  one under chat, one under the second chat, the damage meter or the minimap, whichever is there
		--   under  one bar under the action bars, as part of ShyXP's bars
		--   top    one bar across the top of the screen
		--   foot   one bar across the bottom of the screen
		place = "auto",
		-- By layout: which revision of its default bars you have, and your own bars if you changed them (Sets.lua).
		-- Your own bars have these fields. A bar key is "left", "right", "bar1" to "bar6", or "one" for a main bar
		-- that shows everything.
		--   second   false hides the second bar, and its plugins join the first
		--   plugins  plugin id -> shown or not. nil: the default
		--   bars     plugin id -> "left", "right" or an extra bar ("bar1" to "bar6"). nil: the default
		--   spots    bar key -> plugin id -> { side, n, keep }: its group, its index there, and true if it should be
		--            the last to go when the bar is too narrow
		--   tones    bar key -> "grey" or "accent". nil: each plugin's colors
		--   tone     plugin id -> "color", "grey" or "accent". nil: the bar's
		--   glass    bar key -> background opacity, 0 to 100. nil: the Background setting
		--   loose    true once you drag the bar off the row under the action bars (Row.lua)
		layouts = {},
		carried = false,     -- CarryOver has run
	},
	-- Flags of the one-time updates to old saves (ns.Migrate).
	keep = { carried = true, placeByLayout = true, oneBarPiece = true, oneBarShows = true, barsByLayout = true },
})
ns.T = T

function ns.Apply()
	if ns.Bars then ns.Bars.Apply() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Copies the place and hidden plugins from ShyXP's settings, where old saves have them.
local function CarryOver(db)
	if db.carried then return end
	db.carried = true
	local xp = Shy.addons.XP
	local old = xp and xp.db and xp.db.facts
	if type(old) ~= "table" then return end
	db.place = old.place == "under" and "under" or "auto"
	-- Written in the old format. barsByLayout converts it.
	for _, id in ipairs({ "friends", "guild", "gold", "durability", "bags", "mail", "fps", "latency", "clock" }) do
		if old[id] == false then
			db.plugins = type(db.plugins) == "table" and db.plugins or {}
			db.plugins[id] = false
		end
	end
end

-- Updates older saves. The order matters, and it has to run before the bars are created.
function ns.Migrate()
	local self = T
	-- "own" used to be the default, so it doesn't mean the player picked it.
	self:Once("placeByLayout", function(db)
		if db.place == "own" then db.place = "auto" end
	end)
	CarryOver(self.db)
	-- The single bar used to be a separate HUD piece, "shypanel". The first bar takes its position. If you had moved
	-- or reordered it, the second bar is turned off so you still have one.
	self:Once("oneBarPiece", function(db)
		local hud = Shy.HUD
		local moved = hud.Inherit and hud.Inherit("shypanel.right", "shypanel")
		if moved or (type(db.spots) == "table" and db.spots.one ~= nil) then db.second = false end
	end)
	-- The same for its "when it shows" setting, unless the first bar already has one.
	self:Once("oneBarShows", function()
		local V = Shy.Visible
		local was = V and V.Saved and V.SetRule and V.Saved("shypanel")
		if not was then return end
		if not V.Saved("shypanel.right") then V.SetRule("shypanel.right", was) end
		V.SetRule("shypanel", nil)
	end)
	-- Bars used to be saved once for all layouts.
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
