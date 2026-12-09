-- Settings rows: the main layout, the second bar's switch, "New bar", one on/off row per plugin, a visibility rule
-- per bar, and the Edit Mode link. A plugin registered after this file runs gets its row when it is registered. The
-- row of a plugin that does not fit this character is hidden. An extra bar's visibility row is shown only while that
-- bar is in use. Setup offers the main layout as tiles. What belongs to one bar (where it is docked, its background,
-- its colors, which plugins it holds) is changed on the bar itself: its right-click menu, a drag, Edit Mode.

local ADDON, ns = ...
local T, B = ns.T, ns.Bars
local UI = Shy.UI

ns.RefreshOptions = Shy.Settings.Refresh

local list = {
	{ section = "Where" },
	{ key = "place", label = "Where they go", apply = B.Placed, items = B.PLACES, dropdown = true,
		words = "info bar panel place under action bars chat meter map top bottom screen edge two one layout dock stack",
		desc = "Where your bars start out. Right-click a bar to dock that one somewhere else." },
	{ note = "Your XP bar isn't under your action bars, so your bars are under the map.", alert = true,
		shown = function() return B.Wanted() == "under" and not B.Under() end },
	{ key = "second", label = "Second bar", sub = true, shown = B.Pairs, apply = ns.Apply,
		words = "info bar panel two split left chat",
		-- (Kept in this layout's bars, made yours by the change. Its default: whether the layout's set has two.)
		get = function() return B.Data().second ~= false end,
		set = function(on)
			if (B.Data().second ~= false) ~= (on and true or false) then B.Mine().second = on and true or false end
		end,
		default = function()
			local S = ns.Sets
			return S.Defaults(S.key, S.Rev(), S.place).second ~= false
		end,
		desc = "Your friends, gold and bags get a bar of their own. Off, they join the first bar." },
	{ id = "newBar", label = "New bar", button = "Add", words = "info bar panel extra more create another",
		shown = function() return B.Lead() ~= nil end,
		says = function() return ("%d of %d"):format(B.Extras(), B.K.extras) end,
		desc = "Pick what it starts with. Then drag more onto it, or dock it anywhere.",
		run = function(button) UI.DropMenu(button, function(root) B.NewRows(root) end) end },
	{ section = "Plugins" },
}

-- Builds a plugin's on/off row. Its bar and position are changed on the bars (right click, drag, Edit Mode), not
-- here. Hidden while the plugin does not fit this character. Ticked: it shows on its bar. A bar that picks what it
-- shows is yours once you tick or untick one of its plugins here.
local told = {}
local function Row(plugin)
	told[plugin.id] = true
	local id = plugin.id
	return { key = "plugins." .. id, label = plugin.label or id, desc = plugin.desc, words = "plugin info bar",
		default = function() return B.Default(plugin) end,
		shown = function() return Shy.Panel.Fits(plugin) end,
		get = function() return B.Showing(plugin) end,
		set = function(on)
			-- (Set to what it shows: nothing is written, so bars on the layout's set stay on it.)
			if B.Showing(plugin) ~= (on and true or false) then
				B.ClaimFor(plugin)
				B.Mine().plugins[id] = on and true or false
			end
			ns.Apply()
		end }
end
for _, plugin in ipairs(Shy.Panel.List()) do list[#list + 1] = Row(plugin) end

-- One visibility rule per bar (Shy.Settings.Shows), each shown only while its bar is a piece on the screen.
if Shy.Settings.Shows then
	local function Main()
		local place = B.Place()
		return place ~= nil and place ~= "under"
	end
	Shy.Settings.Shows(list, "shypanel.right", "Info bar shows", { shown = Main, words = "info bar panel" })
	Shy.Settings.Shows(list, "shypanel.left", "Second bar shows", { shown = function() return B.Pairs() and B.Data().second ~= false end,
		words = "info bar panel" })
	-- (One per extra bar slot, shown while the slot is in use.)
	for n, key in ipairs(B.KEYS) do
		Shy.Settings.Shows(list, "shypanel." .. key, B.SHOWS:format(n),
			{ shown = function() return B.Live(key) end, words = "info bar panel extra own" })
	end
end
list[#list + 1] = Shy.Settings.Layout("Move, size and dock your info bars.", "shypanel.right")
T:Settings(list)

-- A plugin registered after this list was built: add its row at the end.
Shy:On("SHY_PANEL_PLUGIN", function(id)
	if told[id] then return end
	local plugin = Shy.Panel.Get(id)
	if plugin then T:Settings({ Row(plugin) }) end
end)

-- Setup offers the main layout as tiles. A tile sets the "place" setting through Shy.Settings.Change.
if Shy.Pieces and Shy.Pieces.Add then
	local function Tile(value, title, say, glyph) return { value = value, title = title, say = say, glyph = glyph } end
	Shy.Pieces.Add({ id = "Panel.place", group = "Your bars", addon = "Panel", key = "place", kind = "choice",
		title = "Info bars", ask = "Where should your info bars go?", everything = "auto",
		choices = {
			Tile("auto", "Wherever fits", "They go where your screen has room.", "window"),
			Tile("own", "Under the map", "Two bars under your minimap.", "pin"),
			Tile("split", "Chat and meter", "Yours under chat, your stats under the meter.", "talk"),
			Tile("under", "Under your action bars", "One bar, the bottom row of your console.", "use"),
			Tile("top", "Top of the screen", "One bar across the top.", "up"),
			Tile("foot", "Bottom of the screen", "One bar across the bottom.", "gauge"),
		},
		get = function() return T.db.place end,
		set = function(v) Shy.Settings.Change("Panel", "place", v) end })
end
