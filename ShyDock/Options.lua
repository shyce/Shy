-- Settings: the console's layout, size and bars, then its switches, the cooldown manager's, the bars a character has
-- and the way back to the layout before it. The Screen room picks the same things from a list that draws each one.

local ADDON, ns = ...
local T = ns.T
local L = ns.Layout

-- The Screen room's drawings follow a change too.
ns.RefreshOptions = function()
	Shy.Settings.Refresh()
	ns.Preview.Refresh()
end

local STEP_NAMES = { "One bar", "Two bars", "Three bars", "Every bar" }
local STEPS = {}
for i, name in ipairs(STEP_NAMES) do STEPS[i] = { value = i, text = name } end

-- A setting that is a piece's On box in Edit Mode: the piece follows it.
local function Switched(id)
	return function()
		T:Apply()
		Shy:Fire("SHY_SWITCH", id)
	end
end

local function Active() return L.IsActive() end
local function Arranged() return T.db.arrange and L.IsActive() end
-- (Our cooldown manager in use: the console's plate, or the plate alone.)
local function Plate()
	if L.Plated() then return true end
	return false, "Use our cooldown manager to change this."
end

-- The cooldown manager stands somewhere you dragged it: there is a middle to go back to.
local function Moved()
	return L.Plated() and (T.db.cockpitX ~= T.defaults.cockpitX or T.db.cockpit ~= T.defaults.cockpit or ns.char.barsAt ~= nil)
end

-- Nothing of the console's is written in a fight: said, and false.
local function Calm()
	return L.Report(not InCombatLockdown(), "combat")
end

-- The bars: the game's own switches. They come back from the server a moment after a pick, so the pick is
-- what the row shows meanwhile (HOLD seconds at most).
local HOLD = 2
local asked, askedAt

local function Step()
	local now = L.StepNow()
	if asked and (asked == now or GetTime() - askedAt > HOLD) then asked = nil end
	return asked or now
end

-- The console's choices, as the Screen room's list and chips name them.
local function Styles()
	local items = {}
	for _, row in ipairs(ns.Preview.STYLE_ROWS) do
		for _, key in ipairs(row[2]) do items[#items + 1] = { value = key, text = ns.Preview.STYLES[key] } end
	end
	return items
end
-- Every layout's name and its row's, to find the setting by.
local function StyleWords()
	local words = { "set up" }
	for _, row in ipairs(ns.Preview.STYLE_ROWS) do
		words[#words + 1] = row[1]
		for _, key in ipairs(row[2]) do words[#words + 1] = ns.Preview.STYLES[key] end
	end
	return table.concat(words, " "):lower()
end
-- A layout's ways (Preview.WAYS), as a row's choices.
local function Ways(list)
	return function()
		local items = {}
		for i, w in ipairs(list) do items[i] = { value = w[1], text = w[2] } end
		return items
	end
end
local function Sizes()
	local items = {}
	for i, key in ipairs(ns.Console.SIZE_ORDER) do items[i] = { value = key, text = ns.Preview.NAMES[key] } end
	return items
end
local function Vessel(keys)
	local items = {}
	for i, key in ipairs(keys) do items[i] = { value = key, text = ns.Vessel.NAMES[key] } end
	return items
end
-- (Preview.Wear puts the console on and draws again itself.)
local function Picked() end

-- A side bar out beside the others, or tucked in its drawer (Drawers.lua), for the layout in use. Its handle
-- pins it too: the rows read again.
Shy:On("SHY_DRAWER", function() Shy.Settings.Refresh() end)
local function SideBar(key, label)
	return { id = "side." .. key, label = label, default = true, enabled = Active, words = "side bar drawer tuck rack handle",
		shown = function() return ns.Drawers.RackThere(key) end,
		get = function() return ns.Drawers.RackOut(key) end,
		set = function(v) ns.Drawers.PinRacks({ [key] = v and true or false }) end,
		apply = function() end,
		desc = "It stays out beside your bars. With this off, it tucks away until you point at its handle." }
end
-- The two in one block (the map between your bars) have one handle, so one switch. Each bar's own is left out then.
local SideBars = { id = "side.both", label = "Side bars", default = true, enabled = Active, words = "side bar drawer tuck rack handle block",
	shown = function() return ns.Drawers.BlockThere() end,
	get = function() return ns.Drawers.RackOut("right") end,
	set = function(v) ns.Drawers.PinRacks({ right = v and true or false, left = v and true or false }) end,
	apply = function() end,
	desc = "They stay out beside the map. With this off, they tuck away until you click their handle." }

-- A row of the game's cooldown manager, on or off (Layout.lua, L.ROW_ON): the console laid out again without it.
-- Only the console's plate shows them by row: with no layout of ours, the game's cooldown manager is one switch.
local function Plated()
	if L.Plated() then return true end
	return false, "Use our cooldown manager to switch rows."
end
local function Row(key, label, desc, words)
	return { key = key, label = label, words = "cooldown manager show hide " .. words, desc = desc, enabled = Plated,
		apply = function() ns.Preview.Switch() end }
end

local function SetStep(step)
	if not L.Report(L.SetUp(nil, nil, { step = step, words = "Your bars are set. Reload to apply them." })) then return end
	-- Picked by hand: the bars aren't offered again until the abilities need more than this.
	ns.char.asked = math.max(ns.char.asked or 0, L.StepFor(L.Abilities()))
	asked, askedAt = step, GetTime()
	C_Timer.After(HOLD + 0.1, Shy.Settings.Refresh)
end

T:Settings({
	reset = function()
		-- What the game had before the console took it is given back later: kept through a reset.
		local swing, edit, shown = T.db.swingWas, T.db.swingEditWas, T.db.editShownWas
		T:ResetDB()
		T.db.swingWas, T.db.swingEditWas, T.db.editShownWas = swing, edit, shown
		T:Apply()
		L.CooldownsInCombat()
	end,

	{ note = "This character isn't set up yet. Pick a console to set it up, with a reload.", alert = true,
		shown = function() return not Active() end },
	{ id = "style", label = "Console", items = Styles, default = function() return ns.Console.STYLE end,
		get = function() return ns.Console.Base(L.Style()) end,
		set = function(v) ns.Preview.Wear("style", ns.Console.Matched(v, L.Style())) end,
		apply = Picked, words = StyleWords(),
		desc = "Where your bars, frames, chat and meter go. You see your pick right away, then reload when you close." },
	-- (The layout's ways: where its map stands, or the console's side bars. Only the one the layout has.)
	{ id = "styleMap", label = "Map", sub = true, items = Ways(ns.Preview.WAYS.map), default = "top", enabled = Active,
		words = "minimap low bottom right corner top",
		shown = function() return ns.Console.LOW[ns.Console.Base(L.Style())] ~= nil end,
		get = function()
			local style = L.Style()
			return ns.Console.LOW[ns.Console.Base(style)] == style and "low" or "top"
		end,
		set = function(v)
			local base = ns.Console.Base(L.Style())
			ns.Preview.Wear("style", v == "low" and ns.Console.LOW[base] or base)
		end,
		apply = Picked, desc = "Where your minimap stands in this console. Down in the corner, the meter sits on it." },
	{ id = "styleSides", label = "Side bar style", sub = true, items = Ways(ns.Preview.WAYS.sides), default = "console",
		enabled = Active, words = "racks shelves block flanks open stack ends",
		shown = function() return ns.Console.Base(L.Style()) == "console" end,
		get = function() return L.Style() end,
		set = function(v) ns.Preview.Wear("style", v) end,
		apply = Picked, desc = "Where the console's side bars go. Joined at its ends, upright beside the bars, on shelves or in one block." },
	{ id = "size", label = "Size", items = Sizes, default = function() return ns.Console.DEFAULT end, get = function() return L.Size() end, set = function(v) ns.Preview.Wear("size", v) end,
		apply = Picked, enabled = Active, words = "compact roomy grand big small",
		desc = "How much room the console takes along the bottom of your screen." },
	{ id = "cockpitSize", label = "Cooldown size", items = Vessel(ns.Vessel.SIZES), enabled = Plate, words = "cooldown manager icons bars small medium large",
		default = function() return ns.Vessel.SizeOf(T.defaults.cockpitScale) end,
		get = function() return ns.Vessel.SizeOf(L.Scale()) end,
		set = function(v) T.db.cockpitScale = ns.Vessel.SCALES[v] end,
		desc = "How big your cooldowns and tracked bars are, in the cooldown manager under your character." },
	{ id = "barsSide", label = "Bars side", items = Vessel(ns.Vessel.SIDES), enabled = Plate, words = "tracked buffs bars side left right",
		default = function() return T.defaults.barsSide end,
		get = function() return L.BarsSide() end,
		set = function(v) T.db.barsSide = v end,
		desc = "Which side of the cooldown manager your tracked bars hang off." },

	{ section = "Housing and drawers" },
	{ key = "housing", label = "Bar housing", words = "gryphons frame action bars steel pet bar",
		default = function() return L.IsActive() end,
		desc = "A frame sits behind your action bars and follows them when you move them." },
	-- (Your layout is laid again round them: the side bars and windows keep clear.)
	{ key = "gryphons", label = "Gryphons", words = "griffins end caps art game",
		default = function() return not L.IsActive() end,
		enabled = function()
			if L.IsActive() then return true end
			return false, "They always show on the game's own bars."
		end,
		get = function() return ns.Gryphons() end,
		set = function(v)
			T.db.gryphons, T.db.gryphonsAsked = v and true or false, true
			ns.Housing.Apply()
			if L.IsActive() and not InCombatLockdown() then L.Report(L.SetUp(nil, nil, { live = true, pieces = false })) end
		end,
		desc = "The game's gryphons sit at each end of your main bar, in any console. A console you pick starts without them until you set this." },
	{ key = "arrange", label = "Arrange around the console", enabled = Active, words = "boxes pieces spots homes",
		desc = "Everything else on your screen gets a spot around the console. Anything you moved stays where you put it." },
	-- (Only with a guide or a group status to hold.)
	{ key = "deck", label = "Guide and group panel", sub = true, enabled = Arranged, words = "deck dock tabs quest status",
		shown = function() return ns.Arrange.Decks() end, apply = Switched("shydock-deck"),
		desc = "The guide and group status stack in one panel under the minimap, with a tab each. Right-click it to take one out." },
	{ key = "menuDrawer", label = "Menu in a drawer", sub = true, enabled = Arranged, words = "micro menu bags tray pull",
		apply = Switched("shydock-menu"),
		desc = "The micro menu and bags tuck away under the guide. Point at the pull to slide them out, or click it to keep them out." },
	-- (Only a side the layout has a bar on. Clicking a bar's handle pins it too.)
	SideBar("left", "Left side bar"),
	SideBar("right", "Right side bar"),
	SideBars,
	{ note = "If you change these in a fight, they kick in when it ends." },

	{ section = "Cooldown manager" },
	-- (Each row of the game's cooldown manager. Off, it's hidden; the rest stay, the cast bar and swing timer too.)
	Row("cooldowns", "Cooldowns", "Your main cooldowns, in the row under your character.", "essential gems"),
	Row("utility", "Utility", "Your smaller cooldowns, in the row of tiles.", "utility tiles"),
	Row("trackedBuffs", "Tracked buffs", "Buffs you track, as icons on the cooldown manager.", "buff icons"),
	Row("trackedBars", "Tracked bars", "Buffs you track, as bars with their time left.", "bars timers"),
	{ key = "display", piece = { "shydock-cockpit", "shydock-shell" }, label = "Health and power", words = "personal resource display mana energy rage bars under character",
		apply = function() ns.Preview.Switch() end,
		desc = "Your health and power show in the cooldown manager too, just under your character." },
	{ note = "To have a piece stand on its own, take the cooldown manager apart (below)." },
	{ key = "cockpitFollow", piece = { "shydock-cockpit", "shydock-shell" }, label = "See-through", enabled = Plate, words = "opacity transparent solid background",
		desc = "The cooldown manager is as see-through as the Background you set in Theme. With this off, it's solid." },
	-- (On, but the layout in use was written without it: off is the truth, and switching it on writes it.)
	{ key = "cooldownsInCombat", piece = { "shydock-cockpit", "shydock-shell" }, label = "Cooldowns in combat only", enabled = Plate, words = "hide out of combat essential utility fight",
		get = function() return T.db.cooldownsInCombat and not L.CooldownsWaiting() end,
		apply = function() L.CooldownsInCombat() end,
		desc = "Your cooldowns show only in a fight, and tracked buffs stay up. You'll be asked to reload." },
	{ key = "swing", label = "Swing timer", enabled = Plate, words = "weapon speed auto attack next swing", apply = Switched("shydock-swing"),
		preset = { all = true },
		desc = "A bar for each weapon takes your cast bar's spot while you swing. With this off, you get the game's swing timer if it's on." },
	{ note = "The swing bar turns gold with a next-swing ability queued, and red when your target is out of reach." },
	-- (A layout by role keeps the bars by your frames: there it is the pings' alone, if there are any.)
	{ key = "joined", piece = "shydock-bars", label = "Bars and pings attached", enabled = Arranged, words = "tracked bars markers joined flap bay",
		shown = function() return not ns.Console.ROLE[L.Style()] or ns.Parts.StripSize() ~= nil end,
		desc = "Your tracked bars and the pings join the cooldown manager. In a console by role, the bars stay by your frames." },
	-- (A rogue's, and only while ShyRogue's combo points are a piece on screen.)
	{ key = "blades", label = "Combo points on it", needs = "Rogue", enabled = Arranged, words = "blades rogue",
		shown = function() return UnitClassBase("player") == "ROGUE" and Shy.HUD.Find("shyrogue-combo") ~= nil end,
		desc = "Your combo points sit in the cooldown manager's top edge and move with it. With this off, they get their own box." },
	{ label = "Pieces", button = "Take apart", enabled = Plate, words = "loose socket handle separate",
		run = function()
			if not Calm() then return end
			Shy.Hub.Close()
			ns.Pieces.Enter()
		end,
		desc = "Opens Edit Mode with a handle on every piece. Drag one out, or drop it back on its socket." },
	{ label = "Place", button = "Center", enabled = Moved, words = "middle reset position",
		run = function()
			if Calm() then ns.Move.Reset() end
		end,
		desc = "Puts the cooldown manager back under your character." },

	{ section = "Bars" },
	{ label = "Action bars", items = STEPS, get = Step, set = SetStep, default = Step, enabled = Active,
		words = "rows side bars one two three every",
		says = function()
			local known = L.Abilities()
			local need = L.StepFor(known)
			if need > Step() then return ("%d abilities need %s"):format(known, STEP_NAMES[need]:lower()) end
			return ("room for %d abilities"):format(known)
		end,
		desc = "A bar you put away keeps its buttons. You'll be asked to reload." },

	{ section = "Your layout" },
	Shy.Settings.Layout("Drag the cooldown manager, your bars and anything else into place."),
	{ label = "Your old layout", button = "Go back", enabled = Active, words = "previous edit mode undo leave",
		run = function() L.Report(L.GoBack()) end,
		desc = "Switches to the Edit Mode layout you had before the console. You'll be asked to reload." },
	{ note = "A damage meter you dragged by its title stays where you put it. Right-click its title to give it back to the console." },
})
