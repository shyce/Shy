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
--     glyph                  a hover glyph before its words (Hover.GLYPHS), or function() -> one: it may change
--     icon                   a picture in place of a glyph (a file or an id), or function() -> one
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
--     more() -> { row }      rows a part adds under a base plugin's hover (UI.Tip's rows)
--     events = { name }      game events after which it is said again, heard while a bar shows it
--     fact                   the Shy.Facts reading that wakes it
--     pulse                  true: it changes every second (the clock); function() -> true while it does (a timer)
--     bar                    the bar it starts on when there are two: "left" (under chat) or "right"
--     at                     where on that bar: "left", "mid" or "right". side: where on the one bar
--     order                  where it stands among the others on its side (outermost first). Unset: after the
--                            told ones, in the order told
--     on = false             off until you tick it
--     base = true            ShyPanel's own: what a part tells stands over it, whichever comes first
--   Shy.Panel.List()         every plugin, by order
--   Shy.Panel.Get(id)
--   Shy.Panel.Changed(id)    what it says changed: said again wherever it stands
--   Shy.Panel.Call(plugin, key, ...)   its function at key, guarded (a value that isn't one comes back as it is)
--   Shy.Panel.Actions(plugin)          its right-click rows, by order
-- Bus: "SHY_PANEL_PLUGIN" (id) as one is told; "SHY_PANEL_SAY" (id) from Changed.

local P = { list = {}, byId = {}, told = 0 }
Shy.Panel = P

-- What each field must be. A field of the wrong kind is told and left out; the rest of the plugin stands.
local KINDS = {
	label = "string", desc = "string", say = "function", tip = "function", click = "function", list = "function",
	more = "function", actions = "table", events = "table", fact = "string", bar = "string", at = "string",
	side = "string", order = "number",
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

-- A part's actions join the ones told before, each by its key.
local function Join(have, actions)
	local list = have.actions or {}
	have.actions = list
	for _, action in ipairs(actions) do
		if type(action) == "table" and type(action.text) == "string" and type(action.click) == "function" then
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
