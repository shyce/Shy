-- Shy.Panel: the plugins shown on ShyPanel's info bars (gold, friends, the clock). Any addon can add one, or add to
-- one by using its id: ShyBags gives ShyPanel's gold plugin a click. The list is here so the load order doesn't
-- matter, nor whether ShyPanel is on.
--
-- Plugin functions run through Shy.Panel.Call. One that fails returns nothing, and its error is reported once.
--
--   Shy.Panel.Add(def)       adds a plugin, or more fields to one. Returns it, or nil if def has no id
--     id                     required. Saved in settings
--     label, desc            its name in menus and settings, and one sentence about it
--     say() -> text, color   its text now. nil hides it, "" shows only its icon. Color codes are allowed
--     short() -> text, color a shorter version for when the bar is out of room
--     sample                 the widest text it shows by level 60, a list of everything it can show, or a function that
--                            returns either. The bar reserves that width, so changes don't move the others. Without
--                            it: the text now, or the label
--     repeats                "zone", "clock" or "coords" if the minimap may already show it. While it does, no bar
--                            picks this plugin for you (Shy.Panel.Seen)
--     glyph                  a Hover.GLYPHS name before its text, or a function that returns one
--     icon                   a texture file or id instead of a glyph, or a function that returns one
--     mark                   a glyph for menus only, for a plugin without one on the bar
--     tip(owner)             shows its tooltip
--     more() -> rows         rows to add to another addon's plugin tooltip (UI.Tip's rows)
--     click(owner, button)   left click. Never open a game window from it: its code would run tainted. Use secure
--     secure                 opens a game window with a left click, by pressing the game's button: what
--                            Shy.GameClick.Attrs takes, or a function that returns that. In combat, or without the
--                            button, `click` runs instead. Another addon's click or list replaces it
--     list(owner) -> items   a left click opens these as a menu (UI.Menu's items)
--     actions                right-click menu rows, above the bar's rows: { text, click(owner), order, key, secure }.
--                            The same key (or text) replaces a row. secure works as above. With on(), which returns its
--                            state, it's a checkbox. With slider = { min, max, step, get(), set(value), format(value) }
--                            it's a slider
--     events = { name }      game events that update it, registered only while a bar shows it
--     fact                   the Shy.Facts reading that updates it
--     pulse                  true to update every second, or a function that returns true while it should
--     bar                    with two bars, the one it starts on: "left" (under chat) or "right"
--     at                     its place on that bar: "left", "mid" or "right"
--     side                   the same for a single bar
--     order                  its order on that side, outermost first. Without one it goes last
--     priority               which plugins a bar picks first, and hides last when it's too narrow. 50 without one
--     on = false             never picked for you. You turn it on
--     group                  its heading in the bars' Show menu: "people", "character", "goods", "world", "system", or
--                            "More" without one
--     fits() -> false        doesn't apply to this character (ammo on a mage), so it's left out everywhere
--     base = true            ShyPanel's version. Fields from other addons replace its fields, in any load order
--   Shy.Panel.List()         every plugin, in order
--   Shy.Panel.Get(id)
--   Shy.Panel.Fits(plugin)   false if its fits() returns false
--   Shy.Panel.Changed(id)    its text changed, so bars read it again
--   Shy.Panel.Call(plugin, key, ...)   calls plugin[key] safely. If it isn't a function, returns the value
--   Shy.Panel.Actions(plugin)          its actions, in order
--   Shy.Panel.Before(a, b)             sort function: whether plugin a comes before b
--   Shy.Panel.Shows(frame, fn)         registers a frame that already shows some facts. fn(fact) returns true for those
--                                      it shows now, and is called only while the frame is visible
--   Shy.Panel.Seen(fact)               whether such a frame shows that fact now
--   Shy.Panel.Tone(...)                a color by meaning (see below)
-- Bus: SHY_PANEL_PLUGIN (id) from Add, SHY_PANEL_SAY (id) from Changed, SHY_PANEL_SEEN when a frame from Shows
-- appears or hides.

local P = { list = {}, byId = {}, told = 0 }
Shy.Panel = P

-- The type of each field. A field of the wrong type is reported and skipped.
local KINDS = {
	label = "string", desc = "string", say = "function", short = "function", tip = "function", click = "function", list = "function",
	sample = { string = true, table = true, ["function"] = true }, repeats = "string",
	more = "function", fits = "function", actions = "table", events = "table", fact = "string", bar = "string", at = "string",
	side = "string", order = "number", group = "string", priority = "number", mark = "string",
	glyph = { string = true, ["function"] = true },
	icon = { string = true, number = true, ["function"] = true },
	pulse = { boolean = true, ["function"] = true },
	secure = { string = true, table = true, ["function"] = true },
}

local function Tell(text)
	local handler = geterrorhandler()
	if handler then handler(text) end
end

local function Fits(key, value)
	local want = KINDS[key]
	if want == nil then return true end
	if type(want) == "table" then return want[type(value)] == true end
	return type(value) == want
end

-- Whether an action's slider is complete.
local function Slides(slider)
	return type(slider) == "table" and type(slider.min) == "number" and type(slider.max) == "number"
		and type(slider.step) == "number" and type(slider.get) == "function" and type(slider.set) == "function"
end

-- Adds actions to a plugin, replacing those with the same key.
local function Join(have, actions)
	local list = have.actions or {}
	have.actions = list
	for _, action in ipairs(actions) do
		if type(action) == "table" and type(action.text) == "string" and (type(action.click) == "function" or Slides(action.slider)) then
			local key = action.key or action.text
			local at
			for i, old in ipairs(list) do
				if (old.key or old.text) == key then at = i end
			end
			list[at or #list + 1] = action
		else
			Tell(("Shy.Panel: plugin %s has an action without text or click"):format(have.id))
		end
	end
	table.sort(list, function(a, b) return (a.order or 50) < (b.order or 50) end)
end

function P.Add(def)
	if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
		Tell("Shy.Panel.Add: a plugin needs an id")
		return nil
	end
	local have = P.byId[def.id]
	if not have then
		P.told = P.told + 1
		have = { id = def.id, from = {}, seq = P.told }
		P.byId[def.id] = have
		P.list[#P.list + 1] = have
	end
	for key, value in pairs(def) do
		if key == "id" or key == "base" then
			-- not a field of the plugin
		elseif not Fits(key, value) then
			Tell(("Shy.Panel: plugin %s's %s is a %s"):format(def.id, key, type(value)))
		elseif key == "actions" then
			Join(have, value)
		elseif not def.base or have.from[key] ~= "part" then
			have[key] = value
			have.from[key] = def.base and "base" or "part"
		end
	end
	-- Another addon's click replaces the game window the base one opens.
	if not def.base and (def.click or def.list) and def.secure == nil then
		have.secure, have.from.secure = nil, "part"
	end
	have.failed = nil   -- report errors again, since the functions may be new
	table.sort(P.list, P.Before)
	Shy:Fire("SHY_PANEL_PLUGIN", def.id)
	return have
end

function P.Before(a, b)
	local x, y = a.order or 1000, b.order or 1000
	if x ~= y then return x < y end
	return a.seq < b.seq
end

function P.List() return P.list end
function P.Get(id) return P.byId[id] end

function P.Changed(id)
	Shy:Fire("SHY_PANEL_SAY", id)
end

function P.Actions(plugin)
	return plugin and plugin.actions or {}
end

-- Takes a pcall's results. Reports the first error of each function.
local function Back(plugin, key, ok, ...)
	if ok then return ... end
	plugin.failed = plugin.failed or {}
	if not plugin.failed[key] then
		plugin.failed[key] = true
		Tell(("Shy.Panel: plugin %s's %s failed: %s"):format(plugin.id, key, tostring((...))))
	end
	return nil
end

function P.Call(plugin, key, ...)
	local fn = plugin and plugin[key]
	if type(fn) ~= "function" then return fn end
	return Back(plugin, key, pcall(fn, ...))
end

function P.Fits(plugin)
	return P.Call(plugin, "fits") ~= false
end

P.shows = {}   -- frame -> fn
function P.Shows(frame, fn)
	if frame and type(fn) == "function" then P.shows[frame] = fn end
end

-- Whether a region is visible and not faded out, since a look may fade the game's. Hooks it the first time, so
-- SHY_PANEL_SEEN fires when it appears or hides.
P.heard = {}
local function Heard() Shy:Fire("SHY_PANEL_SEEN") end
local function Up(region)
	if region == nil then return false end
	if not P.heard[region] then
		P.heard[region] = true
		region:HookScript("OnShow", Heard)
		region:HookScript("OnHide", Heard)
	end
	return region:IsVisible() and region:GetAlpha() > 0
end

function P.Seen(fact)
	for frame, fn in pairs(P.shows) do
		if Up(frame) then
			local ok, seen = pcall(fn, fact)
			if not ok then
				Tell("Shy.Panel: a piece's facts failed: " .. tostring(seen))
			elseif seen == true then
				return true
			end
		end
	end
	return false
end

-- Colors for a plugin's text, by meaning. A bar set to grey or the accent ignores them.
--   Shy.Panel.Tone("good" | "fair" | "poor")   the theme's green, gold or red
--   Shy.Panel.Tone("scale", x)                 x from 0 to 1, from dim to bright in TONE.steps steps
--   Shy.Panel.Tone("level", level)             the game's difficulty color for that level
-- Returns nil for an unknown meaning, or a missing or secret value. The same table comes back each time and is updated
-- in place when the theme changes, so a bar can compare tables to see if the color changed.
local TONE = { steps = 4, good = {}, fair = {}, poor = {}, scale = {}, level = {} }
P.TONE = TONE
local function Mix(out, a, b, t)
	for i = 1, 3 do out[i] = a[i] + (b[i] - a[i]) * t end
	return out
end
-- Theme.lua calls this with each new palette, before it repaints anything.
function P.Retone()
	local ui = Shy.Theme and Shy.Theme.ui
	if not ui then return end
	Mix(TONE.good, ui.good, ui.good, 0)
	Mix(TONE.fair, ui.alert, ui.alert, 0)
	Mix(TONE.poor, ui.bad, ui.bad, 0)
	for i = 1, TONE.steps do
		TONE.scale[i] = Mix(TONE.scale[i] or {}, ui.dim, ui.text, (i - 1) / (TONE.steps - 1))
	end
end
function P.Tone(meaning, value)
	if TONE.scale[1] == nil then P.Retone() end
	if meaning == "scale" then
		if type(value) ~= "number" or issecretvalue(value) then return nil end
		local step = math.floor(math.max(0, math.min(1, value)) * (TONE.steps - 1) + 0.5) + 1
		return TONE.scale[step]
	elseif meaning == "level" then
		if type(value) ~= "number" or issecretvalue(value) or value <= 0 then return nil end
		-- The game returns one of a few shared color tables. Each gets one table of ours.
		local game = GetCreatureDifficultyColor(value)
		if not game then return nil end
		local kept = TONE.level[game]
		if not kept then
			kept = { game.r, game.g, game.b }
			TONE.level[game] = kept
		end
		return kept
	end
	local color = TONE[meaning]
	return type(color) == "table" and meaning ~= "scale" and meaning ~= "level" and color or nil
end

-- The game's minimap shows the zone, the clock, and coordinates if that game option is on.
if MinimapCluster then
	P.Shows(MinimapCluster, function(fact)
		if fact == "zone" then return Up(MinimapCluster.ZoneTextButton) end
		if fact == "clock" then return Up(rawget(_G, "TimeManagerClockButton")) end
		if fact == "coords" then
			local container = MinimapCluster.MinimapContainer
			return GetCVarBool("minimapShowPlayerCoords") and Up(container and container.PlayerCoords)
		end
		return false
	end)
end
