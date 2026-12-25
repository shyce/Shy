-- The settings page, and the "Where should your info bars go?" question in setup.
-- What belongs to a single bar (where it's docked, its background and colors) is in that bar's right-click menu.

local ADDON, ns = ...
local T, B = ns.T, ns.Bars
local UI = Shy.UI

ns.RefreshOptions = Shy.Settings.Refresh

local list = {
	{ section = "Where" },
	{ key = "place", label = "Where they go", apply = B.Placed, items = B.PLACES, dropdown = true,
		words = "info bar panel place under action bars chat meter map top bottom screen edge two one layout dock stack",
		desc = "Where your bars start out. Right-click a bar to dock that one somewhere else." },
	{ note = "There's no room under your action bars, so your bars are under the map.", alert = true,
		shown = function() return B.Wanted() == "under" and not B.RowFree() end },
	{ key = "second", label = "Second bar", sub = true, shown = B.Pairs, apply = ns.Apply,
		words = "info bar panel two split left chat",
		-- Saved with the bars for this layout (Sets.lua), not directly in T.db.
		get = function() return B.Data().second ~= false end,
		set = function(on)
			if (B.Data().second ~= false) ~= (on and true or false) then B.Mine().second = on and true or false end
		end,
		default = function()
			local S = ns.Sets
			return S.Defaults(S.key, S.Rev(), S.place).second ~= false
		end,
		desc = "Your friends, gold and bags show on a second bar. With this off, they join the first one." },
	{ id = "newBar", label = "New bar", button = "Add", words = "info bar panel extra more create another",
		shown = function() return B.Lead() ~= nil end,
		enabled = function() return B.Slot() ~= nil, B.FULL end,
		says = function() return ("%d of %d"):format(B.Extras(), B.K.extras) end,
		desc = "Pick what it starts with. Then drag more onto it, or dock it anywhere.",
		run = function(button) UI.DropMenu(button, function(root) B.NewRows(root) end) end },
	{ section = "Plugins" },
}

local told = {}   -- plugin ids that have a row
local function Row(plugin)
	told[plugin.id] = true
	local id = plugin.id
	return { key = "plugins." .. id, label = plugin.label or id, desc = plugin.desc, words = "plugin info bar",
		default = function() return B.Default(plugin) end,
		shown = function() return Shy.Panel.Fits(plugin) end,
		get = function() return B.Showing(plugin) end,
		set = function(on)
			-- Writing anything makes the bars your own, so skip it when nothing changes.
			if B.Showing(plugin) ~= (on and true or false) then
				B.ClaimFor(plugin)
				B.Mine().plugins[id] = on and true or false
			end
			ns.Apply()
		end }
end
for _, plugin in ipairs(Shy.Panel.List()) do list[#list + 1] = Row(plugin) end

-- "When it shows", for each bar in use. The row under the action bars has none, since it's part of ShyXP's bars.
if Shy.Settings.Shows then
	local function Main()
		local place = B.Place()
		return place ~= nil and place ~= "under"
	end
	Shy.Settings.Shows(list, "shypanel.right", "Info bar shows", { shown = Main, words = "info bar panel" })
	Shy.Settings.Shows(list, "shypanel.left", "Second bar shows", { shown = function() return B.Pairs() and B.Data().second ~= false end,
		words = "info bar panel" })
	for n, key in ipairs(B.KEYS) do
		Shy.Settings.Shows(list, "shypanel." .. key, B.SHOWS:format(n),
			{ shown = function() return B.Live(key) end, words = "info bar panel extra own" })
	end
end
list[#list + 1] = Shy.Settings.Layout("Move, size and dock your info bars.", "shypanel.right")
T:Settings(list)

-- Plugins from addons that load later.
Shy:On("SHY_PANEL_PLUGIN", function(id)
	if told[id] then return end
	local plugin = Shy.Panel.Get(id)
	if plugin then T:Settings({ Row(plugin) }) end
end)

if Shy.Pieces and Shy.Pieces.Add then
	local function Tile(value, title, say, glyph) return { value = value, title = title, say = say, glyph = glyph } end
	Shy.Pieces.Add({ id = "Panel.place", group = "Your bars", addon = "Panel", key = "place", kind = "choice",
		title = "Info bars", ask = "Where should your info bars go?",
		choices = {
			Tile("auto", "Wherever fits", "They go where your screen has room.", "window"),
			Tile("own", "Under the map", "Two bars under your minimap.", "pin"),
			Tile("split", "Chat and meter", "One bar under chat, one under the meter.", "talk"),
			Tile("under", "Under your action bars", "One bar under your action bars.", "use"),
			Tile("top", "Top of the screen", "One bar across the top.", "up"),
			Tile("foot", "Bottom of the screen", "One bar across the bottom.", "gauge"),
			Tile("off", "Hidden", "No info bars on your screen.", "hide"),
		},
		get = function() return T.db.place end,
		set = function(v) Shy.Settings.Change("Panel", "place", v) end })
end
