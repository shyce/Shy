-- The settings page. Rows with a `piece` also show in that bar's Edit Mode panel, which has room for eight.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- least and most are button sizes. gap, pad and stagger are the maximum spacing, padding and row offset.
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

local function Fills()
	if T.db.afford == "off" then return false, "A blue icon has no fill." end
	return true
end
local function Ours()
	if not T.db.on then return false, "Action bars are off." end
	return true
end

local list = {
	apply = function() T:Apply() end,
	{ key = "on", label = "Action bars", words = "action bars buttons hotbar",
		desc = "Replaces the game's action bars with ones you can resize and rearrange." },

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
		desc = "How a queued, casting or repeating ability looks, like Heroic Strike or Auto Shot." },
	{ key = "afford", label = "Short of power", words = "afford cost rage energy mana power fill not enough", dropdown = true,
		items = { { value = "fill", text = "Icon fills" }, { value = "bar", text = "Bar under it" }, { value = "off", text = "Blue icon" } },
		desc = "An ability you can't afford yet fills as your rage, energy or mana comes in." },
	{ key = "affordColor", label = "Fill color", sub = true, enabled = Fills, words = "afford power color accent",
		items = { { value = "theme", text = "Your color" }, { value = "power", text = "Power color" } },
		desc = "Your theme color, or the usual color for each power, like blue for mana." },
	{ key = "fit", label = "Heal bar", words = "heal healing overheal waste mint fit", shown = function() return Shy.Heals.Present() end,
		desc = "A thin bar on your heals. Green is how much would heal, red how much would be wasted." },
	{ key = "casts", label = "Cast fill", words = "cast casting channel interrupt progress",
		desc = "A button fills as you cast its spell, and flashes red if you're interrupted." },

	{ section = "Look" },
	{ key = "gloss", label = "Glossy buttons", words = "gloss shine highlight",
		shown = function() return not ns.Button.Glossless() end, desc = "A soft highlight runs across the top of each button." },
	{ key = "frames", label = "Button frames", words = "slim thin border frame",
		items = { { value = "auto", text = "Auto" }, { value = "slim", text = "Slim" }, { value = "full", text = "Full" } },
		desc = "Slim frames show more of each icon. Auto uses full ones only on our layouts." },

	{ section = "Other" },
	{ key = "tips", label = "Tooltips", words = "tooltip hover point info",
		items = { { value = "always", text = "Always" }, { value = "calm", text = "Out of combat" }, { value = "never", text = "Never" } },
		desc = "When pointing at a button shows what it does." },
	-- No `piece`: in Edit Mode the button has a separate On box, which SHY_SWITCH updates.
	{ key = "leave", label = "Leave button", words = "vehicle exit leave dismount flight taxi",
		apply = function()
			T:Apply()
			Shy:Fire("SHY_SWITCH", "shybars.leave")
		end,
		desc = "A button to leave a vehicle or end a flight early. It shows when you can." },
}

local PAGES = { { value = 0, text = "Off" } }
for page = 1, NUM_ACTIONBAR_PAGES do PAGES[#PAGES + 1] = { value = page, text = ns.Paging.Name(page) } end
local MODS = {
	{ key = "shift", label = "Shift page", desc = "Hold Shift to switch the bar to this page." },
	{ key = "ctrl", label = "Ctrl page", desc = "Hold Ctrl to switch the bar to this page." },
	{ key = "alt", label = "Alt page", desc = "Hold Alt to switch the bar to this page." },
}

-- Whether your class has stances or forms that change the bar's page.
local function Forms()
	local _, class = UnitClass("player")
	return ns.Paging.FORMS[class] == true
end

for _, id in ipairs(ns.IDS) do
	local slot = ns.Slots.Get(id)
	local path = "bars." .. id .. "."
	local function On() return T.db.bars[id].on == true end
	-- Row offset needs more than one row, or column on a bar that fills by columns.
	local function Lines()
		local set = T.db.bars[id]
		local _, _, columns, rows = ns.Bar.Measure(set)
		if ((ns.Bar.GROW[set.grow] or ns.Bar.GROW.rightdown).columns and columns or rows) > 1 then return true end
		return false, "The buttons are all in one line."
	end
	-- Self-cast needs clicks to reach the buttons.
	local function Clicks()
		if T.db.bars[id].through then return false, "Click-through is on." end
		return true
	end
	local function PageKeys()
		if not T.db.bars[id].switch then return false, "Needs Page keys on." end
		return true
	end
	local words = slot.title:lower() .. " action bar"
	local piece = "shybars." .. id
	-- Adds a row that shows while the bar is on. here: only on this page, not in the Edit Mode panel.
	local function Row(e, here)
		if not here then e.piece = e.piece or piece end
		e.shown = e.shown or On
		e.words = words .. (e.words and (" " .. e.words) or "")
		list[#list + 1] = e
	end
	list[#list + 1] = { section = slot.title }
	-- SHY_SWITCH updates the bar's On box in Edit Mode.
	list[#list + 1] = { key = path .. "on", label = "Shown", words = words, desc = "Shows this bar.",
		apply = function()
			ns.Follow.Want({ [id] = On() })
			T:Apply()
			Shy:Fire("SHY_SWITCH", piece)
		end }
	Row({ key = path .. "buttons", label = "Buttons", min = 1, max = NUM_ACTIONBAR_BUTTONS, step = 1, settle = true,
		desc = "How many buttons the bar has." })
	Row({ key = path .. "columns", label = "Per row", min = 1, max = NUM_ACTIONBAR_BUTTONS, step = 1, settle = true,
		words = "columns rows", desc = "Buttons in each row. You can also drag the bar's edge in Edit Mode." })
	Row({ key = path .. "size", label = "Button size", min = RANGE.least, max = RANGE.most, step = 1, settle = true,
		words = "scale big small", desc = "How big the bar's buttons are." }, true)
	Row({ key = path .. "spacing", label = "Spacing", min = 0, max = RANGE.gap, step = 1, settle = true,
		words = "gap", desc = "The gap between the bar's buttons." })
	Row({ key = path .. "padding", label = "Padding", min = 0, max = RANGE.pad, step = 1, settle = true,
		words = "margin", desc = "The space around the buttons." })
	Row({ key = path .. "grow", label = "Fills", items = GROWS, dropdown = true,
		words = "grow direction", desc = "Where the next button goes." })
	Row({ key = path .. "stagger", label = "Row offset", min = 0, max = RANGE.stagger, step = 1, settle = true, enabled = Lines,
		words = "stagger keyboard", desc = "Shifts each row over a bit, like the keys on a keyboard." })
	Row({ key = path .. "through", label = "Click-through", words = "mouse clicks",
		desc = "Clicks go through the bar to the world. Its keys still work." })
	Row({ key = path .. "empty", label = "Empty buttons", words = "grid empty slots always show",
		items = { { value = "show", text = "Show" }, { value = "hide", text = "Hide" } },
		desc = "Hidden ones still show while you drag a spell." }, true)
	Row({ key = path .. "forms", label = "Pages by form", words = "paging stance form stealth",
		shown = function() return On() and Forms() end,
		desc = "The bar changes page with your stance or form, like the game's main bar." }, true)
	Row({ key = path .. "switch", label = "Page keys", words = "paging page arrows",
		desc = "The game's page keys change this bar's page." }, true)
	if id == "bar1" then
		Row({ key = path .. "pager", label = "Page arrows", words = "paging page arrows number", enabled = PageKeys,
			desc = "Arrows next to the bar change its page." })
	end
	Row({ key = path .. "override", label = "Vehicle abilities", words = "paging vehicle possess mind control override",
		desc = "Shows the abilities of a vehicle or creature you control." }, true)
	for _, mod in ipairs(MODS) do
		Row({ key = path .. mod.key, label = mod.label, items = PAGES, dropdown = true,
			words = "paging modifier " .. mod.key, desc = mod.desc }, true)
	end
	Row({ key = path .. "selfcast", label = "Self-cast", words = "right-click self cast target heal", enabled = Clicks,
		desc = "Right-click casts helpful spells on you." }, true)
	if Shy.Settings.Shows then
		Shy.Settings.Shows(list, piece, "Shows", { shown = On, enabled = Ours, words = words })
	end
end

-- With the addon off, only the row that turns it on can be used. Shows adds its rows with Ours already.
for _, e in ipairs(list) do
	if e.key and e.key ~= "on" then
		local own = e.enabled
		e.enabled = function()
			local on, why = Ours()
			if on and own then return own() end
			return on, why
		end
	end
end

T:Settings(list)
