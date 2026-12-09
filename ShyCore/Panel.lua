-- Plugins for ShyPanel's info bars: the small things you glance at, published by any part of the family. ShyPanel
-- hosts them on one bar or two, and publishes the base ones itself (gold, friends, the clock). A part that knows more
-- about one of those tells it again by id, and what it tells stands over the base one's (ShyBags' gold opens your gold
-- page). A part may publish new ones too (ShyChat's whispers). The list lives here so a part can publish whether
-- ShyPanel is on or not, and in whatever order the parts load.
--
-- A plugin can't break the bars: every function of one is called guarded (Shy.Panel.Call). One that fails says
-- nothing until it works again, and its error is told once, to the family's error list.
--
--   Shy.Panel.Add(def)       a plugin, or more of one already told (by id). Nil when def can't be one
--     id                     (needed) its name in saved settings
--     label, desc            its name in menus and settings, and a sentence on what it says
--     say() -> text, color   what it says now: nil leaves it out until it has something to say; "" shows its
--                            picture alone. The text may carry color codes of its own
--     short() -> text, color what it says in brief: its picture and a number. A bar short of room for its words
--                            shows this instead
--     sample                 words as wide as the most it says on a level 60 character, a list of what it can say
--                            (each state: "100%", "Muted"), or function() -> either. Every bar keeps that much room
--                            for it, so a change of its words never moves the others. Unset: what it says now, or
--                            its label while it says nothing
--     repeats                the fact it tells that a piece of the screen may show too ("zone", "clock", "coords").
--                            No bar picks it for you while one does (Shy.Panel.Seen)
--     glyph                  a hover glyph before its words (Hover.GLYPHS), or function() -> one: it may change
--     icon                   a picture in place of a glyph (a file or an id), or function() -> one
--     mark                   a hover glyph for lists and menus only, for a plugin that shows no glyph on its bar
--     tip(owner)             its hover
--     click(owner, button)   what a left click does; hint: that click in a few words (or function() -> them)
--     secure                 a left click that opens a game window, in the game's hands: what Shy.GameClick.Attrs
--                            takes ("character", a game button, its attributes), or function() -> one. It presses
--                            the game's button out of a fight; click then is what the click does where it can't
--                            (in a fight, or without the button). A part's own click or list stands over the
--                            base's secure one
--                            (never call a game window's toggle from click: its scripts would run in our taint)
--     list(owner) -> items   a left click opens these as a menu at it (UI.Menu's items): who is online
--     actions = { { text, click(owner), order, key, secure } }   rows a right click on it lists over the bar's own.
--                            Each part adds its own: told again by key (else text), one stands over the last. secure:
--                            the row opens a game window as a plugin's secure does (click: what it does in a fight)
--                            An action with on() is a checkbox: on() gives its state, click toggles it. One with
--                            slider = { min, max, step, get(), set(value), format(value) } is a slider row
--     more() -> { row }      rows a part adds under a base plugin's hover (UI.Tip's rows)
--     events = { name }      game events after which it is said again, heard while a bar shows it
--     fact                   the Shy.Facts reading that wakes it
--     pulse                  true: it changes every second (the clock); function() -> true while it does (a timer)
--     bar                    the bar it starts on when there are two: "left" (under chat) or "right"
--     at                     where on that bar: "left", "mid" or "right". side: where on the one bar
--     order                  where it stands among the others on its side (outermost first). Unset: after the
--                            told ones, in the order told
--     priority               how much a bar wants it. A bar that picks what it shows takes the highest first, as
--                            long as there is room. On a bar of your own the lowest is hidden first when it is too
--                            narrow (into the "+N" list). 50 when unset
--     on = false             off until you tick it: no bar picks it for you
--     group                  the heading it is listed under in the bars' "Show" menu: "people", "character",
--                            "goods", "world" or "system". Without one it is listed under "More"
--     fits() -> false        the plugin doesn't apply to this character (ammo on a mage): it is left out of
--                            every menu and setting and is never shown
--     base = true            ShyPanel's own: what a part tells stands over it, whichever comes first
--   Shy.Panel.List()         every plugin, by order
--   Shy.Panel.Get(id)
--   Shy.Panel.Fits(plugin)   false if the plugin's fits() returns false; true otherwise
--   Shy.Panel.Changed(id)    what it says changed: said again wherever it stands
--   Shy.Panel.Call(plugin, key, ...)   its function at key, guarded (a value that isn't one comes back as it is)
--   Shy.Panel.Actions(plugin)          its right-click rows, by order
--   Shy.Panel.Shows(frame, fn)         a piece that shows facts itself: fn(fact) -> true for each it shows now. Asked
--                                      only while the frame is on the screen. The core tells the game's minimap
--   Shy.Panel.Seen(fact)               whether a piece on the screen shows that fact now
-- Bus: "SHY_PANEL_PLUGIN" (id) as one is told; "SHY_PANEL_SAY" (id) from Changed; "SHY_PANEL_SEEN" as a piece that
-- shows a fact shows or hides.

local P = { list = {}, byId = {}, told = 0 }
Shy.Panel = P

-- What each field must be. A field of the wrong kind is told and left out; the rest of the plugin stands.
local KINDS = {
	label = "string", desc = "string", say = "function", short = "function", tip = "function", click = "function", list = "function",
	sample = { string = true, table = true, ["function"] = true }, repeats = "string",
	more = "function", fits = "function", actions = "table", events = "table", fact = "string", bar = "string", at = "string",
	side = "string", order = "number", group = "string", priority = "number", mark = "string",
	glyph = { string = true, ["function"] = true }, hint = { string = true, ["function"] = true },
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

-- Whether a slider action has what a slider row needs: its range, its step, and get and set functions.
local function Slides(slider)
	return type(slider) == "table" and type(slider.min) == "number" and type(slider.max) == "number"
		and type(slider.step) == "number" and type(slider.get) == "function" and type(slider.set) == "function"
end

-- A part's actions join the ones told before, each by its key. An action needs a text, and a click or a slider.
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
			-- (named, not told)
		elseif not Fits(key, value) then
			Tell(("Shy.Panel: plugin %s's %s is a %s"):format(def.id, key, type(value)))
		elseif key == "actions" then
			Join(have, value)
		elseif not def.base or have.from[key] ~= "part" then
			have[key] = value
			have.from[key] = def.base and "base" or "part"
		end
	end
	-- A part's own click opens something of its own: the base's game window goes with it.
	if not def.base and (def.click or def.list) and def.secure == nil then
		have.secure, have.from.secure = nil, "part"
	end
	-- (Told again: what failed may work now.)
	have.failed = nil
	table.sort(P.list, P.Before)
	Shy:Fire("SHY_PANEL_PLUGIN", def.id)
	return have
end

-- Which of two stands first: by order, then as told.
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

-- A function of a plugin, called so that its failing harms nothing: told once, and nothing comes back.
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

-- A plugin applies to this character unless its fits() returns false.
function P.Fits(plugin)
	return P.Call(plugin, "fits") ~= false
end

-- Pieces that show facts themselves: frame -> fn(fact).
P.shows = {}
function P.Shows(frame, fn)
	if frame and type(fn) == "function" then P.shows[frame] = fn end
end

-- (A region counts while it is on the screen and not faded out: a look may fade the game's own. The first time one
-- is asked, its showing and hiding is heard: "SHY_PANEL_SEEN" says the facts on the screen may have changed.)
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

-- What a value means, as the color a plugin says it in. One list for every plugin, made from the theme's palette and
-- the game's own level colors, so every look and accent stays right. Each is a color kept from call to call, made
-- again in place as the theme changes: a bar sets a color only when the meaning changes. A bar in grey or the
-- accent shows none of them; the palette's alert and bad colors are no meaning but a warning, shown in every mode.
--   Shy.Panel.Tone("good" | "fair" | "poor")   how well it stands: the palette's good, its gold, its bad
--   Shy.Panel.Tone("scale", x)                 x from 0 to 1, in TONE.steps steps from quiet to bright ink
--   Shy.Panel.Tone("level", level)             a level against yours, in the game's colors for it
-- nil (plain ink) for a meaning it doesn't know or a value it can't read.
local TONE = { steps = 4, good = {}, fair = {}, poor = {}, scale = {}, level = {} }
P.TONE = TONE
local function Mix(out, a, b, t)
	for i = 1, 3 do out[i] = a[i] + (b[i] - a[i]) * t end
	return out
end
-- (Made again in place, so a bar that holds one holds the new one. The theme calls it as it makes a new palette,
-- before it paints what wears one.)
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
		-- (The game gives one of a few colors of its own: each is kept as ours the first time.)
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

-- The game's minimap: the zone over it, its clock, and your coordinates on it while the game's option has them.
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
