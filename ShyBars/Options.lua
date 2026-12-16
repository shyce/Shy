-- Settings: the switch, what every button says and shows, how they feel to use, and each bar's own layout and pages.
-- The rows that lay a bar out are in its Edit Mode panel too (`piece`); its pages stay here. (Its button size too:
-- the panel's own size is the piece's, and a panel has eight rows of its own at most.)

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- least, most: a button's size. gap, pad: the most spacing and padding. stagger: the most a row stands further along.
local RANGE = { least = Shy.Slot.SIZES.small, most = Shy.Slot.SIZES.button * 2, gap = 12, pad = 16,
	stagger = Shy.Slot.SIZES.button }

local GROWS = {
	{ value = "rightdown", text = "Right, then down" },
	{ value = "rightup", text = "Right, then up" },
	{ value = "leftdown", text = "Left, then down" },
	{ value = "leftup", text = "Left, then up" },
	{ value = "downright", text = "Down, then right" },
	{ value = "downleft", text = "Down, then left" },
	{ value = "upright", text = "Up, then right" },
	{ value = "upleft", text = "Up, then left" },
}

local function Fills() return T.db.afford ~= "off" end

local list = {
	apply = function() T:Apply() end,
	{ key = "on", label = "Our action bars", words = "action bars buttons hotbar",
		desc = "Your action bars become ours, in the game's places, to lay out and size your way." },

	{ section = "On every button" },
	{ key = "keys", label = "Key names", words = "hotkey keybind binding text", desc = "Each button shows the key that presses it." },
	{ key = "macros", label = "Macro names", words = "macro text name", desc = "A macro's name shows along the bottom of its button." },
	{ key = "counts", label = "Counts", words = "charges stack items reagents", desc = "A button shows how many charges or items it has left." },
	{ key = "numbers", label = "Cooldown numbers", words = "cooldown timer countdown seconds", desc = "A cooldown shows its time left on the button." },

	{ section = "What buttons tell you" },
	{ key = "range", label = "Out of range", words = "red range distance far reach tint", dropdown = true,
		items = { { value = "icon", text = "Icon and key" }, { value = "key", text = "Key only" }, { value = "off", text = "Nothing" } },
		desc = "How a button shows that your target is too far away." },
	{ key = "active", label = "Active abilities", words = "queued casting repeat auto shot attack heroic strike highlight gold checked",
		items = { { value = "gold", text = "Gold frame" }, { value = "light", text = "Soft light" } },
		desc = "How an ability that's queued, casting or on repeat shows, like Heroic Strike or Auto Shot." },
	{ key = "afford", label = "Short of power", words = "afford cost rage energy mana power fill not enough", dropdown = true,
		items = { { value = "fill", text = "Icon fills" }, { value = "bar", text = "Bar under it" }, { value = "off", text = "Blue icon" } },
		desc = "An ability you can't afford yet fills as your rage, energy or mana comes in." },
	{ key = "affordColor", label = "Fill color", sub = true, shown = Fills, words = "afford power color accent",
		items = { { value = "theme", text = "Your color" }, { value = "power", text = "The power's" } },
		desc = "The fill takes your color, or the color of the power it waits for." },
	{ key = "fit", label = "Heal fit", words = "heal healing overheal waste mint", shown = function() return Shy.Heals.Present() end,
		desc = "A heal's button shows in mint how much would land on whoever you'd heal. Red is what would be wasted." },
	{ key = "casts", label = "Cast fill", words = "cast casting channel interrupt progress",
		desc = "The button you cast from fills as you cast. It flashes red if you're cut off." },

	{ section = "Their look" },
	{ key = "gloss", label = "Glossy buttons", words = "gloss shine highlight", desc = "A soft highlight runs across the top of each button." },
	{ key = "frames", label = "Button frames", words = "slim thin border frame",
		items = { { value = "auto", text = "Auto" }, { value = "slim", text = "Slim" }, { value = "full", text = "Full" } },
		desc = "Slim frames show more of each icon. Auto keeps them full only on our layouts." },

	{ section = "Using them" },
	{ key = "tips", label = "Tooltips", words = "tooltip hover point info",
		items = { { value = "always", text = "Always" }, { value = "calm", text = "Out of a fight" }, { value = "never", text = "Never" } },
		desc = "When pointing at a button shows what it does." },
	{ key = "leave", label = "Leave button", piece = "shybars.leave", words = "vehicle exit leave dismount",
		desc = "A button to get out of a vehicle shows beside your main bar while you can." },
}

-- A modifier's page: none, or one of the game's pages, named by the bar that shows it.
local PAGES = { { value = 0, text = "Off" } }
for page = 1, NUM_ACTIONBAR_PAGES do PAGES[#PAGES + 1] = { value = page, text = ns.Paging.Name(page) } end
local MODS = {
	{ key = "shift", label = "Shift page", desc = "Hold Shift and the bar turns to this page." },
	{ key = "ctrl", label = "Ctrl page", desc = "Hold Ctrl and the bar turns to this page." },
	{ key = "alt", label = "Alt page", desc = "Hold Alt and the bar turns to this page." },
}

-- (Only a class whose forms the game gives a page of their own has a use for paging by form.)
local function Forms()
	local _, class = UnitClass("player")
	return ns.Paging.FORMS[class] == true
end

for _, id in ipairs(ns.IDS) do
	local slot = ns.Slots.Get(id)
	local path = "bars." .. id .. "."
	local function On() return T.db.bars[id].on == true end
	local words = slot.title:lower() .. " action bar"
	local piece = "shybars." .. id   -- (the bar's piece: its panel in Edit Mode has the rows that lay it out)
	local function Row(e, here)
		if not here then e.piece = e.piece or piece end
		e.shown = e.shown or On
		e.words = words .. (e.words and (" " .. e.words) or "")
		list[#list + 1] = e
	end
	list[#list + 1] = { section = slot.title }
	-- (Its piece's On in Edit Mode follows it.)
	list[#list + 1] = { key = path .. "on", label = "Shown", words = words, desc = "The bar is on your screen.",
		apply = function()
			T:Apply()
			Shy:Fire("SHY_SWITCH", piece)
		end }
	Row({ key = path .. "buttons", label = "Buttons", min = 1, max = NUM_ACTIONBAR_BUTTONS, step = 1, settle = true,
		desc = "How many buttons the bar has." })
	Row({ key = path .. "columns", label = "Per row", min = 1, max = NUM_ACTIONBAR_BUTTONS, step = 1, settle = true,
		words = "columns rows", desc = "How many buttons stand in a row. Dragging the bar's edge sets it too." })
	Row({ key = path .. "size", label = "Button size", min = RANGE.least, max = RANGE.most, step = 1, settle = true,
		words = "scale big small", desc = "How big the bar's buttons are." }, true)
	Row({ key = path .. "spacing", label = "Spacing", min = 0, max = RANGE.gap, step = 1, settle = true,
		words = "gap", desc = "The gap between the bar's buttons." })
	Row({ key = path .. "padding", label = "Padding", min = 0, max = RANGE.pad, step = 1, settle = true,
		words = "margin", desc = "The room round the bar's buttons." })
	Row({ key = path .. "grow", label = "Fills", items = GROWS, dropdown = true,
		words = "grow direction", desc = "Which way the bar's buttons fill in." })
	Row({ key = path .. "stagger", label = "Row offset", min = 0, max = RANGE.stagger, step = 1, settle = true,
		words = "stagger keyboard", desc = "Each row stands this much further along, like a keyboard's rows." })
	Row({ key = path .. "through", label = "Click-through", words = "mouse clicks",
		desc = "Clicks go through the bar to the world. Its keys still work." })
	Row({ key = path .. "empty", label = "Empty buttons", words = "grid empty slots always show",
		items = { { value = "show", text = "Show" }, { value = "hide", text = "Hide" } },
		desc = "Empty buttons stay up, so you can drop a spell on them." }, true)
	Row({ key = path .. "forms", label = "Pages by form", words = "paging stance form stealth",
		shown = function() return On() and Forms() end,
		desc = "Your stances and forms turn the bar to a page of their own, as the game's main bar does." }, true)
	Row({ key = path .. "switch", label = "Page keys", words = "paging page arrows",
		desc = "The game's page keys and arrows turn this bar too." }, true)
	if id == "bar1" then
		Row({ key = path .. "pager", label = "Page arrows", words = "paging page arrows number",
			shown = function() return On() and T.db.bars[id].switch == true end,
			desc = "Arrows at the bar's two ends turn its page." })
	end
	Row({ key = path .. "override", label = "Vehicle abilities", words = "paging vehicle possess mind control override",
		desc = "While you control something else, its abilities take over the bar." }, true)
	for _, mod in ipairs(MODS) do
		Row({ key = path .. mod.key, label = mod.label, items = PAGES, dropdown = true,
			words = "paging modifier " .. mod.key, desc = mod.desc }, true)
	end
	Row({ key = path .. "selfcast", label = "Right-click on you", words = "self cast target heal",
		desc = "A right-click casts a helpful spell on you." }, true)
	if Shy.Settings.Shows then
		Shy.Settings.Shows(list, piece, "Shows", { shown = On, words = words })
	end
end

T:Settings(list)
