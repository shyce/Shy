-- Settings: where the bars go, then a switch a plugin (a plugin told later gets its row as it comes), when each bar
-- shows, and its place in Edit Mode. Setup offers where they go as tiles under the part's row.

local ADDON, ns = ...
local T, B = ns.T, ns.Bars

ns.RefreshOptions = Shy.Settings.Refresh

local function Split() return T.db.place == "split" end

local list = {
	{ section = "Where" },
	{ key = "place", label = "Where they go", apply = ns.Apply, items = B.PLACES,
		words = "info bar panel place under action bars chat meter map split two one join layout",
		desc = "Wherever your screen has room, under the map, under your action bars, or two bars: yours under chat and your stats under the damage meter." },
	{ note = "Your XP bar isn't under your action bars, so this is one bar under the map.", alert = true,
		shown = function() return B.Wanted() == "under" and not B.Under() end },
	{ key = "second", label = "Bar under chat", sub = true, shown = Split, apply = ns.Apply,
		desc = "A second bar under chat. Off, its plugins join the other one." },
	{ section = "Plugins" },
}

-- A plugin's row: on or off. Where it stands is the bars' (their right click, or Edit Mode).
local told = {}
local function Row(plugin)
	told[plugin.id] = true
	local id = plugin.id
	return { key = "plugins." .. id, label = plugin.label or id, desc = plugin.desc, words = "plugin info bar", default = plugin.on ~= false,
		get = function()
			local saved = T.db.plugins[id]
			if saved == nil then return plugin.on ~= false end
			return saved == true
		end,
		set = function(on)
			T.db.plugins[id] = on and true or false
			ns.Apply()
		end }
end
for _, plugin in ipairs(Shy.Panel.List()) do list[#list + 1] = Row(plugin) end

-- When each bar shows, as every piece says.
if Shy.Settings.Shows then
	Shy.Settings.Shows(list, "shypanel", "Info bar shows", { shown = function() return B.Place() == "own" end, words = "info bar panel" })
	Shy.Settings.Shows(list, "shypanel.left", "Left bar shows", { shown = function() return B.Place() == "split" and T.db.second ~= false end,
		words = "info bar panel" })
	Shy.Settings.Shows(list, "shypanel.right", "Right bar shows", { shown = function() return B.Place() == "split" end, words = "info bar panel" })
end
list[#list + 1] = Shy.Settings.Layout("Move, size and dock your info bars, and split or join them.", "shypanel")
T:Settings(list)

-- A plugin told after this list: its row after the others.
Shy:On("SHY_PANEL_PLUGIN", function(id)
	if told[id] then return end
	local plugin = Shy.Panel.Get(id)
	if plugin then T:Settings({ Row(plugin) }) end
end)

-- Setup offers where the bars go, under the part's row.
if Shy.Pieces and Shy.Pieces.Add then
	local function Tile(value, title, say, glyph) return { value = value, title = title, say = say, glyph = glyph } end
	Shy.Pieces.Add({ id = "Panel.place", group = "Your bars", addon = "Panel", key = "place", kind = "choice",
		title = "Info bars", ask = "Where should your info bars go?", everything = "auto",
		choices = {
			Tile("auto", "Wherever fits", "They go where your screen has room.", "window"),
			Tile("own", "Under the map", "One bar under your minimap.", "coin"),
			Tile("under", "Under your action bars", "One bar, the bottom row of your screen.", "up"),
			Tile("split", "Under chat and the meter", "Two bars. Yours under chat, your stats under the meter.", "talk"),
		},
		get = function() return T.db.place end,
		set = function(v) Shy.Settings.Change("Panel", "place", v) end })
end
