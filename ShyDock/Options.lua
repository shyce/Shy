-- The rows for the Settings room. The /shy window's Screen room (Preview.lua) offers the layout, size and bars too,
-- so both go through the same functions there (P.Wear, P.Bars).

local ADDON, ns = ...
local T = ns.T
local L = ns.Layout

ns.RefreshOptions = function()
	Shy.Settings.Refresh()
	ns.Preview.Refresh()
end

-- Names for L.STEPS, used by the Rows row.
local STEP_NAMES = { "One bar", "Two bars", "Three bars", "Every bar" }
local ROWS = { { value = 1, text = "One" }, { value = 2, text = "Two" }, { value = 3, text = "Three" } }
local SIDES = { { value = "none", text = "None" }, { value = "left", text = "Left" }, { value = "right", text = "Right" },
	{ value = "both", text = "Both" } }
local PIECES = { { value = "together", text = "Together" }, { value = "separate", text = "Separate" } }
local ORDERS = { { value = "cooldowns", text = "Cooldowns" }, { value = "utility", text = "Utility" } }

-- The `apply` of a setting that Edit Mode also shows as an on/off box. `id` is the piece's HUD id.
local function Switched(id)
	return function()
		T:Apply()
		Shy:Fire("SHY_SWITCH", id)
	end
end

-- For `enabled`: true, or false and the reason you see on the greyed out row.
local function Active()
	if L.IsActive() then return true end
	return false, "Pick a layout first."
end
local function Arranged()
	if not L.IsActive() then return Active() end
	if T.db.arrange then return true end
	return false, "Turn on Arrange around your bars first."
end
local function Plate()
	if L.Plated() then return true end
	return false, "Use our cooldown manager to change this."
end
-- See-through has nothing to show without the cooldown manager's background.
local function Backed()
	if L.Plated() and not T.db.cockpitPlate then return false, "Turn on Background first." end
	return Plate()
end
-- The order of the cooldown rows needs both of them.
local function BothRows()
	if L.Plated() and not (T.db.cooldowns and T.db.utility) then return false, "Turn on Cooldowns and Utility first." end
	return Plate()
end
-- Can the housing be drawn? The same test as ns.Housed.
local function Framed()
	if not Shy.UI.LookGameArt() or L.IsActive() or (ns.Bars ~= nil and ns.Bars.Ours()) then return true end
	return false, "This look keeps the game's bar art."
end
-- The swing timer also works outside the cooldown manager (T:OwnSwing).
local function Swinging()
	if ns.char ~= nil and ns.char.loose.swing then return true end
	return Plate()
end
-- "In combat only" hides the Cooldowns and Utility rows, so one of them has to be on.
local function Fighting()
	if L.Plated() and not (T.db.cooldowns or T.db.utility) then return false, "Turn on Cooldowns or Utility first." end
	return Plate()
end

-- Has the cooldown manager been dragged from its usual place?
local function Moved()
	if not L.Plated() then return Plate() end
	if T.db.cockpitX ~= T.defaults.cockpitX or T.db.cockpit ~= T.defaults.cockpit or ns.char.barsAt ~= nil then return true end
	return false, "It's already in place."
end

-- In combat, prints that you can't change it now and returns false.
local function Calm()
	return L.Report(not InCombatLockdown(), "combat")
end

-- Locked while ShyKeys has your keys laid out, since they use every bar.
local function BarsOpen()
	if not L.IsActive() then return Active() end
	local why = ns.Preview.BarsLocked()
	if why then return false, why end
	return true
end
local SIDES_WHY = { follows = "This layout puts them beside your rows.", room = "No room beside your rows." }
local function SidesOpen()
	local open, why = BarsOpen()
	if not open then return false, why end
	local P = ns.Preview
	if not P.BarsSided() then return false, SIDES_WHY.follows end
	if not P.SideThere("left") and not P.SideThere("right") then return false, SIDES_WHY.room end
	return true
end
local function Sided()
	local _, left, right = ns.Preview.BarsShown()
	return left and right and "both" or left and "left" or right and "right" or "none"
end
-- Returns how many abilities your bars have room for. The first side bar doesn't count: it's for food and the like.
local function Room()
	local rows, left, right = ns.Preview.BarsShown()
	local sides = (left and 1 or 0) + (right and 1 or 0)
	return (rows + math.max(sides - 1, 0)) * ns.Console.BUTTONS - L.SPARE
end

-- off: why the layout can't be picked on this screen, or nil. sub: a note when it only just fits.
local function Styles()
	local items = {}
	for _, row in ipairs(ns.Preview.STYLE_ROWS) do
		for _, key in ipairs(row[2]) do
			items[#items + 1] = { value = key, text = ns.Preview.STYLES[key],
				off = function()
					local fits, why = T:LayoutFits(key)
					return not fits and why or nil
				end,
				sub = function()
					return ns.Preview.Tight(ns.Console.Matched(key, L.Style())) and ns.Preview.TIGHT.short or nil
				end }
		end
	end
	return items
end
-- Search words for the Layout row: every layout's name and group.
local function StyleWords()
	local words = { "set up" }
	for _, row in ipairs(ns.Preview.STYLE_ROWS) do
		words[#words + 1] = row[1]
		for _, key in ipairs(row[2]) do words[#words + 1] = ns.Preview.STYLES[key] end
	end
	return table.concat(words, " "):lower()
end
-- Turns one of Preview.WAYS (versions of the same layout) into a row's items.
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
-- The `apply` of rows whose `set` already does everything (P.Wear and P.Bars).
local function Picked() end

-- Side bars, out or tucked into a drawer (Drawers.lua). Clicking a drawer's handle changes these too.
Shy:On("SHY_DRAWER", function() Shy.Settings.Refresh() end)
local function SideBar(key, label)
	return { id = "side." .. key, label = label, default = true, enabled = Active, words = "side bar drawer tuck rack handle",
		shown = function() return ns.Drawers.RackThere(key) end,
		get = function() return ns.Drawers.RackOut(key) end,
		set = function(v) ns.Drawers.PinRacks({ [key] = v and true or false }) end,
		apply = function() end,
		desc = "It stays out beside your bars. With this off, it tucks away until you point at its handle." }
end
-- In layouts with the minimap between your bars, both side bars are one block with one handle. This row replaces the
-- other two there.
local SideBars = { id = "side.both", label = "Side bars", default = true, enabled = Active, words = "side bar drawer tuck rack handle block",
	shown = function() return ns.Drawers.BlockThere() end,
	get = function() return ns.Drawers.RackOut("right") end,
	set = function(v) ns.Drawers.PinRacks({ right = v and true or false, left = v and true or false }) end,
	apply = function() end,
	desc = "They stay out beside the map. With this off, they tuck away until you click their handle." }

-- One row of the game's cooldown manager (L.ROW_ON in Layout.lua). They're hidden through our Edit Mode layout, so
-- this can't work on another one.
local function Plated()
	if L.Plated() then return true end
	return false, "Use our cooldown manager to switch rows."
end
-- Lays the screen out again after combat, for a row or the gryphons changed during it.
local afterFight
-- The `apply` of those rows and of Health and power.
local function SwitchRows()
	if InCombatLockdown() then
		afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	-- Preview.Switch doesn't write to a layout you've changed by hand, so save the rows into that one here.
	local byHand = L.IsActive() and L.Custom()
	ns.Preview.Switch()
	if byHand then L.CooldownsInCombat() end
end
afterFight = CreateFrame("Frame")
afterFight:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	-- The window may be closed by now. A layout tried from it stays a try until the window closes, so keep this one here.
	if L.IsActive() and not (L.Custom() or L.Previewing() or Shy.Hub.Lent()) then
		L.Report(L.Wear(L.Size(), L.Style(), { step = L.BarsNow(), fit = true }, function()
			T:Apply()
			L.Keep()
		end))
	else
		SwitchRows()
	end
end)
local function Row(key, label, desc, words)
	return { key = key, label = label, words = "cooldown manager show hide " .. words, desc = desc, enabled = Plated,
		apply = SwitchRows }
end
-- Whether each row is on, as one string to compare before and after a reset.
local function RowsOn()
	return tostring(T.db.cooldowns) .. tostring(T.db.utility) .. tostring(T.db.trackedBuffs) .. tostring(T.db.trackedBars)
		.. tostring(T.db.display)
end

T:Settings({
	reset = function()
		-- These remember the game's settings from before we changed them, so a reset must keep them.
		local swing, edit, shown = T.db.swingWas, T.db.swingEditWas, T.db.editShownWas
		local rows = RowsOn()
		T:ResetDB()
		T.db.swingWas, T.db.swingEditWas, T.db.editShownWas = swing, edit, shown
		T:Apply()
		if RowsOn() ~= rows then SwitchRows() end
		L.CooldownsInCombat()
	end,

	{ note = "This character isn't set up yet. Pick a layout to set it up.", alert = true,
		shown = function() return not Active() end },
	{ id = "style", label = "Layout", items = Styles, default = function() return ns.Console.STYLE end,
		get = function() return ns.Console.Base(L.Style()) end,
		set = function(v) ns.Preview.Wear("style", ns.Console.Matched(v, L.Style())) end,
		apply = Picked, words = StyleWords(),
		desc = "Where your bars, frames, chat and meter go." },
	-- Only for layouts that come with the minimap in either place (Console.LOW).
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
		apply = Picked, desc = "Where your minimap goes in this layout. In the corner, the meter sits on top of it." },
	{ id = "size", label = "Size", items = Sizes, default = function() return ns.Console.DEFAULT end, get = function() return L.Size() end, set = function(v) ns.Preview.Wear("size", v) end,
		apply = Picked, enabled = Active, words = "compact roomy grand big small",
		desc = "How much room chat, your bars and the meter take." },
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
	{ key = "housing", label = "Bar housing", enabled = Framed, words = "gryphons frame action bars steel pet bar",
		default = function() return L.IsActive() end,
		desc = "A frame sits behind your action bars and follows them when you move them." },
	-- They take room beside the bars, so our layout is laid out again.
	{ key = "gryphons", label = "Gryphons", words = "griffins end caps art game",
		default = function() return not L.IsActive() end,
		enabled = function()
			if L.IsActive() then return true end
			return false, "They always show on the game's bars."
		end,
		get = function() return ns.Gryphons() end,
		set = function(v)
			T.db.gryphons, T.db.gryphonsAsked = v and true or false, true
			ns.Housing.Apply()
			Shy:Fire("SHY_SWITCH", ns.Housing.ENDS.left.id)
			Shy:Fire("SHY_SWITCH", ns.Housing.ENDS.right.id)
			if not L.IsActive() then return end
			if InCombatLockdown() then
				afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
			else
				L.Report(L.SetUp(nil, nil, { live = true, pieces = false }))
			end
		end,
		desc = "The game's gryphons sit at each end of your main bar, in any layout. A layout you pick starts without them until you set this." },
	{ key = "arrange", label = "Arrange around your bars", enabled = Active, words = "boxes pieces spots homes console",
		desc = "Everything else on your screen gets a spot around your bars. Anything you moved stays where you put it." },
	{ key = "deck", label = "Guide and group panel", sub = true, enabled = Arranged, words = "deck dock tabs quest status",
		shown = function() return ns.Arrange.Decks() end, apply = Switched("shydock-deck"),
		desc = "Your quests and group status share one panel under the minimap. Right-click it to take one out." },
	{ key = "menuDrawer", label = "Menu in a drawer", sub = true, enabled = Arranged, words = "micro menu bags tray pull",
		piece = "shydock-menu",
		apply = Switched("shydock-menu"),
		desc = "The micro menu and bags tuck away under your quests. Click the handle to open them." },
	SideBar("left", "Left side bar"),
	SideBar("right", "Right side bar"),
	SideBars,
	{ note = "If you change these in a fight, they kick in when it ends." },

	{ section = "Cooldown manager" },
	Row("cooldowns", "Cooldowns", "Your main cooldowns, in the row under your character.", "essential gems"),
	Row("utility", "Utility", "Your smaller cooldowns, in the bottom row.", "utility tiles"),
	Row("trackedBuffs", "Tracked buffs", "Buffs you track, as icons on the cooldown manager.", "buff icons"),
	Row("trackedBars", "Tracked bars", "Buffs you track, as bars with their time left.", "bars timers"),
	{ key = "display", label = "Health and power", words = "personal resource display mana energy rage bars under character",
		apply = SwitchRows,
		desc = "Your health and power show in the cooldown manager too, just under your character." },
	{ id = "pieces", piece = "shydock-cockpit", label = "Pieces", items = PIECES, default = "together", enabled = Plate,
		words = "take apart separate loose handle move one own free",
		get = function() return ns.Pieces.Way() end,
		set = function(v)
			if Calm() then ns.Pieces.SetWay(v) end
		end,
		desc = "Separate leaves every piece where it is, and you can move each one in Edit Mode. Together puts them back." },
	{ key = "rowOrder", piece = "shydock-cockpit", label = "Top row", items = ORDERS, enabled = BothRows, words = "order swap cooldowns utility rows",
		desc = "Which cooldowns go on top. The others go in the bottom row." },
	{ key = "cockpitPlate", piece = "shydock-cockpit", label = "Background", enabled = Plate, words = "plate panel backdrop behind frame border",
		desc = "The panel behind your health, power, cast bar and tracked bars. With this off, only the pieces show." },
	{ key = "cockpitFollow", piece = "shydock-cockpit", label = "See-through", enabled = Backed, words = "opacity transparent solid background",
		desc = "The cooldown manager is as see-through as the Background you set in Theme. With this off, it's solid." },
	-- Reads as off while the layout in use was saved without it. Turning it on then saves it.
	{ key = "cooldownsInCombat", piece = "shydock-cockpit", label = "Cooldowns in combat only", enabled = Fighting, words = "hide out of combat essential utility fight",
		get = function() return T.db.cooldownsInCombat and not L.CooldownsWaiting() end,
		apply = function() L.CooldownsInCombat() end,
		desc = "Your cooldowns show only in a fight, and tracked buffs stay up." },
	{ key = "swing", label = "Swing timer", enabled = Swinging, words = "weapon speed auto attack next swing", apply = Switched("shydock-swing"),
		preset = { all = true },
		desc = "A bar for each weapon takes your cast bar's spot while you swing. With this off, you get the game's swing timer if it's on." },
	{ note = "The swing bar turns gold with a next-swing ability queued, and red when your target is out of reach." },
	-- In a role layout (Console.ROLE) the tracked bars stay by your frames, so this only moves the pings.
	{ key = "joined", piece = "shydock-bars", label = "Bars and pings attached", enabled = Arranged, words = "tracked bars markers joined flap bay",
		shown = function() return not ns.Console.ROLE[L.Style()] or ns.Parts.StripSize() ~= nil end,
		desc = "Your tracked bars and the pings join the cooldown manager. In a layout with your frames beside you, the bars stay by your frames." },
	{ key = "blades", label = "Combo points on it", needs = "Rogue", enabled = Arranged, words = "blades rogue",
		shown = function() return UnitClassBase("player") == "ROGUE" and Shy.HUD.Find("shyrogue-combo") ~= nil end,
		desc = "Your combo points sit in the cooldown manager's top edge and move with it. With this off, they move separately." },
	{ id = "center", label = "Place", button = "Center", enabled = Moved, words = "middle reset position",
		run = function()
			if Calm() then ns.Move.Reset() end
		end,
		desc = "Puts the cooldown manager back under your character." },

	{ section = "Bars" },
	{ id = "bars.rows", label = "Rows", items = ROWS, enabled = BarsOpen, apply = Picked,
		words = "action bars rows one two three keys",
		default = function() return ns.Console.Wears(L.Style()).rows end,
		get = function() return (ns.Preview.BarsShown()) end,
		set = function(v) ns.Preview.Bars("rows", v) end,
		says = function()
			local known = L.Abilities()
			if known > Room() then return ("%d abilities need %s"):format(known, STEP_NAMES[L.StepFor(known)]:lower()) end
			return ("room for %d abilities"):format(known)
		end,
		desc = "How many rows of action bars you show." },
	{ id = "bars.sides", label = "Side bars shown", items = SIDES, enabled = SidesOpen, apply = Picked,
		words = "action bars side left right both none keys",
		default = function()
			local wears = ns.Console.Wears(L.Style())
			return wears.left and wears.right and "both" or wears.left and "left" or wears.right and "right" or "none"
		end,
		get = Sided,
		set = function(v) ns.Preview.Bars("sides", v) end,
		desc = "Which side bars show beside your other bars." },
	{ note = "A bar you put away keeps its buttons. Your keys need every bar, so these stay put while they're on." },

	{ section = "Your layout" },
	Shy.Settings.Layout("Drag the cooldown manager, your bars and anything else into place."),
	{ id = "goBack", label = "Your old layout", button = "Go back", enabled = Active, words = "previous edit mode undo leave",
		run = function() L.Report(L.GoBack()) end,
		desc = "Switches to the layout you had before ours. You'll be asked to reload." },
	{ note = "A damage meter you dragged by its title stays where you put it. Right-click its title to give it back to your layout." },
})
