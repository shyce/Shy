-- Pictures of the screen layouts, and what happens when you pick one.
--   P.Section(parent, width, height)         the layouts page in the /shy window
--   P.Gallery(parent, width, height, opts)   the layout cards, by category, with search
--   P.Sizes(parent, width, opts)             the size cards, each showing the picked layout at that size
--   P.Blocks                                 a screen as flat blocks: a planned layout, or your screen now
--   P.Stage(parent, width, opts)             a picture of a layout: S:Draw(size, style, grow, vessel), S.holder
--       opts.focus   "vessel" draws only the cooldown manager instead, in detail, opts.height tall
--       opts.look    function returning the look to draw it in. Default: the theme's.
--       opts.bare    true: no border, for a card that has one
--   P.BarsDrawing(parent, dot, gap)          a small drawing of which bars you have: f:Paint(have, want)
--
-- A stage is a screen-sized frame scaled down, so pieces use the screen units of Layout.Plan and Layout.Cockpit.
-- Picker.lua draws the cooldown manager on it (ns.Vessel.DrawOn) with S.tools.
--
-- Names used here:
--   style     a layout's key (Console.ROLE). A "way" is a variant of one, like the map in another corner. A "design" is
--             an older or newer version of one (Console.DESIGNS).
--   cockpit   the cooldown manager under your character, also called the vessel. "Plate" is its background.
--   grow      show only the bars your level needs

local ADDON, ns = ...
local T = ns.T
local UI, Skin, Theme, Console = Shy.UI, Shy.Skin, Shy.Theme, ns.Console
local floor, max, min = math.floor, math.max, math.min
local C = UI.colors

local P = {}
ns.Preview = P

-- Fills empty cooldown rows in `all` (from Layout.Shown) with a few of your class's cooldowns, or plain tiles. Without
-- them a new character would pick a cooldown size from an empty picture. Changes and returns `all`.
local SAMPLE = { essential = 4, utility = 4 }
local PICTURED = { essential = "gems", utility = "utility" }   -- the row's name in Picker.lua
function P.Sampled(all)
	local copy = {}
	for _, field in ipairs({ "wide", "tall", "count", "shown" }) do
		copy[field] = {}
		for key, value in pairs(all[field] or {}) do copy[field][key] = value end
	end
	for _, def in ipairs(ns.Layout.ROWS) do
		local n = SAMPLE[def.key]
		if n and not copy.wide[def.key] then
			local class = ns.Vessel and ns.Vessel.ClassPictures and ns.Vessel.ClassPictures(PICTURED[def.key], n)
			if class and #class > 0 then n = #class end
			local size, gap = def.height, def.gap or 2
			local across = math.min(n, def.limit or 8)
			copy.wide[def.key], copy.tall[def.key], copy.count[def.key] = across * (size + gap) - gap, size, n
			copy.shown[def.key] = true
		end
	end
	for field, value in pairs(copy) do rawset(all, field, value) end
	return all
end

P.NAMES = { compact = "Compact", roomy = "Roomy", grand = "Grand" }
local WORDS = {
	compact = "Chat and the meter line up with your unit frames. Small text.",
	roomy = "Wider and a little taller. Medium text.",
	grand = "Widest and tallest. Large text, for a big screen.",
}
P.STYLES = { console = "Bridge", flanks = "Side Racks", open = "Open Floor", stack = "Bar Stack", horizon = "Horizon",
	hearth = "Hearth", throwback = "Throwback", center = "Heads Up", wings = "Wings", zen = "Zen", twin = "Twin Decks",
	healer = "Huddle", healerside = "Sideline", lifeline = "Lifeline", tank = "Bulwark", tavern = "Tavern",
	porch = "Porch", compass = "Compass", duel = "Duel", spine = "Spine", bookends = "Bookends", minimal = "Minimal",
	fineline = "Fine Line" }
-- A way has its layout's name.
for way, base in pairs(ns.Console.BASE) do
	P.STYLES[way] = P.STYLES[way] or P.STYLES[base]
end
-- Categories: { name, layouts }. Every layout must be in one.
P.STYLE_ROWS = {
	{ "Along the bottom", { "console", "bookends", "flanks", "open", "stack", "horizon", "fineline", "porch", "throwback",
		"compass", "tavern" } },
	{ "Around you", { "center", "duel", "spine", "wings", "zen", "minimal" } },
	{ "Split down the middle", { "hearth", "twin" } },
	{ "Healing and tanking", { "healer", "healerside", "lifeline", "tank" } },
}
-- For layouts that barely fit your screen (Parts.Tight).
P.TIGHT = { short = "Tight on this screen",
	quests = "Your quests get little room on this screen. Making everything smaller helps.",
	pieces = "Some pieces overlap on this screen. Making everything smaller helps." }
local STYLE_WORDS = {
	console = "Chat, your bars and the meter run together along the bottom.",
	bookends = "Chat, your bars and the meter in one band, with a tall side bar at each end.",
	flanks = "Your bars in the middle with a tall side bar either side. Chat and the meter keep the corners.",
	open = "Your side bars sit on low shelves at both ends, as big as your other bars.",
	stack = "Your side bars stack as rows over your bars in one tall block, with your frame and your target's at either end.",
	horizon = "Everything in one low line along the bottom, so you see more of the world.",
	hearth = "The map is bottom middle, with your bars either side.",
	fineline = "Two rows of bars and a slim chat. Your party goes between your frame and your target's.",
	throwback = "Your frame and your target's in the top left, two blocks of buttons down the right. It's laid out like the original game.",
	center = "Your frames go either side of your character, with your bars under your feet.",
	wings = "A slim column down each side with a tall bar inside it. Chat and your group on the left, the map, quests and meter on the right.",
	zen = "Just your frame, your main bar and your target's frame in one line. Point at it to see the rest.",
	minimal = "One bar under your feet, with your frames close beside you. Point at it to see the rest.",
	twin = "Your bars in one strip of three blocks, with your cooldowns right above the middle one.",
	healer = "Your group goes in a row right under your character, with your frame and your target's at either end.",
	healerside = "Your group goes left of your character, where many healers like it.",
	lifeline = "Your group goes above chat, bottom left. Your bars stay along the bottom.",
	tank = "Your party beside you, the threat list beside your target.",
	tavern = "Two chats. General and whispers on the left, party and combat on the right.",
	porch = "One bar on top of chat and another on top of the meter. Your frame and your target's go above them.",
	compass = "Your map is top left with your group under it. Quests stay top right.",
	duel = "Your frame and your target's face each other, each with a side bar under it.",
	spine = "Your cooldowns go right under your feet, with your frame and your target's at either end. You see one bar. Point at it to see the rest.",
}
P.STYLE_WORDS = STYLE_WORDS
-- Shown under the layout's picture. 18 letters at most, or it gets cut off.
P.STYLE_SHORT = {
	console = "One joined band", bookends = "Tall bars at ends", flanks = "Tall side bars", open = "Shelves either end",
	stack = "One tall stack", horizon = "One low line", hearth = "Map in the middle",
	fineline = "Party in between", minimal = "Just one bar",
	throwback = "Like the original", center = "Frames beside you", wings = "A column each side", zen = "One simple line",
	twin = "Two mirrored decks", tavern = "Two chat windows",
	healer = "Group under you", healerside = "Group left of you", lifeline = "Group on chat", tank = "Party and threat",
	porch = "Bars above chat", compass = "Map top left", duel = "Bars under frames", spine = "Cooldowns up close",
}
-- The choices for where the map goes (Console.LOW).
P.WAYS = {
	map = { { "top", "Top right" }, { "low", "Bottom right" } },
}

-- Short facts about each layout, listed and searched. The classic layouts are written out here. P.Facts makes the
-- others from Console.ROLE.
local FACTS = {
	console = { "Map top right", "Frames on the bars", "Chat, bars and meter joined", "Side bars beside the rows" },
	bookends = { "Map top right", "Frames on the bars", "Chat, bars and meter joined", "Tall side bars past chat and the meter" },
	flanks = { "Map top right", "Frames on the bars", "Tall side bars by your bars", "Chat and meter in the corners" },
	open = { "Map top right", "Frames on the bars", "Side bars on low shelves", "Chat and meter in the corners" },
	stack = { "Map top right", "Frames at the bars' ends", "Side bars as rows", "Group over chat",
		"Chat and meter in the corners", "Threat over the meter" },
	wing = { big = "Big chat and meter", slim = "Slim chat and meter" },
	rows = { "Starts with one bar", "Starts with two bars" },
	map = { low = "Map bottom right", mid = "Map bottom middle", west = "Map top left" },
	middle = "Bars either side of your cooldowns",
	frames = { low = "Frames on the bars", corner = "Frames top left", ends = "Frames at the bars' ends",
		roofs = "Frames on chat and the meter" },
	cockpit = "Cooldowns at your feet",
	side = { roofs = "Side bars on chat and the meter", hung = "Side bars under your frames", right = "Side bars up the right side",
		edges = "Side bars up both sides", past = "Side bars past your frames" },
	plays = { healer = "For healing", tank = "For tanking" },
	over = { chat = "over chat", meter = "over the meter", target = "over your target" },
}
function P.Facts(style)
	if FACTS[style] then return FACTS[style] end
	local role = ns.Console.ROLE[style]
	local out = {}
	out[#out + 1] = FACTS.map[role.map] or "Map top right"
	out[#out + 1] = FACTS.frames[role.frames] or (role.unitY and "Frames beside you" or "Frames over the bars")
	local G = role.group
	if G.low then out[#out + 1] = "Party under you" end
	out[#out + 1] = G.under and "Raid under you" or G.low and "Raid left of you" or G.over and ("Group " .. FACTS.over[G.over])
		or G.corner and "Group top left" or G.left and "Group at the left" or "Group left of you"
	if role.meter == "chat" then out[#out + 1] = "Meter over chat" end
	if role.meter == "second" then out[#out + 1] = "A second chat window" end
	if role.wing and role.wing ~= 1 then out[#out + 1] = FACTS.wing[role.wing > 1 and "big" or "slim"] end
	if role.column then out[#out + 1] = FACTS.wing.slim end
	out[#out + 1] = role.map == "mid" and "Bars either side of the map" or role.middle and FACTS.middle
		or role.bars and "Bars under your feet"
		or "Bars on the floor"
	if role.side then out[#out + 1] = FACTS.side[role.side] end
	if role.cockpit then out[#out + 1] = FACTS.cockpit end
	if role.edge then out[#out + 1] = "A bar down the right edge" end
	local rows = ns.Console.Wears(style).rows
	if FACTS.rows[rows] then out[#out + 1] = FACTS.rows[rows] end
	if role.reveal then out[#out + 1] = "Extra bars when pointed at" end
	local T = role.threat
	out[#out + 1] = T.over and ("Threat " .. FACTS.over[T.over]) or "Threat by your target"
	if role.combat then out[#out + 1] = "Meter in fights only" end
	if FACTS.plays[role.plays] then out[#out + 1] = FACTS.plays[role.plays] end
	FACTS[style] = out
	return out
end
-- Extra search words. The name, description, category and facts are searched too.
P.STYLE_SEARCH = {
	console = "default console bridge joined dock bottom band",
	bookends = "bookends console classic original tall upright racks outer ends chat meter joined band",
	flanks = "console islands side racks flanks beside plates parlor floor corners tall upright classic original",
	open = "open floor shelves shelf low world corners classic",
	stack = "bar stack stacked rows tall one block tower corners classic frames ends",
	horizon = "small laptop thin 768 low line letterbox new start sprout",
	fineline = "fineline small laptop thin 768 strip slim two rows party middle",
	minimal = "clean hidden immersive one bar cinema quiet hover reveal",
	hearth = "minimap center centre middle split bars quest trail",
	throwback = "old 2004 vanilla original nostalgia classic corner nook",
	tavern = "tavern two chats second chat window whisper guild trade social roleplay rp mirror",
	center = "dps damage leveling heads up melee ranged caster close wide",
	wings = "ultrawide 21:9 wide columns sidebars edges tall upright side bars totem quest wayfarer",
	zen = "clean hidden immersive one minimal cinema pocket quiet",
	twin = "twin decks split two blocks cooldown manager middle centre gamepad controller symmetric",
	healer = "heal grid raid party mouse middle centre huddle medic",
	healerside = "heal grid raid party mouse left side triage sideline",
	lifeline = "heal corner chat left floor",
	tank = "threat aggro dashboard bulwark warden party",
	porch = "big chat meter roof panels lower third floor tall",
	compass = "minimap top left corner group tower quests right west",
	duel = "pvp arena face to face shoulders high health over fight dps melee",
	spine = "cooldown manager feet close center clean hidden one bar dps caster",
}

-- Words for each design of a layout, by its number in Console.DESIGNS. The tables above describe the newest one. An
-- earlier design can override line, short, search and facts.
--   differs   what's different from the design before it
--   back      what changes if you go back to it
-- `differs` and `back` are shown on a bar that doesn't wrap: 46 letters at most.
P.DESIGN_WORDS = {
	wings = {
		{ line = "Chat, the meter and your group on the left, the map and quests on the right, with a tall bar inside each.",
			short = "Bars up both sides", search = "ultrawide 21:9 wide stack tower left edge sidebar column totem quest wayfarer",
			back = "Meter back on chat. Frames by the side bars." },
		{ differs = "Meter moves right. Frames at the bars' ends." },
	},
	stack = {
		{ line = "Your side bars stack as rows over your bars, all in one tall block.",
			facts = { "Map top right", "Frames on the bars", "Side bars as rows", "Chat and meter in the corners" },
			search = "bar stack stacked rows tall one block tower corners classic",
			back = "Frames back on top of the block." },
		{ differs = "Frames at the block's ends. Group over chat." },
	},
	hearth = {
		{ back = "Three rows of bars, one down the right edge." },
		{ differs = "Two rows of bars. None down the right edge.", back = "Starts with two rows of bars." },
		{ differs = "Two bars on each side of the map." },
	},
	twin = {
		{ line = "Your cooldowns are bottom middle, with a block of bars either side.",
			back = "Cooldowns back between the bars." },
		{ differs = "A third block of bars in the middle." },
	},
}
P.DESIGN = { new = "New design", earlier = "Earlier design", tip = "New design: %s",
	newer = "You're previewing the new %s.", older = "You're previewing the earlier %s." }

-- Fields you can filter by in the search box, as in "bars:1", "role:healer" or "map:low". P.Tags gives a layout's words
-- for each. Screens you saved yourself have none.
P.TAGS = { "bars", "sides", "role", "map", "frames", "screen", "group" }
local TAGGED = {
	role = { center = "dps damage", duel = "dps damage", spine = "dps damage" },
	small = { horizon = true, zen = true, fineline = true, minimal = true },
	group = { under = "under middle", left = "left edge", over = "chat", corner = "corner top", low = "under row" },
}
local tags = {}
function P.Tags(style)
	if tags[style] then return tags[style] end
	local Con = ns.Console
	local role, wears, fits = Con.ROLE[style], Con.Wears(style), Con.Needs(style)
	local out = {
		bars = tostring(wears.rows),
		sides = tostring((wears.left and 1 or 0) + (wears.right and 1 or 0)),
		role = role and role.plays or TAGGED.role[style] or "any",
		map = role and (role.map == "low" and "low corner" or role.map == "mid" and "middle" or role.map == "west" and "left corner")
			or "top",
		frames = not role and "bars" or role.frames == "low" and "bars low" or role.frames == "corner" and "corner top"
			or role.frames == "ends" and "ends bars" or role.frames == "roofs" and "chat meter roof" or "beside",
		screen = fits and "wide" or TAGGED.small[style] and "small" or "any",
	}
	local G = role and role.group
	out.group = not G and "top left"
		or G.under and TAGGED.group.under or G.left and TAGGED.group.left or G.corner and TAGGED.group.corner
		or G.over and (G.over == "chat" and TAGGED.group.over or "meter right")
		or G.low and TAGGED.group.low or "left side"
	-- Only searchable with ShyKeys on (P.TagNames).
	out.keys = wears.rows >= 3 and wears.left and wears.right and "yes ready" or "no"
	tags[style] = out
	return out
end
local KEYS_TAGS = {}
for i, field in ipairs(P.TAGS) do KEYS_TAGS[i] = field end
KEYS_TAGS[#KEYS_TAGS + 1] = "keys"
function P.TagNames()
	return Shy.Keys ~= nil and KEYS_TAGS or P.TAGS
end

local DIM, ACCENT = C.dim, Theme.Accent

-- The stage

local FIELD = UI.GALLERY.PICTURE.field             -- under the backdrop
local BACKDROP = UI.GALLERY.PICTURE.ground
local WELL = C.track                               -- bar track
local GEM = { 0.20, 0.23, 0.29 }                   -- placeholder icon
local HEALTH = UI.SCENE.health
local POWER = { ROGUE = Theme.POWER[3], WARRIOR = Theme.POWER[1] }   -- energy, rage
local MANA = Theme.POWER[0]
P.COLORS = { HEALTH = HEALTH, POWER = POWER, MANA = MANA, GEM = GEM }   -- for Picker.lua

-- Returns a set of bars in the form Layout.StepOf returns. The same bars always give the same table, so callers can
-- compare tables.
local steps, worn = {}, {}
function P.Steps(rows, right, left)
	local key = rows .. (right and "R" or "") .. (left and "L" or "")
	local step = steps[key]
	if not step then
		step = { bar2 = rows >= 2, bar3 = rows >= 3, right = right and true or false, left = left and true or false }
		steps[key] = step
	end
	return step
end
-- Returns the bars a layout comes with (Console.Wears). worn.at holds the design each was read for, since designs can have different bars.
worn.at = {}
function P.Worn(style)
	local step, rev = worn[style], Console.Rev(style)
	if not step or worn.at[style] ~= rev then
		local wears = Console.Wears(style)
		step = P.Steps(wears.rows, wears.right, wears.left)
		worn[style], worn.at[style] = step, rev
	end
	return step
end

-- Returns the bars you have buttons on (a P.Steps table). nil with your keys laid out: ShyKeys fills every bar, so that
-- doesn't say which ones you use without it.
function P.Used()
	if P.Keys.Laid() then return nil end
	local used = ns.Layout.Used()
	return P.Steps(Console.RowsOf(used), used.right, used.left)
end
-- Returns the bars in a layout's picture until you pick it: the ones it comes with and the ones in `used` (P.Used).
function P.Shown(style, used)
	local step = P.Worn(style)
	if not used then return step end
	return P.Steps(max(Console.RowsOf(step), Console.RowsOf(used)), step.right or used.right, step.left or used.left)
end

-- When a layout switches to another design (Console.Wear), swap in that design's words and forget its facts and tags.
local newest = {}
for base in pairs(P.DESIGN_WORDS) do
	newest[base] = { line = STYLE_WORDS[base], short = P.STYLE_SHORT[base], search = P.STYLE_SEARCH[base], facts = FACTS[base] }
end
Console.OnDesign(function(base, rev)
	local words, new = P.DESIGN_WORDS[base], newest[base]
	if not words then return end
	local latest = rev == Console.Latest(base)
	local said = not latest and words[rev] or new
	STYLE_WORDS[base] = said.line or new.line
	P.STYLE_SHORT[base] = said.short or new.short
	P.STYLE_SEARCH[base] = said.search or new.search
	-- With nil, P.Facts works them out again.
	FACTS[base] = said.facts or latest and new.facts or nil
	tags[base] = nil
	for way, of in pairs(Console.BASE) do
		if of == base then FACTS[way], tags[way] = nil, nil end
	end
end)
-- Says what changes when you go from design `had` to design `rev`, or "".
function P.Differs(style, rev, had)
	local words = P.DESIGN_WORDS[Console.Base(style)]
	local said = words and words[rev]
	return said and (rev > had and said.differs or rev < had and said.back) or ""
end

-- ShyKeys fills all three rows and both side bars.
P.KEYED = P.Steps(3, true, true)
function P.HoldsKeys(style)
	return P.Worn(style) == P.KEYED
end
-- Returns the bars ShyKeys adds to `base` (a P.Steps table), or nil if it adds none.
local gained = {}
function P.Gained(base)
	if not base or base == P.KEYED then return nil end
	local add = gained[base]
	if not add then
		add = { bar2 = not base.bar2, bar3 = not base.bar3, right = not base.right, left = not base.left }
		gained[base] = add
	end
	return add
end
local SAID = { rows = { "one row", "two rows", "three rows" }, sides = { [0] = "no side bars", "one side bar", "both side bars" } }
function P.BarsSaid(step)
	return SAID.rows[Console.RowsOf(step)] .. " and " .. SAID.sides[(step.right and 1 or 0) + (step.left and 1 or 0)]
end
-- Returns the bars you get when you switch to layout `to` (Console.Carry), without empty side bars that don't fit at
-- `size`.
--   now   the bars you have (a P.Steps table)
--   set   the ones you changed yourself (P.SetByHand)
function P.Carried(to, now, set, size)
	local used = P.Used()
	local rows, left, right = Console.Carry(to, Console.RowsOf(now), now.left, now.right, set, used)
	right, left = P.SidesFit(size, to, rows, P.From(), right, left, used)
	return P.Steps(rows, right, left)
end
-- Returns which bars you changed yourself on `style` (Console.SetByHand). A side bar that's off because it doesn't fit
-- doesn't count as your change, so it can come back when there's room. On a layout that isn't ours there's nothing to
-- compare your bars with, so none count.
function P.SetByHand(style, now, size)
	if not ns.Layout.IsActive() then return {} end
	local rows = Console.RowsOf(now)
	local set = Console.SetByHand(style, rows, now.left, now.right, P.Used())
	local right, left = P.SidesFit(size, style, rows, P.From(), true, true)
	if not right or not P.Sided(style) then set.right = nil end
	if not left or not P.Sided(style) then set.left = nil end
	return set
end

-- Laying your keys out and putting them back (ShyKeys). Does nothing without ShyKeys.
P.Keys = {}
P.KEYS_READY = "Holds every bar your keys need."
local function Mine()
	local K = Shy.Keys
	local mine = K and K.Mine and K.Mine()
	return K, mine
end
function P.Keys.Laid()
	local K, mine = Mine()
	return mine ~= nil and K.Has ~= nil and K.Has(mine.addon) and true or false
end
-- Returns true, or false, why ("combat", "macros", "off") and the macro room table from Shy.Keys.Lay.
function P.Keys.Lay()
	local K, mine = Mine()
	if not (mine and K.Lay) then return false end
	local result, why, space = K.Lay(mine.addon, mine.jobs, mine.opts)
	return result ~= nil, why, space
end
function P.Keys.Unlay()
	local K, mine = Mine()
	if not (mine and K.Unlay) then return false end
	local result, why = K.Unlay(mine.addon)
	return result ~= nil, why
end
function P.Keys.Say(why, space)
	if why == "combat" then
		T:Print("you can change your keys once the fight is over.")
	elseif why == "macros" and space then
		T:Print(("your keys need room for %d more macros. Delete some you don't use, then try again."):format(space.short))
	end
end

-- A screen as a list of colored blocks, drawn by S:Blocks. Each is { left, bottom, right, top, kind = }, x from the
-- middle of the screen, y from the bottom. list.n is how many are in use: the table can hold old ones after that.
--   P.Blocks.Plan(g, now, c, out, added)    a layout already planned (Layout.Plan, Layout.Cockpit)
--   P.Blocks.Planned(size, style, bars)     plans the layout too
--   P.Blocks.Live(out)                      your screen now, measured from its frames
--   P.Blocks.Game(preset, bars, out)        one of the game's Edit Mode layouts
-- All return list, width, height. `out` is the list to fill. Without it, Plan reuses one shared list, so draw it before
-- you call Plan again. Live and Game make a new one.
P.Blocks = {}
--   THREAT   a sample threat meter, for when you don't have one
--   TO       piece kind (Parts.List) -> block kind
--   COLOR    unit frame color -> block kind
--   GAME     the game's frames, by kind
--   BOX      our HUD boxes, by id. LESSER are drawn smaller, PALE fainter.
--   WHOLE    skip frames covering this much of the screen
local BLOCKS = {
	scratch = { n = 0 }, with = {}, seen = {},
	THREAT = { id = "sample", width = 220, head = 31, row = 29, rows = 6, height = 31 + 6 * 29, scale = 1 },
	TO = { chat = "chat", deck = "deck", xp = "xp", petbar = "pet", threat = "threat", map = "map", guide = "guide",
		objectives = "quests", menu = "window", bags = "window" },
	COLOR = { bad = "target", mana = "focus" },
	GAME = {
		{ "bars", "MainActionBar" }, { "bars", "MultiBarBottomLeft" }, { "bars", "MultiBarBottomRight" },
		{ "bars", "MultiBar5" }, { "bars", "MultiBar6" }, { "bars", "MultiBar7" }, { "bars", "StanceBar" },
		{ "sides", "MultiBarRight" }, { "sides", "MultiBarLeft" }, { "pet", "PetActionBar" },
		{ "you", "PlayerFrame" }, { "you", "PetFrame", small = true }, { "target", "TargetFrame" },
		{ "focus", "FocusFrame", small = true }, { "group", "PartyFrame" }, { "group", "CompactRaidFrameContainer" },
		{ "chat", "ChatFrame1" }, { "meter", "DamageMeter" }, { "quests", "ObjectiveTrackerFrame" },
		{ "buffs", "BuffFrame" }, { "buffs", "DebuffFrame", faint = true },
		{ "cooldowns", "EssentialCooldownViewer" }, { "cooldowns", "UtilityCooldownViewer" },
		{ "cooldowns", "BuffIconCooldownViewer" }, { "cooldowns", "BuffBarCooldownViewer" },
		{ "xp", "MainStatusTrackingBarContainer" }, { "window", "MicroMenuContainer" }, { "window", "BagsBar" },
	},
	BOX = { ["shyframes-player"] = "you", ["shyframes-pet"] = "you", ["shyframes-target"] = "target",
		["shyframes-targettarget"] = "target", ["shyframes-focus"] = "focus", ["shyframes-party"] = "group",
		["shybuffs-shelf"] = "buffs", ["shybuffs-debuffs"] = "buffs", ["shybuffs-missing"] = "buffs", ["shyquest-tracker"] = "guide",
		["shyquest-objectives"] = "quests", ["shyquest"] = "quests", ["shydock-deck"] = "deck",
		["shyskin.meter"] = "meter", ["shychat.second"] = "chat" },
	LESSER = { ["shyframes-pet"] = true, ["shyframes-targettarget"] = true, ["shyframes-focus"] = true },
	PALE = { ["shybuffs-debuffs"] = true },
	WHOLE = 0.9,
	-- For P.Blocks.Game:
	--   BASE    the main bar
	--   STACK   the rows the game puts above it, in order, each with its field in a P.Steps table
	--   SIDES   the side bars, outer one first, SIDE_GAP apart
	--   AURAS   ShyBuffs' boxes, by their piece in the written places (Places.lua)
	--   DEEP    how many frames to follow an anchor through
	--   UNITS   our unit frames, each with its block's kind
	--   PLAIN   the game's unit frames, for when ours are off. The frame is larger than its art by `inset`: left, bottom,
	--           right, top
	--   CAP_LOW   how far a gryphon starts under the main bar
	BASE = "MainActionBar",
	STACK = { { "MultiBarBottomRight", "bar3" }, { "MultiBarBottomLeft", "bar2" } },
	SIDES = { { "MultiBarRight", "right" }, { "MultiBarLeft", "left" } },
	AURAS = { buffs = "shybuffs-shelf", debuffs = "shybuffs-debuffs" },
	SIDE_GAP = 5, DEEP = 4, CAP_LOW = 20, rects = {},
	UNITS = { { "player", "you" }, { "pet", "you", small = true }, { "target", "target" },
		{ "targettarget", "target", small = true }, { "focus", "focus", small = true }, { "party", "group" } },
	PLAIN = { { "you", "PlayerFrame", inset = { 21, 18, 19, 18 } }, { "target", "TargetFrame", inset = { 21, 19, 22, 17 } } },
	--   QUESTS  our quest lists' boxes
	QUESTS = { "shyquest", "shyquest-objectives" },
}

local function Block(out, kind, l, b, r, t)
	local n = out.n + 1
	local block = out[n]
	if block then
		block.faint, block.outline, block.small, block.apart, block.share, block.added = nil, nil, nil, nil, nil, nil
		block.side, block.game = nil, nil
	else
		block = {}
		out[n] = block
	end
	out.n = n
	block[1], block[2], block[3], block[4], block.kind = l, b, r, t, kind
	return block
end

-- Your quest list's box that's on now, or nil.
local function QuestBox()
	for _, id in ipairs(BLOCKS.QUESTS) do
		local box = Shy.HUD.Find(id)
		if box and Shy.HUD.InLayout(box) then return box end
	end
	return nil
end
-- How tall quests are drawn: as tall as your list is now. With no quests, or a folded list, the height planned for it.
-- A layout with less room draws less.
local function QuestTall()
	local box = QuestBox()
	if box and not box.folded and box:IsVisible() then
		local tall = box:GetHeight() * box:GetScale()
		if not issecretvalue(tall) and tall >= ns.Parts.OBJECTIVES then return tall end
	end
	return Console.QUESTS
end

-- added: the bars to mark as added by your keys (P.Gained), or nil.
function P.Blocks.Plan(g, now, c, out, added)
	out = out or BLOCKS.scratch
	out.n = 0
	local role = g.role
	local reveal, fights = role and role.reveal, role and role.combat
	local w, x = g.width / 2, g.x or 0
	for _, bar in ipairs(g.stacked) do
		local y, lines = g.rows[bar], bar == "main" and g.columns and Console.BUTTONS / g.columns or 1
		local block = Block(out, "bars", x - w, y, x + w, y + lines * (g.button + g.gap))
		block.apart, block.outline = true, reveal and bar ~= "main" or nil
		block.added = added and added[bar] or nil
	end
	for _, apart in pairs(g.aparts or {}) do
		if apart.on then
			local half = (apart.columns * g.pitch - g.gap) / 2
			local block = Block(out, "bars", apart.x - half, apart.y, apart.x + half, apart.y + apart.lines * g.pitch)
			block.apart, block.added = true, added and added[apart.bar] or nil
		end
	end
	local with = BLOCKS.with
	local threat = Shy.addons.Threat
	with.deck, with.arrange, with.quests = T.db.deck, T.db.arrange, QuestTall()
	with.threat = threat and threat.Piece and threat:Piece() or BLOCKS.THREAT
	local list = ns.Parts.List(g, now, c or nil, with)
	out.tight = ns.Parts.Tight(list)
	-- The sample threat meter isn't on your screen, so check again without it.
	if out.tight and with.threat == BLOCKS.THREAT then
		with.threat = nil
		out.tight = ns.Parts.Tight(ns.Parts.List(g, now, c or nil, with))
	end
	local party   -- the party's or raid's outline. Unit frames inside it belong to the group.
	for _, part in ipairs(list) do
		local kind, l, b, r, t = part.kind, part[1], part[2], part[3], part[4]
		if part.group then
			if kind == "party" or kind == "raid" then
				party = part
			elseif kind == "buffs" or kind == "debuffs" then
				Block(out, "buffs", l, b, r, t).faint = kind == "debuffs" or nil
			end
		elseif kind == "plate" or kind == "small" then
			local to = BLOCKS.COLOR[part.color] or "you"
			local mate = party and l >= party[1] - 1 and r <= party[3] + 1 and b >= party[2] - 1 and t <= party[4] + 1
			local block = Block(out, mate and "group" or to, l, b, r, t)
			block.small, block.faint = kind == "small" or nil, not mate and part.faint or nil
		elseif kind == "meter" then
			Block(out, "meter", l, b, r, t).outline = fights or nil
		elseif kind == "rack" then
			local block = Block(out, "sides", l, b, r, t)
			block.outline = reveal or nil
			block.added = added and added[l + r < 0 and "left" or "right"] or nil
		elseif kind == "xp" then
			Block(out, "xp", l, b, r, t).share = part.share
		elseif BLOCKS.TO[kind] then
			Block(out, BLOCKS.TO[kind], l, b, r, t)
		end
	end
	local box = c and c.rects and c.rects.box
	if box then Block(out, "cooldowns", box[1], box[2], box[3], box[4]) end
	return out, now.screen, now.height
end

-- Returns Parts.Tight's answer for a layout with the bars it comes with, at your current size. Cached until something
-- the plan depends on changes.
local tight = { of = {} }
function P.Tight(style)
	local from, size = P.From(), ns.Layout.Size()
	if tight.from ~= from or tight.size ~= size then
		tight.from, tight.size, tight.planner = from, size, nil
		wipe(tight.of)
	end
	if tight.of[style] == nil then
		tight.planner = tight.planner or ns.Layout.Planner(size)
		local g, now = tight.planner(style, P.Worn(style))
		tight.of[style] = P.Blocks.Plan(g, now, ns.Layout.Cockpit(now)).tight or false
	end
	return tight.of[style] or nil
end

function P.Blocks.Planned(size, style, bars)
	local g, now = ns.Layout.Plan(size, true, style, bars or "all")
	return P.Blocks.Plan(g, now, ns.Layout.Cockpit(now))
end

-- Leaves out our windows, pieces with no kind here (most are empty until something happens), and frames that are hidden,
-- off screen or have a secret position.
function P.Blocks.Live(out)
	out = out or {}
	out.n = 0
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local half, seen = wide / 2, BLOCKS.seen
	wipe(seen)
	local function Put(kind, l, b, r, t)
		if r <= 0 or l >= wide or t <= 0 or b >= tall or r - l < 1 or t - b < 1 then return end
		if r - l >= wide * BLOCKS.WHOLE and t - b >= tall * BLOCKS.WHOLE then return end
		return Block(out, kind, l - half, b, r - half, t)
	end
	local function Frame(kind, frame)
		if not frame or seen[frame] then return end
		seen[frame] = true
		local left, bottom, right, top = UI.ScreenRect(frame)
		if not left then return end
		return Put(kind, left, bottom, right, top)
	end
	-- With ShySkin's minimap, use its panel instead of the game's frame.
	local skin = Shy.addons.Skin
	if skin and skin.MinimapPanel then
		local l, b, r, t = skin:MinimapPanel()
		if l and not (issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t)) then
			seen[MinimapCluster] = true
			Put("map", l, b, r, t)
		end
	end
	Frame("map", MinimapCluster)
	for _, def in ipairs(BLOCKS.GAME) do
		local block = Frame(def[1], _G[def[2]])
		if block then block.small, block.faint = def.small, def.faint end
	end
	Shy.HUD.Each(function(box)
		local kind = BLOCKS.BOX[box.id] or box.bars and "bars"
		if box.window or not kind then return end
		local block = Frame(kind, box.foreign or box)
		if block then block.small, block.faint = BLOCKS.LESSER[box.id], BLOCKS.PALE[box.id] end
	end)
	return out, wide, tall
end

-- P.Blocks.Game draws one of the game's Edit Mode presets, or a layout from C_EditMode (Layout.Before), with our pieces
-- where they'd go on it. The game's pieces go where the layout anchors them, in the size it gives them or else the one
-- they have now. `bars` are the ones you have on (a P.Steps table), or nil for all. Returns nil if the preset can't
-- be read or none of its frames can be placed.
local function Corner(l, b, r, t, point)
	local x = point:find("LEFT") and l or point:find("RIGHT") and r or (l + r) / 2
	local y = point:find("BOTTOM") and b or point:find("TOP") and t or (b + t) / 2
	return x, y
end

-- Returns Rect(frame, 0) for a layout: left, bottom, right, top of a game frame on it, from the screen's bottom left, or
-- nil. One layout at a time. chat: the layout chat is read from, `layout` without it.
local function Reader(layout, chat)
	local L, rects = ns.Layout, wipe(BLOCKS.rects)
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local function Keep(frame, l, b, r, t)
		rects[frame] = { l, b, r, t }
		return l, b, r, t
	end
	local Rect
	function Rect(frame, depth)
		if frame == UIParent then return 0, 0, wide, tall end
		if not frame then return nil end
		local known = rects[frame]
		if known then return known[1], known[2], known[3], known[4] end
		if known == false then return nil end
		rects[frame] = false
		local a, entry = L.ShippedAt(frame == ChatFrame1 and chat or layout, frame)
		if not a or depth > BLOCKS.DEEP then
			-- The preset doesn't place this frame, so use where it is now.
			local l, b, r, t = UI.ScreenRect(frame)
			if not l then return nil end
			return Keep(frame, l, b, r, t)
		end
		-- Without a size from the preset, the frame's size and the offsets are in the frame's scale.
		local w, h = L.ShippedSize(entry)
		local s = 1
		if not w then
			w, h, s = frame:GetWidth(), frame:GetHeight(), frame:GetEffectiveScale()
			if issecretvalue(w) or issecretvalue(h) or issecretvalue(s) or not (w and h and s) then return nil end
			s = s / UIParent:GetEffectiveScale()
			w, h = w * s, h * s
		end
		if w < 1 or h < 1 then return nil end
		local rl, rb, rr, rt = Rect(a.relativeTo and _G[a.relativeTo] or UIParent, depth + 1)
		if not rl then return nil end
		local ax, ay = Corner(rl, rb, rr, rt, a.relativePoint or a.point)
		local px, py = Corner(0, 0, w, h, a.point)
		local l, b = ax + (a.offsetX or 0) * s - px, ay + (a.offsetY or 0) * s - py
		return Keep(frame, l, b, l + w, b + h)
	end
	return Rect
end

-- The bottom row: the strip under it, the main bar, the menu and bags, the experience bars, the gryphons, and the action
-- bars above. Rect: from Reader. Put(kind, l, b, r, t) adds a block. On(def): whether you have a bar on.
local function Foot(layout, Rect, Put, On)
	local L = ns.Layout
	local l, b, r, t = Rect(_G[BLOCKS.BASE], 0)
	local art = UI.LookGameArt()
	local menu, bags = { "menu", Rect(MicroMenuContainer, 0) }, { "bags", Rect(BagsBar, 0) }
	local gone = Shy.addons.Bags ~= nil and Shy.addons.Bags.owns.bagbar == true
	-- The strip continues under the menu and bags if they're in one row with the bar.
	local right, strip = r, nil
	if l then
		for _, at in ipairs({ menu, bags }) do
			if at[2] and at[2] >= r - 1 and at[2] - right <= ns.Housing.JOIN and at[3] < t and at[5] > b then right = at[4] end
		end
		strip = not L.BarArtHidden(layout) and Put("strip", l, 0, right, t) or nil
	end
	for _, at in ipairs({ menu, bags }) do
		if at[2] and not (gone and at == bags) then
			local block = Put(at[1], at[2], at[3], at[4], at[5])
			if block then block.game = art or nil end
		end
	end
	if not l then return end
	local main = Put("bars", l, b, r, t)
	if main then main.apart = true end
	local gap = BOTTOM_ACTION_BARS_SPACER_Y
	local y = t + gap
	-- Up to two bars: the one the game thinks matters most, usually experience, goes on top. Their frames can be hidden
	-- on the layout you're on, so ask the game which ones you have.
	local first, count = true, 0
	for _, bar in pairs(StatusTrackingBarInfo.BarsEnum) do
		if StatusTrackingBarManager:CanShowBar(bar) then count = count + 1 end
	end
	for _, frame in ipairs({ count > 1 and SecondaryStatusTrackingBarContainer or false, count > 0 and MainStatusTrackingBarContainer or false }) do
		local a, entry
		if frame then a, entry = L.ShippedAt(layout, frame) end
		if entry then
			local w, h = L.ShippedSize(entry)
			local x = l + (a.bottomBarOffsetX or 0)
			if not first then y = y - gap + PRIMARY_AND_SECONDARY_STATUS_TRACKING_BAR_SPACER_Y end
			first = false
			local block = Put("xp", x, y, x + w, y + h)
			if block then block.share = ns.Parts.XP_FILL end
			if strip then strip[4] = y + h end
			y = y + h + gap
		end
	end
	if strip and not L.CapsHidden(layout) then
		local cap = Console.GRYPHON
		for _, side in ipairs({ "left", "right" }) do
			local x = side == "left" and l + cap.toes - cap.w or right - cap.toes
			local block = Put("cap", x, b - BLOCKS.CAP_LOW, x + cap.w, b - BLOCKS.CAP_LOW + cap.h)
			if block then block.side = side end
		end
	end
	-- ShyBars keeps room for the tracking bars even while you have none.
	local bars = Shy.addons.Bars
	local room = bars and bars.StackRoom and bars:StackRoom()
	if room then y = max(y, t + gap + room) end
	for _, def in ipairs(BLOCKS.STACK) do
		local a, entry
		if On(def) then a, entry = L.ShippedAt(layout, _G[def[1]]) end
		local w, h
		if entry then w, h = L.ShippedSize(entry) end
		if w then
			local x = l + (a.bottomBarOffsetX or 0)
			local row = Put("bars", x, y, x + w, y + h)
			if row then row.apart = true end
			if not a.bottomBarExcludeFromStackIncrement then y = y + h + gap end
		end
	end
end

-- Returns left, bottom, right, top of ShySkin's minimap panel on a layout, then true. Without ShySkin, those of the
-- game's frame, then false. cl to ct: the frame's rect on that layout. The panel is anchored to its top right corner.
local function MapAt(cl, cb, cr, ct)
	if not cl then return nil end
	local skin = Shy.addons.Skin
	local l, b, r, t, turned
	if skin and skin.MinimapPanel then l, b, r, t, turned = skin:MinimapPanel() end
	local _, _, nr, nt = UI.ScreenRect(MinimapCluster)
	if not (l and nr) then return cl, cb, cr, ct, false end
	-- The panel stays at least this far inside the screen.
	local edge = Console.CORNER
	local right = min(cr - (nr - r), UIParent:GetWidth() - edge)
	local top = min(ct - (turned and (ns.Layout.mapPastTop or 0) or nt - t), UIParent:GetHeight() - edge)
	-- Your map can be smaller now, but a picked layout starts with it as wide as the column. The map is square, under a
	-- header that keeps its height.
	local wide, fold = Shy.HUD.COLUMN, ns.Layout.Meta.Fold()
	local tall = fold and fold:MapShut() and t - b or t - b + wide - (r - l)
	return right - wide, top - tall, right, top, true
end

-- Returns the right and top of the quests: under the map, or left of side bars that are in the way. Has to match where
-- ShyQuest places them (QuestHome). map: MapAt's rect. sides: the side bars' rects.
local function QuestsAt(map, sides, wide)
	local seam = Console.SEAM
	local right, foot = map[3], map[2] - Shy.HUD.Stacked(Shy.HUD.Adopted(MinimapCluster), "BOTTOM")
	local reach = T:Reach() or 0
	local left, high
	for _, at in ipairs(sides) do
		if at[2] < foot - seam and at[1] - reach < right and at[3] > right - wide then
			left, high = min(left or at[1], at[1]), max(high or at[4], at[4])
		end
	end
	if not left then return right, foot - seam end
	return left - reach - seam, min(high + reach, foot)
end

-- A side bar's rect with the scale the game gives it to fit between the minimap and the menu
-- (EditModeManagerFrame:UpdateRightActionBarPositions). It is anchored to the middle of the screen's right edge, and its
-- offset is scaled too. map: the bottom edge of the minimap.
local FIT = { map = 10, menu = 24 }
local function Fit(layout, frame, l, b, r, t, map)
	local _, entry = ns.Layout.ShippedAt(layout, frame)
	local bags = _G.MicroButtonAndBagsBar
	local menu = bags and select(4, UI.ScreenRect(bags, true))
	if not (entry and entry.isInDefaultPosition and map and menu) then return { l, b, r, t } end
	local k = min(1, (map - FIT.map - menu - FIT.menu) / (t - b))
	if k <= 0 then return { l, b, r, t } end
	local wide, middle = UIParent:GetWidth(), UIParent:GetHeight() / 2
	return { wide + (l - wide) * k, middle + (b - middle) * k, wide + (r - wide) * k, middle + (t - middle) * k }
end

function P.Blocks.Game(preset, bars, out)
	local L = ns.Layout
	local layout = type(preset) == "table" and preset or L.Shipped(preset)
	if not layout then return nil end
	out = out or {}
	out.n = 0
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local half = wide / 2
	-- The copy of Classic that Layout.PlateUp makes, for our cooldown manager, has Modern's chat.
	local modern = preset == Enum.EditModePresetLayouts.Classic and L.Shipped(Enum.EditModePresetLayouts.Modern) or nil
	local Rect = Reader(layout, L.Plated() and modern or nil)
	local function Put(kind, l, b, r, t)
		if not l or r <= 0 or l >= wide or t <= 0 or b >= tall then return nil end
		return Block(out, kind, l - half, b, r - half, t)
	end
	local function On(def) return _G[def[1]] ~= nil and (bars == nil or bars[def[2]] == true) end
	Foot(layout, Rect, Put, On)

	local cl, cb, cr, ct = Rect(MinimapCluster, 0)
	local ml, mb, mr, mt, ours = MapAt(cl, cb, cr, ct)

	-- The side bars. ShyBars lowers its copy if the minimap covers their top.
	local sides, over = {}, 0
	local copy = Shy.addons.Bars
	for _, def in ipairs(BLOCKS.SIDES) do
		if On(def) then
			local l, b, r, t = Rect(_G[def[1]], 0)
			if l then
				local at = Fit(layout, _G[def[1]], l - over, b, r - over, t, mb or cb)
				local down = ml and copy and copy.SideDrop and copy:SideDrop(at[1], at[2], at[3], at[4], ml, mb, mr) or 0
				at[2], at[4] = at[2] - down, at[4] - down
				Put("sides", at[1], at[2], at[3], at[4])
				over = over + (r - l) + BLOCKS.SIDE_GAP - RIGHT_ACTION_BAR_DEFAULT_PADDING_X
				sides[#sides + 1] = at
			end
		end
	end

	-- You, your target and your group
	local frames = Shy.addons.Frames
	local places = frames and frames.GamePlaces and frames:GamePlaces(layout)
	if places then
		for _, def in ipairs(BLOCKS.UNITS) do
			local at = places[def[1]]
			local block = at and Put(def[2], at[1], at[2], at[3], at[4])
			if block then block.small = def.small end
		end
	else
		for _, def in ipairs(BLOCKS.PLAIN) do
			local l, b, r, t = Rect(_G[def[2]], 0)
			local inset = def.inset
			if l then Put(def[1], l + inset[1], b + inset[2], r - inset[3], t - inset[4]) end
		end
	end

	-- The map, and the buffs beside it
	local map = Put("map", ml, mb, mr, mt)
	if map then map.game = not ours or nil end
	-- The written places of the pieces the game doesn't place. x is from the middle of the screen.
	local set = ns.Places.Set(ns.Places.GAME, nil, wide, tall, true)
	local shelf = Shy.HUD.Find("shybuffs-shelf")
	if shelf and Shy.HUD.InLayout(shelf) then
		for key, id in pairs(BLOCKS.AURAS) do
			local box, at = Shy.HUD.Find(id), set[key]
			if box and Shy.HUD.InLayout(box) then
				local k = box:GetScale()
				local right = at[3] + half
				local row = Put("buffs", right - min(at.w, box:GetWidth() * k), at[4] - min(at.h, box:GetHeight() * k), right, at[4])
				if row then row.faint = key == "debuffs" or nil end
			end
		end
	else
		Put("buffs", Rect(BuffFrame, 0))
	end

	-- Chat, the meters and the quests. The quests end above the meters.
	local chat = { Rect(ChatFrame1, 0) }
	Put("chat", chat[1], chat[2], chat[3], chat[4])
	local list = QuestBox()
	local ql, _, qr, qt = Rect(ObjectiveTrackerFrame, 0)
	local mine = list ~= nil and ml ~= nil
	if mine then
		local w = list:GetWidth() * list:GetScale()
		-- On one of our layouts the list has that layout's width, which isn't the width it gets here.
		if L.IsActive() and set.guide then w = set.guide[3] - set.guide[1] end
		qr, qt = QuestsAt({ ml, mb, mr, mt }, sides, w)
		ql = qr - w
	end
	if C_CVar.GetCVarBool("damageMeterEnabled") then
		local at = set.meter
		if ns.Meter.Ours() then
			Put("meter", at[1] + half, at[2], at[3] + half, at[4])
		else
			Put("meter", Rect(rawget(_G, "DamageMeter"), 0))
		end
	end
	local Meter = Enum.EditModeDamageMeterSetting
	local threat = ns.Parts.ThreatPiece(L.SavedSize(layout, Enum.EditModeSystem.DamageMeter, Meter.BarHeight),
		L.SavedSize(layout, Enum.EditModeSystem.DamageMeter, Meter.Padding))
	if threat then
		local at = set.threat
		-- By its bottom, as the real one (SPOTS in Arrange.lua).
		Put("threat", at[1] + half, at[2], at[3] + half, at[2] + (threat.head + min(threat.rows, at.rows) * threat.row) * threat.scale)
	end
	if ql then
		local quests = Put("quests", ql, qt - min(QuestTall(), set.guide.h), qr, qt)
		if quests then quests.game = not mine or nil end
	end
	if out.n == 0 then return nil end
	return out, wide, tall
end

local function Stage(parent, width, opts)
	opts = opts or {}
	local focus = opts.focus == "vessel"
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local mid = sw / 2
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, focus and (opts.height or 190) or floor(width * P.BAND_SHAPE + 0.5))
	holder:SetClipsChildren(true)
	-- On a card (opts.bare) the card's border frames it.
	if not opts.bare then UI.Skin(holder, FIELD, C.rowEdge) end
	local ground, edge = holder:CreateTexture(nil, "BACKGROUND", nil, 1), opts.bare and 0 or 1
	ground:SetPoint("TOPLEFT", edge, -edge)
	ground:SetPoint("BOTTOMRIGHT", -edge, edge)
	UI.Paint(ground, BACKDROP)
	local stage = CreateFrame("Frame", nil, holder)
	stage:SetSize(sw, sh)
	stage:SetScale(width / sw)
	stage:SetPoint("BOTTOMLEFT")

	local S = { holder = holder, stage = stage, focus = focus, band = not focus, look = opts.look }
	local frames = {}
	local mini   -- S:Blocks' picture

	-- The look to draw frames in, or nil for the theme's.
	function S:Look()
		return self.look and self.look() or nil
	end

	-- Zooms so the cooldown manager fills the holder at its largest size setting, 1.35 times life size at most. Smaller
	-- settings then draw smaller. Returns the zoom.
	--   k       the cooldown manager's scale in this drawing
	--   fixed   use this zoom instead of working it out
	function S:Focus(l, b, r, t, k, fixed)
		local hw, hh = holder:GetWidth(), holder:GetHeight()
		local margin = min(12, hh / 10)
		local largest = 1.25 / (k or 1)
		local fit = fixed or min(1.35, (hw - 2 * margin) / max(1, (r - l) * largest), (hh - 2 * margin) / max(1, (t - b) * largest))
		local cx, cy = mid + (l + r) / 2, (b + t) / 2
		self.fit = fit
		stage:SetScale(fit)
		stage:ClearAllPoints()
		stage:SetPoint("BOTTOMLEFT", holder, "CENTER", -cx, -cy)
		return fit
	end

	local function Put(region, l, b, r, t)
		region:ClearAllPoints()
		region:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", mid + l, b)
		region:SetSize(max(1, r - l), max(1, t - b))
		region:Show()
	end

	-- Each frame is made once and keeps pools of textures, reset on every Draw.
	local function Piece(key, level, build)
		local f = frames[key]
		if not f then
			f = CreateFrame("Frame", nil, stage)
			f:SetFrameLevel(stage:GetFrameLevel() + level)
			f.pools = {}
			if build then build(f) end
			frames[key] = f
		end
		return f
	end

	local function Region(f, key, make)
		local pool = f.pools[key]
		if not pool then
			pool = { n = 0 }
			f.pools[key] = pool
		end
		pool.n = pool.n + 1
		local t = pool[pool.n]
		if not t then
			t = make()
			pool[pool.n] = t
		end
		return t
	end

	local function Flat(f, color, alpha, sub, l, b, r, t)
		local tex = Region(f, "flat" .. sub, function() return f:CreateTexture(nil, "ARTWORK", nil, sub) end)
		UI.Paint(tex, color, alpha)
		Put(tex, l, b, r, t)
	end
	--   slice   one margin for all sides, or { left, top, right, bottom }
	--   tile    repeat the art instead of stretching it
	local function Art(f, file, color, alpha, sub, l, b, r, t, slice, tile)
		local tex = Region(f, file .. sub .. (tile and "t" or ""), function()
			local made = f:CreateTexture(nil, "ARTWORK", nil, sub)
			if tile then
				made:SetTexture(file, "REPEAT", "REPEAT")
				made:SetHorizTile(true)
				made:SetVertTile(true)
			else
				made:SetTexture(file)
			end
			if type(slice) == "table" then
				made:SetTextureSliceMargins(slice[1], slice[2], slice[3], slice[4])
			elseif slice then
				made:SetTextureSliceMargins(slice, slice, slice, slice)
			end
			return made
		end)
		UI.Tint(tex, color, alpha)
		Put(tex, l, b, r, t)
		return tex
	end
	-- A framed ability icon. `texture` is a file or id.
	local function Picture(f, texture, l, b, size)
		local tex = Region(f, "picture", function() return f:CreateTexture(nil, "ARTWORK", nil, 0) end)
		tex:SetTexture(texture)
		tex:SetTexCoord(unpack(UI.ICON_TRIM))
		tex:SetVertexColor(1, 1, 1, 1)
		Put(tex, l, b, l + size, b + size)
		Art(f, Skin.FRAME, Theme.skin.metal, 1, 1, l, b, l + size, b + size, Skin.FRAME_SLICE)
	end

	local function Panel(key, level, opts, l, b, r, t, fill)
		local f = Piece(key, level, function(made) UI.Panel(made, opts) end)
		UI.SetFill(f, fill or ns.Graphite)
		UI.SetLook(f, S:Look())
		Put(f, l, b, r, t)
		f:SetAlpha(1)
		return f
	end

	local function Icon(f, l, b, size)
		Flat(f, GEM, 1, 0, l, b, l + size, b + size)
		Art(f, Skin.FRAME, Theme.skin.metal, 1, 1, l, b, l + size, b + size, Skin.FRAME_SLICE)
	end
	local function Bar(f, color, alpha, l, b, r, t, share)
		Flat(f, WELL, 1, 0, l, b, r, t)
		Art(f, Skin.HATCH, color, alpha, 1, l + 1, b + 1, l + 1 + (r - l - 2) * (share or 1), t - 1)
	end

	S.tools = { Put = Put, Piece = Piece, Flat = Flat, Art = Art, Panel = Panel, Icon = Icon, Bar = Bar, Picture = Picture }

	-- S:Shows says whether the stage already shows this, so it needn't be drawn again. S:Lay draws it.
	--   grow      the bars to draw: a table from P.Steps (compared by table), or "all"
	--   from      P.From()
	--   planner   Layout.Planner(size), so many drawings share one measurement of the screen
	--   added     bars to mark as added by your keys (P.Gained)
	local sign = {}
	function S:Shows(size, style, grow, from, added)
		return self.shows == true and sign[1] == size and sign[2] == style and sign[3] == grow and sign[4] == from
			and sign[5] == added
	end
	function S:Lay(size, style, grow, from, planner, added)
		if not focus and planner and (grow == "all" or type(grow) == "table") then
			local g, now = planner(style, grow ~= "all" and grow or nil)
			self:Blocks(P.Blocks.Plan(g, now, ns.Layout.Cockpit(now), nil, added))
		else
			self:Draw(size, style, grow)
		end
		sign[1], sign[2], sign[3], sign[4], sign[5] = size, style, grow, from, added
		self.shows = true
	end

	local function Clear()
		for _, f in pairs(frames) do
			f:Hide()
			for _, pool in pairs(f.pools) do
				for i = 1, #pool do pool[i]:Hide() end
				pool.n = 0
			end
		end
	end
	-- Draws a layout, or only its cooldown manager with opts.focus. Anything left nil is what you use now.
	--   key, style   the size and the layout
	--   grow         the bars to draw (Layout.Plan)
	--   vessel       the cooldown manager's scale and bar side
	function S:Draw(key, style, grow, vessel)
		local L = ns.Layout
		local g, now = L.Plan(key, true, style, grow)
		if vessel then now.vessel = vessel end
		if not focus then
			self:Blocks(P.Blocks.Plan(g, now, L.Cockpit(now)))
			return
		end
		Clear()
		-- Draw it with everything showing, also what you'd only see in combat.
		local all = P.Sampled(L.Shown(now, true))
		local function Show(plan, fixed)
			local l, b, r, t = ns.Vessel.DrawOn(self, plan, all)
			return self:Focus(l, b, r, t, plan.scale, fixed)
		end
		-- Draw it once to find the zoom, then plan it again for that zoom. The plan rounds sizes to whole
		-- pixels (now.ppu is pixels per unit), so the small drawing stays as sharp as the real thing.
		local fit = Show(L.Cockpit(all))
		local own = (now.ppu or 1) * fit * holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
		if math.abs(own - (now.ppu or 1)) > 0.001 then
			Clear()
			all.ppu = own
			Show(L.Cockpit(all), fit)
		end
	end

	-- Draws a list from P.Blocks of a screen `wide` by `tall` (UI.MiniScreen). A block's optional fields are the ones
	-- UI.MiniScreen takes, and `apart`: leave a pixel between it and the row above and below.
	function S:Blocks(list, wide, tall)
		Clear()
		self.shows, self.count = nil, list.n or #list
		if self.tight ~= list.tight then
			self.tight = list.tight
			if self.onTight then self.onTight() end
		end
		local w, h = holder:GetWidth(), holder:GetHeight()
		local k = min(w / wide, h / tall)
		local x, y = w / 2, (h - tall * k) / 2
		self.fit = k
		mini = mini or UI.MiniScreen(holder, function() return S:Look() end)
		mini:Begin(w, h)
		for i = 1, list.n or #list do
			local block = list[i]
			local gap = block.apart and 0.5 or 0
			mini:Put(block.kind, x + block[1] * k, y + block[2] * k + gap, x + block[3] * k, y + block[4] * k - gap, block)
		end
		mini:Done()
	end

	-- Resizes the picture of a layout. It has to be drawn again after.
	function S:Size(wide)
		if focus or holder:GetWidth() == wide then return end
		holder:SetSize(wide, floor(wide * P.BAND_SHAPE + 0.5))
		self.shows, self.count = nil, nil
	end

	return S
end

P.Stage = Stage

-- What P.OnNow and P.From worked out during a P.OnNowOnce call.
local onNow = { passes = 0 }

-- Returns a string that changes when drawings need redrawing: what Layout plans from (Layout.Signatures), the look and
-- the designs in use. `look` nil is the theme's. If Layout can't tell, it returns the time, so everything is redrawn.
function P.From(look)
	-- Layout.Signatures measures the whole screen, so do it once in each P.OnNowOnce call.
	local once = onNow.passes > 0 and onNow.frame == GetTime()
	local inputs = once and onNow.inputs or nil
	if inputs == nil then
		local ok, _, now = pcall(ns.Layout.Signatures)
		if not ok or now == nil then return tostring(GetTime()) end
		inputs = now
		if once then onNow.inputs = now end
	end
	-- The quests' height in steps, so a line more or less doesn't draw every card again.
	return tostring(inputs) .. "|" .. tostring(look or Shy.Theme.Look()) .. "|" .. Console.Designed() .. "|" .. floor(QuestTall() / 30)
end

-- Draws stages one per frame, so a page full of them doesn't freeze the game.
--   painter:Ask(stage, size, style, grow, from, added)   adds one to the queue (S:Lay), unless it already shows that
--   painter:Call(fn, arg)    adds one that draws itself: fn(arg)
--   painter:Forget()         empties the queue
--   painter:Turn(deadline)   draws until debugprofilestop() passes `deadline`, even while hidden. True once all are
--                            drawn.
function P.Painter(parent)
	local painter = CreateFrame("Frame", nil, parent)
	painter:Hide()
	local waiting, first, last = {}, 1, 0
	local planner, plannedSize, plannedFrom
	local function One()
		local job = waiting[first]
		if first <= last then
			first = first + 1
			local L = ns.Layout
			if job.call then
				job.call(job[1])
			else
				if L.Planner and (not planner or plannedSize ~= job[2] or plannedFrom ~= job[5]) then
					planner, plannedSize, plannedFrom = L.Planner(job[2]), job[2], job[5]
				end
				job[1]:Lay(job[2], job[3], job[4], job[5], planner, job[6])
			end
		end
		if first > last then
			planner = nil
			painter:Forget()
			return true
		end
		return false
	end
	painter:SetScript("OnUpdate", One)
	function painter:Turn(deadline)
		while first <= last do
			if debugprofilestop() > deadline then return false end
			One()
		end
		return true
	end
	function painter:Forget()
		first, last = 1, 0
		self:Hide()
	end
	local function Next()
		last = last + 1
		local job = waiting[last]
		if not job then
			job = {}
			waiting[last] = job
		end
		job.call = nil
		painter:Show()
		return job
	end
	function painter:Ask(st, size, style, grow, from, added)
		if st:Shows(size, style, grow, from, added) then return end
		local job = Next()
		job[1], job[2], job[3], job[4], job[5], job[6] = st, size, style, grow, from, added
	end
	function painter:Call(fn, arg)
		local job = Next()
		job.call, job[1] = fn, arg
	end
	return painter
end

P.BAND_SHAPE = 9 / 16     -- a picture's height for its width
P.DOT = "  \194\183  "    -- between facts on one line

-- Sizes for the gallery, on top of ShyCore's (UI.GALLERY).
--   BAR                     the scroll bar
--   DIM                    alpha of a card you can't pick
--   RING, GLYPH             the icon on a card without a picture
--   DROP, DROP_GLYPH        the remove button on your own versions
--   KEYS_RING, KEYS_GLYPH   the mark on layouts with every bar your keys need. KEYS_DIM is its alpha if not picked.
local GAL = setmetatable({ BAR = 14, DIM = 0.4,
	RING = 38, GLYPH = 20, DROP = 22, DROP_GLYPH = 12,
	KEYS_RING = 20, KEYS_GLYPH = 12, KEYS_DIM = 0.8 },
	{ __index = UI.GALLERY })

-- Cards (ShyCore's UI.GalleryCard). CardBase makes the button. Set card.picture, and card.stage if it has one, before
-- calling CardWords. CardSize's `extra` is more height for words on two lines.
local function Pictured(wide) return floor((wide - 2 * GAL.EDGE) * P.BAND_SHAPE + 0.5) end
local CardBase, CardWords, CardLit = UI.GalleryCard, UI.GalleryCardWords, UI.GalleryCardLit
local function CardSize(card, wide, extra)
	if card.stage then card.stage:Size(wide - 2 * GAL.EDGE) end
	UI.GalleryCardSize(card, wide, Pictured(wide), extra, card.stage ~= nil)
end

-- The first card: the layout you're on, by its name, with a picture of your screen. While you try another one it still
-- shows the one you had, and clicking it takes you back. `custom` is what your own version of a layout is called.
-- drop and dropped are for removing one of your versions.
P.YOURS = { id = "yours", title = "Your layout", group = "Yours", own = "One you made",
	drop = "Remove", dropLine = "Deletes your version of %s. The layout itself stays.", dropped = "Removed. Click to undo",
	custom = "Custom", back = "Click to go back",
	line = "What you have right now. It's safe while you try the others.",
	mineLine = "%s the way you left it. Click to bring it back.", said = "Your %s" }
-- Wraps a function that asks P.OnNow or P.From more than once, so each is worked out once in each call. Both read every
-- piece on the screen. An answer from an earlier frame is never used. fn must not move anything before it asks again.
function P.OnNowOnce(fn)
	local function Done(...)
		onNow.passes = onNow.passes - 1
		return ...
	end
	return function(...)
		if onNow.passes == 0 or onNow.frame ~= GetTime() then
			onNow.passes, onNow.frame, onNow.known, onNow.inputs = 0, GetTime(), false, nil
		end
		onNow.passes = onNow.passes + 1
		return Done(fn(...))
	end
end
-- Returns the layout you're on: { key = its version's key (Layout.YoursKey), title =, short =, own = you've changed it }.
-- While you try another one it's still the one you had. The table is reused.
function P.OnNow()
	local L, G = ns.Layout, P.GAME
	if (L.Previewing() or L.Wearing()) and onNow.title then return onNow end
	local once = onNow.passes > 0 and onNow.frame == GetTime()
	if once and onNow.known then return onNow end
	onNow.known = once
	onNow.key, onNow.own = L.YoursKey(L.Key()), L.Changed()
	onNow.title, onNow.short = nil, nil
	if L.IsActive() then
		onNow.title, onNow.short = P.STYLES[L.Style()], P.STYLE_SHORT[Console.Base(L.Style())]
	else
		for _, def in ipairs(G.presets) do
			if L.OnPreset(def.preset) then onNow.title, onNow.short = def.text, def.short end
		end
	end
	if not onNow.title then
		local _, named = L.Custom()
		onNow.title, onNow.short = named or P.YOURS.title, P.YOURS.own
	end
	if onNow.own then onNow.short = P.YOURS.custom end
	return onNow
end
-- The row for that first card, for P.Gallery's opts.keep. back(): whether clicking it takes you back now.
function P.NowRow(back)
	local Y = P.YOURS
	return { id = Y.id, live = true, line = Y.line,
		title = function() return P.OnNow().title end,
		short = function() return back() and Y.back or P.OnNow().short end,
		own = function() return P.OnNow().own and not back() end }
end
-- A row for each layout you could have your own version of, one of ours or the game's. Only the ones you have show, and
-- not the one that's on the first card. Adds them to `group` and returns them by id. row.key is for Layout.TryYours.
-- ours: true leaves out the game's layouts.
-- A version you remove stays on its card until you leave the page, so a click brings it back. `dropped` holds those.
local dropped = {}
function P.LetDropped() wipe(dropped) end
function P.YoursRows(group, ours)
	local L, Y = ns.Layout, P.YOURS
	local rows = {}
	local function Add(key, title, style, preset)
		local function Dropped() return dropped[key] ~= nil and L.Yours()[key] == nil end
		local function Kept() return L.Yours()[key] or dropped[key] end
		local row = { id = "own:" .. key, key = key, style = style, title = title, own = function() return true end,
			short = function() return Dropped() and Y.dropped or Y.custom end,
			line = Y.mineLine:format(title), said = Y.said:format(title),
			dropped = Dropped,
			drop = function() dropped[key] = L.DropYours(key) end,
			undrop = function()
				L.PutYours(key, dropped[key])
				dropped[key] = nil
			end,
			gone = function()
				local now = P.OnNow()
				return Kept() == nil or (now.key == key and now.own)
			end,
			stamp = function() return Kept() end,
			-- Older saves have no picture. They get the layout's default one.
			picture = function(bars, out)
				local kept = Kept()
				local shot = kept and kept.picture
				if shot then return shot.list, shot.wide, shot.tall end
				if preset then return P.Blocks.Game(preset, bars) end
				local g, now = L.Plan(L.Size(), true, style, bars or "all")
				return P.Blocks.Plan(g, now, L.Cockpit(now), {})
			end }
		group[#group + 1] = row
		rows[row.id] = row
	end
	for _, category in ipairs(P.STYLE_ROWS) do
		for _, style in ipairs(category[2]) do Add("console:" .. style, P.STYLES[style], style) end
	end
	if ours then return rows end
	for _, def in ipairs(P.GAME.presets) do Add("game:" .. (def.preset + 1), def.text, nil, def.preset) end
	return rows
end
P.GAME = { title = "Default", search = "game blizzard original standard",
	before = "Before " .. Shy.Brand.FAMILY, beforeShort = "How you had it",
	beforeLine = "Your screen the way it was before setup.",
	presets = {
		{ id = "game:modern", preset = Enum.EditModePresetLayouts.Modern, text = LAYOUT_STYLE_MODERN,
			short = "Frames by your bars", line = "The layout new characters start with. You and your target sit just above your bars." },
		{ id = "game:classic", preset = Enum.EditModePresetLayouts.Classic, text = LAYOUT_STYLE_CLASSIC,
			short = "Frames top left", line = "The same bars, with you and your target in the top left corner." },
	},
}

-- Cards for the game's layouts: the one you had before setup, Modern and Classic. Returns the group for P.Gallery's
-- opts.keep, and its rows by id. Clicking one tries it live (Layout.TryGame with row.preset, nil for the one you had
-- before).
function P.GameCards()
	local L, G = ns.Layout, P.GAME
	local function Back()
		return ns.char ~= nil and ns.char.previous ~= nil and (L.IsActive() or L.Started() or L.Previewing())
	end
	local group, games = { title = G.title }, {}
	local function Add(row)
		group[#group + 1] = row
		games[row.id] = row
	end
	-- The glyph is only used if P.Blocks.Game can't make a picture.
	for _, def in ipairs(G.presets) do
		Add({ id = def.id, title = def.text, glyph = "home", short = def.short, line = def.line, preset = def.preset, search = G.search,
			picture = function(bars, out) return P.Blocks.Game(def.preset, bars, out) end,
			here = function() return L.OnPreset(def.preset) and not L.Previewing() and not L.Changed() end })
	end
	Add({ id = "game:before", title = G.before, glyph = "home", short = G.beforeShort, line = G.beforeLine,
		picture = function(bars, out)
			local was = L.Before()
			if was then return P.Blocks.Game(was, bars, out) end
		end,
		gone = function() return not Back() end })
	return group, games
end

-- The first two groups of cards, for P.Gallery's opts.keep: yours (the layout you're on, then your versions of others),
-- and the game's. Also returns every row but the first by id, for P.WearRow. back(): whether clicking the first one
-- takes you back.
function P.FirstCards(back)
	local yours = { title = P.YOURS.group, P.NowRow(back) }
	local rows = P.YoursRows(yours)
	local classic, games = P.GameCards()
	for id, row in pairs(games) do rows[id] = row end
	return { yours, classic }, rows
end

-- The layout cards by category (P.STYLE_ROWS), with search and folding categories. The search also takes -word, a|b
-- and field:value (UI.GalleryQuery, P.Tags). Cards that don't fit your screen are dimmed and say why.
--   local g = P.Gallery(parent, width, height, opts)
--     opts.pick(id)       called when you click a card, or reach it with Up and Down in the search
--     opts.over(id)       called with the card under the mouse, or nil
--     opts.keep           groups of extra cards above the layouts: { { title =, row, row... }, ... }. A row has:
--         id, title, line   title can be a function. line is for the tooltip
--         short             the words under the title, or a function returning them
--         own               function: true draws `short` in the accent (your own version of a layout)
--         gone              function: true leaves the card out of the list
--         stamp             function returning what the picture was made from. It's drawn again when that changes
--         live = true       show your screen now as its picture (g:Live)
--         picture           function(bars, out) returning list, width, height like P.Blocks
--         glyph             an icon, for when there's no picture
--         search            more words the search finds it by
--         here              function: true when it's what you have already, so a click does nothing
--         drop, dropped, undrop   remove it, whether it's removed, and undo that. With them the card has a remove button
--                           under the mouse, and a click on a removed one undoes it
--     opts.look           the look to draw pictures in (P.Stage)
--     opts.tips = false   no tooltips
--     opts.head = false   no room for the search on top. You place g.search and g.count yourself.
--     opts.natural        be as tall as all the cards and don't scroll. `height` is ignored.
--     opts.perRow         the fewest cards in a row
--     opts.search, opts.none   the search box's placeholder, and what to say when nothing is found
--     opts.folds          the key to save folded categories under
--     opts.keys()         whether to mark layouts with every bar your keys need
--     opts.designs(id)    "newer" to offer a new design, "earlier" for a button to the design before, or nil (P.Offers)
--     opts.earlier(id)    called when you click that button
--     opts.differs(id)    what the new design changes, for the tooltip
--   g:Set(picked, used, custom)   highlights one card and badges one "In use", or "Custom" if you've changed it
--   g:Draw(size, bars, from, added)   what the pictures show (S:Lay). The picked card gets `bars`, the others the bars
--                         they come with.
--   g:Keys(), g:Designs(), g:Check()   ask opts.keys, opts.designs, or what fits and which rows are gone, again
--   g:Live(list, wide, tall)   the picture for `live` cards (P.Blocks.Live)
--   g:Fit(height)         sets the height
--   g:Type(text)          types into the search
--   g:List()              lists everything again, for when the screen size changed
--   g:Card(id)            returns a card, making it if needed
--   g:Again(id)           updates one card
--   g:Step(by)            picks the next or previous card
--   g:Across()            returns the cards per row and a card's width
--   g:Needs(n)            returns the height that shows n rows of cards
--   g.items               what's listed, in order: { head = category } or { id = }
--   g.search, g.count, g.none, g.list, g.painter
-- Cards are made when they come into view, or ahead of time while the /shy window has frames to spare (Shy.HubWarm).
function P.Gallery(parent, width, height, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height or 1)
	local keep = opts.keep or {}
	local cards, said, kept = {}, {}, {}
	local groups = {}                       -- { title = , all = every id, now = the ids listed, n = how many }
	local items, heads, entries = {}, {}, {}
	local rows, listed, strips, where = {}, {}, {}, {}
	local fits, why, inName = {}, {}, {}
	local gone = {}   -- the ids left out now (a row's `gone`)
	local function Tagged(id) return P.Tags and not kept[id] and P.Tags(id) or nil end
	local query = { names = P.TagNames(), tags = Tagged }
	local folds = UI.GalleryFolds(opts.folds or "screens")
	local picked, used, custom, typed, found, layouts = nil, nil, false, "", nil, 0
	local keyed = opts.keys ~= nil and opts.keys() and true or false
	local way   -- the picked way. `picked` is the layout it belongs to.
	local list, painter, drawn, live
	local headed, natural = opts.head ~= false, opts.natural and true or false
	local top = headed and GAL.SEARCH + GAL.UNDER or 0
	local across, room = width - (natural and 0 or GAL.BAR), max(1, (height or 0) - top)
	local columns, cardW, stamp = 0, 0, 0

	for _, own in ipairs(keep) do
		local group = { title = own.title, all = {}, now = {}, n = 0 }
		for _, row in ipairs(own) do
			kept[row.id] = row
			group.all[#group.all + 1] = row.id
			local named = type(row.title) == "function" and row.title or nil
			said[row.id] = { title = named and named() or row.title, named = named, short = row.short, tip = row.line }
		end
		groups[#groups + 1] = group
	end
	for _, row in ipairs(P.STYLE_ROWS) do
		local group = { title = row[1], all = {}, now = {}, n = 0, counted = true }
		for _, key in ipairs(row[2]) do
			if P.STYLES[key] and not said[key] then
				layouts = layouts + 1
				group.all[#group.all + 1] = key
				said[key] = { title = P.STYLES[key] }
			end
		end
		groups[#groups + 1] = group
	end
	-- The search index. Made the first time you type, and again when a design changes, since that changes the words.
	local index, indexed
	local function Index()
		if index and indexed == Console.Designed() then return index end
		index, indexed = Shy.Search.New(), Console.Designed()
		local function Add(id, short, line, facts, category, more)
			index:Add(id, { { said[id].title, 8 }, { type(short) == "string" and short or "", 4 }, { line or "", 2 },
				{ facts or "", 4 }, { category or "", 4 }, { more or "", 1 } })
		end
		for _, group in ipairs(groups) do
			for _, id in ipairs(group.all) do
				local row = kept[id]
				if row then
					Add(id, row.short, row.line, nil, group.title, row.search)
				else
					Add(id, P.STYLE_SHORT[id], STYLE_WORDS[id], table.concat(P.Facts(id), " "), group.title, P.STYLE_SEARCH[id])
				end
			end
		end
		return index
	end
	local function Tip(id)
		local say = said[id]
		if not kept[id] and (say.tip == nil or say.tipAt ~= Console.Designed()) then
			say.tip, say.keyTip, say.tipAt = (STYLE_WORDS[id] or "") .. "\n" .. table.concat(P.Facts(id), P.DOT), nil, Console.Designed()
		end
		if keyed and say.tip and not kept[id] and P.HoldsKeys(id) then
			say.keyTip = say.keyTip or (say.tip .. "\n" .. P.KEYS_READY)
			return say.keyTip
		end
		return say.tip
	end

	local function Tall(wide) return GAL.EDGE + Pictured(wide) + GAL.WORDS end

	-- The button that goes back to a layout's earlier design.
	local function Earlier(card)
		local back = CreateFrame("Button", nil, card)
		UI.GalleryRaise(card, back)
		back.badge = UI.Badge(back)
		back.badge:SetPoint("CENTER")
		local function Worded(hot)
			back.badge:Set({ text = P.DESIGN.earlier, color = hot and C.text or DIM })
			back:SetSize(back.badge:GetWidth(), back.badge:GetHeight())
		end
		Worded(false)
		back:SetPoint("BOTTOMRIGHT", card.picture, "BOTTOMRIGHT", -GAL.BADGE_IN, GAL.BADGE_IN)
		back:SetScript("OnEnter", function() Worded(true) end)
		back:SetScript("OnLeave", function() Worded(false) end)
		back:SetScript("OnClick", function()
			if InCombatLockdown() then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			opts.earlier(card.id)
		end)
		back:Hide()
		card.earlier = back
	end

	local function Paint(card)
		local id = card.id
		local say, fit, lit = said[id], fits[id] ~= false, picked == id
		local short = say.short
		if type(short) == "function" then short = short() end
		if short == nil and not kept[id] then short = P.STYLE_SHORT[id] end
		local own = kept[id] and kept[id].own and kept[id].own()
		if say.named then
			local title = say.named()
			if title ~= say.title then say.title, index = title, nil end
		end
		card.marks:Set(say.title, typed ~= "" and Index():Ranges(id, 1, inName, true) or nil)
		local cramped = fit and card.stage ~= nil and card.stage.tight ~= nil
		local offer = fit and not kept[id] and opts.designs and opts.designs(id) or nil
		local newer = offer == "newer" and not cramped
		card.offer = offer
		card.short:SetText(cramped and P.TIGHT.short or newer and P.DESIGN.new or fit and (short or "") or (why[id] or ""))
		UI.Ink(card.short, cramped and C.alert or (newer or own) and ACCENT or DIM)
		if offer == "earlier" and not card.earlier and opts.earlier then Earlier(card) end
		if card.earlier then card.earlier:SetShown(offer == "earlier") end
		local dropped = kept[id] and kept[id].dropped and kept[id].dropped()
		card.picture:SetAlpha(fit and not dropped and 1 or GAL.DIM)
		card.name:SetAlpha(fit and not dropped and 1 or GAL.DIM)
		card.fit, card.lit = fit, lit
		CardLit(card, lit, card.over and fit)
		if card.glyph then UI.Tint(card.glyph, lit and ACCENT or DIM) end
		if card.keys then
			local holds = keyed and P.HoldsKeys(id)
			card.keys:SetShown(holds)
			if holds then UI.Tint(card.keys.glyph, lit and ACCENT or C.text, lit and 1 or GAL.KEYS_DIM) end
		end
		local badge = used == id
		card.used:SetShown(badge)
		if badge then card.used:Set({ text = custom and "Custom" or "In use", color = custom and C.alert or C.good }) end
	end

	-- Gives one of your own versions a remove button, shown while the mouse is on the card. The one you're trying has none.
	local function Droppable(card, row)
		local cross = UI.Close(card, GAL.DROP, GAL.DROP_GLYPH, function()
			if InCombatLockdown() then return end
			row.drop()
			Paint(card)
			card:Over()
		end)
		cross:SetPoint("TOPRIGHT", card.picture, "TOPRIGHT", -GAL.BADGE_IN, -GAL.BADGE_IN)
		UI.GalleryRaise(card, cross)
		cross:Hide()
		card.drop = cross
		function card:Over()
			local over = self.over or cross:IsMouseOver()
			cross:SetShown(over and not self.lit and not row.dropped() and not InCombatLockdown())
		end
		cross:HookScript("OnEnter", function() UI.Tip(cross, P.YOURS.drop, P.YOURS.dropLine:format(row.title)) end)
		cross:HookScript("OnLeave", function()
			UI.TipHide(cross)
			card:Over()
		end)
	end

	-- An icon in place of a picture.
	local function Glyphed(card, well)
		local ring = well:CreateTexture(nil, "ARTWORK")
		UI.Mipped(ring, Shy.MEDIA .. "Dial")
		ring:SetSize(GAL.RING, GAL.RING)
		ring:SetPoint("CENTER")
		UI.Tint(ring, Theme.skin.metal)
		card.glyph = well:CreateTexture(nil, "ARTWORK", nil, 1)
		card.glyph:SetSize(GAL.GLYPH, GAL.GLYPH)
		card.glyph:SetPoint("CENTER", ring, "CENTER")
		UI.GlyphArt(card.glyph, kept[card.id].glyph)
		UI.Concentric(ring, card.glyph)
	end

	-- Draws the picture of an extra card (row.picture). If there's nothing to draw, the card gets its icon.
	local function OwnNow(card)
		local own = card.ownFor
		own.wide, own.bars, own.from, own.stamp = card.wide, own.askBars, own.askFrom, own.askStamp
		local blocks, wide, tall = card.own(own.bars, card.blocks)
		if blocks then
			card.blocks = blocks
			card.stage:Blocks(blocks, wide, tall)
		elseif not card.blocks and not card.glyph then
			Glyphed(card, card.picture)
			Paint(card)
		end
	end
	-- Asks for that picture if what it's drawn from has changed.
	local function Own(card)
		local own = card.ownFor
		local stamp = kept[card.id].stamp and kept[card.id].stamp() or nil
		if own.wide == card.wide and own.bars == drawn.bars and own.from == drawn.from and own.stamp == stamp then return end
		if own.stamp ~= stamp then card.blocks = nil end
		own.askBars, own.askFrom, own.askStamp = drawn.bars, drawn.from, stamp
		painter:Call(OwnNow, card)
	end

	local function Size(card)
		if card.wide == cardW then return end
		card.wide = cardW
		CardSize(card, cardW)
		if card.live and live then card.stage:Blocks(live, live.wide, live.tall) end
	end

	local function Card(id)
		local card = cards[id]
		if card then return card end
		local row = kept[id]
		card = CardBase(f)
		card:Hide()
		card.id = id
		local own = row and row.picture or nil
		if row and not row.live and not own then
			local well = CreateFrame("Frame", nil, card)
			local ground = well:CreateTexture(nil, "BACKGROUND", nil, 1)
			ground:SetAllPoints()
			UI.Paint(ground, BACKDROP)
			Glyphed(card, well)
			card.picture = well
		else
			card.stage = Stage(card, max(1, cardW - 2 * GAL.EDGE), { look = opts.look, bare = true })
			card.picture, card.live, card.own, card.ownFor = card.stage.holder, row and row.live or nil, own, own and {} or nil
			card.stage.onTight = function() Paint(card) end
		end
		CardWords(card)
		-- The mark for layouts with every bar your keys need.
		if not row then
			local mark = CreateFrame("Frame", nil, card)
			mark:SetSize(GAL.KEYS_RING, GAL.KEYS_RING)
			mark:SetPoint("TOPLEFT", card.picture, "TOPLEFT", GAL.BADGE_IN, -GAL.BADGE_IN)
			UI.GalleryRaise(card, mark)
			local ring = mark:CreateTexture(nil, "ARTWORK")
			UI.Mipped(ring, Shy.MEDIA .. "Dial")
			ring:SetAllPoints()
			UI.Tint(ring, Theme.skin.metal)
			mark.glyph = mark:CreateTexture(nil, "ARTWORK", nil, 1)
			UI.GlyphArt(mark.glyph, "action")
			mark.glyph:SetSize(GAL.KEYS_GLYPH, GAL.KEYS_GLYPH)
			mark.glyph:SetPoint("CENTER")
			UI.Concentric(ring, mark.glyph)
			mark:Hide()
			card.keys = mark
		end
		card.marks = UI.Marks(card.name)
		if row and row.drop then Droppable(card, row) end
		card:SetScript("OnEnter", function(self)
			self.over = true
			if self.Over then self:Over() end
			if self.fit then UI.GalleryCardEdge(self, true) end
			if opts.tips ~= false then
				local tip = not self.fit and why[id] or Tip(id)
				if self.fit and tip and self.stage and self.stage.tight then tip = P.TIGHT[self.stage.tight] .. "\n" .. tip end
				if self.fit and tip and self.offer == "newer" and opts.differs then tip = P.DESIGN.tip:format(opts.differs(id)) .. "\n" .. tip end
				if tip and tip ~= "" then UI.Tip(self, said[id].title, tip) end
			end
			if opts.over then opts.over(id) end
		end)
		card:SetScript("OnLeave", function(self)
			self.over = false
			if self.Over then self:Over() end
			UI.GalleryCardEdge(self, self.lit)
			if opts.tips ~= false then UI.TipHide(self) end
			if opts.over then opts.over(nil) end
		end)
		card:SetScript("OnClick", function(self)
			if not self.fit or InCombatLockdown() then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			if row and row.dropped and row.dropped() then
				row.undrop()
				Paint(self)
				return self:Over()
			end
			-- Keep the map in the corner you have it in, if this layout can do that.
			if opts.pick then opts.pick(not kept[id] and way and ns.Console.Matched(id, way) or id) end
		end)
		cards[id] = card
		Size(card)
		Paint(card)
		return card
	end

	-- Fills `out` with rows of `n` cards and returns how many there are (UI.GalleryFlow). A row is
	-- { n = cards, ids =, cols =, hn = captions, heads = { { title, col, span } } }.
	local function Flow(n, out) return UI.GalleryFlow(groups, n, out, folds) end

	-- Works out how many cards fit in a row and how wide they are.
	local function Columns()
		columns = max(opts.perRow or across < GAL.NARROW and GAL.PER_ROW_NARROW or GAL.PER_ROW, floor((across + GAL.GAP) / (GAL.CARD_WIDE + GAL.GAP)))
		cardW = floor((across - (columns - 1) * GAL.GAP) / columns)
	end

	-- Draws the pictures of the cards in view.
	painter = P.Painter(f)
	local function Pictures()
		if not drawn then return end
		painter:Forget()
		for _, strip in ipairs(list.shown) do
			if strip.cards and strip:IsShown() then
				for i = 1, strip.n do
					local card = strip.cards[i]
					if card.own then
						Own(card)
					elseif card.stage and not card.live then
						-- Draw the way you'd get if you clicked it: with the map low if it's low now.
						local style = way and ns.Console.Matched(card.id, way) or card.id
						local mine = card.id == picked
						painter:Ask(card.stage, drawn.size, style, mine and drawn.bars or P.Shown(style, drawn.used), drawn.from,
							mine and drawn.added or nil)
					end
				end
			end
		end
	end

	-- The list's draw function (UI.List): returns a row's frame, and whether anything new had to be made. If `may` is
	-- false and cards are missing, it returns nil and the list asks again later. `holding` stops it making cards while
	-- the gallery itself is being made.
	local holding = true
	local function Strip(row, may)
		local strip = strips[row.i]
		if strip and strip.laid == row.stamp then return strip end
		local made = false
		for i = 1, row.n do
			if not cards[row.ids[i]] then
				if holding or not may then return nil end
				made = true
			end
		end
		if not strip then
			strip = CreateFrame("Frame", nil, list.view)
			strip.heads, strip.cards, strip.n = {}, {}, 0
			strips[row.i] = strip
			made = true
		end
		local step = cardW + GAL.GAP
		strip:SetSize(across, row.h)
		UI.GalleryCaptions(strip, row, step, folds, Tall(cardW))
		for i = 1, row.n do
			local fresh = cards[row.ids[i]] == nil
			local card = Card(row.ids[i])
			if not fresh then
				Size(card)
				Paint(card)
			end
			UI.GalleryCardTo(card, strip)
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", row.cols[i] * step, -UI.GalleryCardsAt(row))
			card:Show()
			strip.cards[i] = card
		end
		for i = row.n + 1, #strip.cards do strip.cards[i] = nil end
		strip.n, strip.laid = row.n, row.stamp
		UI.GalleryFade(folds, row, strip)
		return strip, made
	end

	-- UI.List leaves room for a scroll bar. Without one, make up for that.
	local listW = width + (natural and GAL.BAR or 0)
	list = UI.List(f, listW, room, {
		draw = P.OnNowOnce(Strip),
		onPlace = Pictures,
		lead = UI.FoldHang(),   -- room for the fold arrows, left of the cards
	})
	list.scroll:SetPoint("TOPLEFT", 0, -top)
	-- The page around it scrolls instead.
	if natural then list.scroll:EnableMouseWheel(false) end

	local Say = UI.GalleryNone(f, opts.none or "No layout has all of that.", list.scroll)
	f.none:SetPoint("TOP", list.scroll, "TOP", -GAL.BAR / 2, -UI.GALLERY.NONE)
	f.count = UI.Text(f, "", UI.TYPE.note, false, DIM)
	f.count:Hide()

	-- Works out which cards can be picked, and updates the ones that changed.
	local function Fits()
		local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
		for id in pairs(said) do
			local ok, reason
			if kept[id] then
				ok = true
			else
				ok, reason = Console.Fits(id, wide, tall, id == ns.char.style, ns.Layout.Designs.Ruled(id))
				ok = ok and true or false
			end
			if fits[id] ~= ok or why[id] ~= reason then
				fits[id], why[id] = ok, reason
				if cards[id] then Paint(cards[id]) end
			end
		end
	end

	-- Lists every card, or the ones the search found.
	local function List()
		local n, at = 0, 0
		for _, group in ipairs(groups) do
			group.n = 0
			local shut = folds:Folded(group.title)
			for _, id in ipairs(group.all) do
				if (not found or found[id]) and not gone[id] then
					if group.n == 0 and group.title then
						heads[group.title] = heads[group.title] or { head = group.title }
						at = at + 1
						items[at] = heads[group.title]
					end
					group.n = group.n + 1
					group.now[group.n] = id
					if not shut then
						entries[id] = entries[id] or { id = id }
						at = at + 1
						items[at] = entries[id]
					end
					if group.counted then n = n + 1 end
				end
			end
		end
		for i = #items, at + 1, -1 do items[i] = nil end
		local count = Flow(columns, rows)
		stamp = stamp + 1
		wipe(where)
		local tall, all = Tall(cardW), 0
		for i = 1, count do
			local row = rows[i]
			row.stamp, row.h = stamp, UI.GalleryRowTall(row, tall, i < count and rows[i + 1] or nil)
			all = all + row.h
			listed[i] = row
			for j = 1, row.n do where[row.ids[j]] = row end
		end
		-- The height stays the same while you search.
		if natural and not found then
			room = max(1, all)
			f:SetHeight(top + room)
			list:Resize(listW, room)
		end
		for i = #listed, count + 1, -1 do listed[i] = nil end
		for _, card in pairs(cards) do card:Hide() end
		for i = count + 1, #strips do
			if strips[i] then strips[i]:Hide() end
		end
		f.count:SetText(found and (n .. " of " .. layouts) or "")
		f.count:SetShown(headed and found ~= nil)
		Say(count)
		list:SetItems(listed)
	end
	folds.onChange = List

	-- Scrolls a card to the middle of the list, unless its row is already fully in view.
	local function Reveal(id)
		local row = id ~= nil and where[id]
		if not row or not row.y then return end
		local at = list:At()
		if row.y >= at and row.y + row.h <= at + list.height then return end
		list:Go(row.y - (list.height - row.h) / 2, true)
	end

	local function Step(by)
		local at
		for i, item in ipairs(items) do
			if item.id ~= nil and item.id == picked then at = i end
		end
		local i = (at or (by > 0 and 0 or #items + 1)) + by
		while items[i] do
			local id = items[i].id
			local row = kept[id]
			if id ~= nil and fits[id] ~= false and not (row and row.dropped and row.dropped()) then
				if opts.pick and not InCombatLockdown() then opts.pick(id) end
				return Reveal(id)
			end
			i = i + by
		end
	end

	f.search = UI.SearchBox(f, min(GAL.SEARCH_MOST, width), { height = GAL.SEARCH,
		placeholder = opts.search or { "Search, or bars:1", "Search" },
		onChange = function(text)
			local raw = strtrim(text)
			local now = raw:lower()
			if now == typed then return end
			typed = now
			local changed
			if query.names ~= P.TagNames() then query = { names = P.TagNames(), tags = Tagged } end
			found, changed = UI.GalleryQuery(Index(), raw, query)
			folds:Aside(found ~= nil)
			-- Same cards as before, so only the highlighted letters need updating.
			if not changed then
				for id, card in pairs(cards) do
					if card:IsShown() then card.marks:Set(said[id].title, Index():Ranges(id, 1, inName, true)) end
				end
				return
			end
			List()
			if now == "" then
				Reveal(picked)
			else
				list:Go(0, true)
			end
		end })
	f.search:SetPoint("TOPLEFT")
	f.count:SetPoint("LEFT", f.search, "RIGHT", 8, 0)
	f.search.edit:SetScript("OnArrowPressed", function(_, key)
		if key == "DOWN" then Step(1) elseif key == "UP" then Step(-1) end
	end)

	-- `now` and `inUse` can be ways. Their layout's card is highlighted then.
	function f:Set(now, inUse, changed)
		changed = changed and true or false
		local wasWay = way
		way = now
		now, inUse = now and ns.Console.Base(now), inUse and ns.Console.Base(inUse)
		local was, wasUsed, wasCustom = picked, used, custom
		if now == was and inUse == wasUsed and changed == wasCustom then
			if way ~= wasWay then Pictures() end
			return
		end
		picked, used, custom = now, inUse, changed
		for id, card in pairs(cards) do
			if id == was or id == wasUsed or id == now or id == inUse then Paint(card) end
		end
		if now ~= was or way ~= wasWay then
			-- Only scroll to it the first time. After that you clicked it, so it's in view.
			if was == nil then Reveal(now) end
			Pictures()
		end
	end
	function f:Draw(size, bars, from, added)
		drawn = drawn or {}
		local used = P.Used()
		if drawn.size == size and drawn.bars == bars and drawn.from == from and drawn.added == added and drawn.used == used then return end
		drawn.size, drawn.bars, drawn.from, drawn.added, drawn.used = size, bars, from, added, used
		Pictures()
	end
	function f:Keys()
		local now = opts.keys ~= nil and opts.keys() and true or false
		if now == keyed then return end
		keyed = now
		for _, card in pairs(cards) do Paint(card) end
	end
	function f:Designs()
		if not opts.designs then return end
		for base in pairs(Console.DESIGNS) do
			if cards[base] then Paint(cards[base]) end
		end
	end
	function f:Live(blocks, wide, tall)
		live = blocks
		live.wide, live.tall = wide, tall
		for _, card in pairs(cards) do
			if card.live then card.stage:Blocks(live, wide, tall) end
		end
	end
	function f:Fit(tall)
		if natural or tall == self.tall then return end
		self.tall = tall
		self:SetHeight(tall)
		room = max(1, tall - top)
		list:Resize(listW, room)
	end
	function f:Type(text) self.search:SetText(text) end
	-- Asks which cards to leave out. Returns true if that changed.
	local function Gone()
		local changed = false
		for id, row in pairs(kept) do
			local now = row.gone ~= nil and row.gone() and true or nil
			if gone[id] ~= now then gone[id], changed = now, true end
		end
		return changed
	end
	f.List = P.OnNowOnce(function()
		Gone()
		Fits()
		List()
	end)
	f.Check = P.OnNowOnce(function()
		Fits()
		if Gone() then List() end
	end)
	f.Set = P.OnNowOnce(f.Set)
	function f:Card(id) return said[id] and Card(id) or nil end
	function f:Again(id)
		if cards[id] then Paint(cards[id]) end
	end
	function f:Step(by) Step(by) end
	function f:Across() return columns, cardW end
	function f:Needs(n)
		return top + n * (GAL.CAPTION + GAL.CAPTION_UNDER + Tall(cardW) + GAL.STRIP) - GAL.STRIP
	end
	f.items, f.list, f.tall, f.painter = items, list, height, painter
	f:SetScript("OnHide", P.LetDropped)
	f:SetScript("OnShow", f.Check)
	Columns()
	f:List()
	holding = false

	-- Returns the first and last row in view, even if only partly. The last is 0 if there are none.
	local function Sight()
		local at = list:At()
		local foot, from, to = at + list.height, nil, 0
		for i = 1, #listed do
			local row = listed[i]
			if row.y and row.y < foot and row.y + row.h > at then
				from, to = from or i, i
			elseif from then
				break
			end
		end
		return from or 1, to
	end
	-- Makes the missing cards of the rows in view, until debugprofilestop() passes `deadline` if there is one. Returns
	-- true once they're all made.
	local Seen = P.OnNowOnce(function(deadline)
		local first, last = Sight()
		for r = first, last do
			local row = listed[r]
			for i = 1, row.n do
				if not cards[row.ids[i]] then
					if deadline and debugprofilestop() > deadline then return false end
					Card(row.ids[i])
				end
			end
		end
		if list.waiting then list:Again() end
		return true
	end)
	-- Makes everything ahead of time for Shy.HubWarm: the cards in view with their pictures, then the rest. Returns
	-- true once it's done.
	local order, nextUp = {}, 1
	for _, group in ipairs(groups) do
		for _, id in ipairs(group.all) do order[#order + 1] = id end
	end
	local function Warm(deadline)
		if not Seen(deadline) or not painter:Turn(deadline) then return false end
		while order[nextUp] do
			if not cards[order[nextUp]] and not gone[order[nextUp]] then
				if debugprofilestop() > deadline then return false end
				Card(order[nextUp])
			end
			nextUp = nextUp + 1
		end
		return true
	end
	-- When the gallery first shows, make the cards in view at once and move the rest to the front of HubWarm's queue.
	local hurried = false
	local function InSight()
		if Shy.WhenSeen(f, f, InSight) then return end
		Seen()
		if not hurried and order[nextUp] and Shy.HubWarm then
			hurried = true
			Shy.HubWarm(Warm, true)
		end
	end
	InSight()
	if Shy.HubWarm and not hurried then Shy.HubWarm(Warm) end
	return f
end

-- The size cards.
--   local s = P.Sizes(parent, width, { pick = function(size), look = as for P.Stage })
--   s:Set(picked, used, locked)   highlights one card and badges one "In use". locked: dimmed, can't be clicked.
--   s:Draw(style, bars, from)     draws the layout at each size (S:Lay)
--   s.cards[size], s.painter
-- MOST is a card's largest width, LINES the extra height for a second line of words.
local SIZES = { MOST = 320, LINES = 14 }
function P.Sizes(parent, width, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	local keys = Console.SIZE_ORDER
	local wide = min(SIZES.MOST, floor((width - (#keys - 1) * GAL.GAP) / #keys))
	local cards, picked, used, locked = {}, nil, nil, false
	local painter = P.Painter(f)
	local function Paint(card)
		CardLit(card, card.id == picked, card.over and not locked)
		card:SetAlpha(locked and GAL.DIM or 1)
		local badge = card.id == used
		card.used:SetShown(badge)
		if badge then card.used:Set({ text = "In use", color = C.good }) end
		local cramped = card.stage.tight
		card.short:SetText(cramped and P.TIGHT[cramped] or WORDS[card.id])
		UI.Ink(card.short, cramped and C.alert or DIM)
	end
	for i, key in ipairs(keys) do
		local card = CardBase(f)
		card.id = key
		card.stage = Stage(card, max(1, wide - 2 * GAL.EDGE), { look = opts.look, bare = true })
		card.picture = card.stage.holder
		CardWords(card)
		card.short:SetWordWrap(true)
		CardSize(card, wide, SIZES.LINES)
		card:SetPoint("TOPLEFT", (i - 1) * (wide + GAL.GAP), 0)
		card.name:SetText(P.NAMES[key])
		card.stage.onTight = function() Paint(card) end
		card:SetScript("OnEnter", function(self)
			self.over = true
			Paint(self)
		end)
		card:SetScript("OnLeave", function(self)
			self.over = false
			Paint(self)
		end)
		card:SetScript("OnClick", function()
			if locked or InCombatLockdown() then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			if opts.pick then opts.pick(key) end
		end)
		cards[key] = card
	end
	f:SetSize(width, cards[keys[1]]:GetHeight())
	function f:Set(now, inUse, shut)
		shut = shut and true or false
		if now == picked and inUse == used and shut == locked then return end
		picked, used, locked = now, inUse, shut
		for _, card in pairs(cards) do Paint(card) end
	end
	function f:Draw(style, bars, from)
		painter:Forget()
		for _, key in ipairs(keys) do painter:Ask(cards[key].stage, key, style, bars, from) end
	end
	f.cards, f.painter = cards, painter
	for _, card in pairs(cards) do Paint(card) end
	return f
end

-- Small drawings of the bars, side bars and bags, for next to a choice

local HOUSED = 2   -- how far the frame round the buttons sticks out

-- Draws the frame behind the buttons at x, y. Returns its two textures.
local function Housing(f, x, y, w, h)
	local edge = f:CreateTexture(nil, "BACKGROUND")
	edge:SetPoint("BOTTOMLEFT", x - HOUSED, y - HOUSED)
	edge:SetSize(w + 2 * HOUSED, h + 2 * HOUSED)
	UI.Paint(edge, C.border, 1)
	local fill = f:CreateTexture(nil, "BORDER")
	fill:SetPoint("BOTTOMLEFT", x - HOUSED + 1, y - HOUSED + 1)
	fill:SetSize(w + 2 * HOUSED - 2, h + 2 * HOUSED - 2)
	UI.Paint(fill, C.hud, 1)
	return edge, fill
end

-- The bars you have. f:Paint(have, want) draws the bars of `have` in the text color and the ones `want` adds in the
-- accent. Both are { rows =, sides = } like Layout.STEPS, or nil.
function P.BarsDrawing(parent, dot, gap)
	dot, gap = dot or 5, gap or 1
	local f = CreateFrame("Frame", nil, parent)
	local across = 12 * dot + 11 * gap
	local side = 2 * dot + gap
	local tall = 3 * dot + 2 * gap
	local apart = 2 * HOUSED + 3
	local o = HOUSED
	f:SetSize(across + 2 * (side + apart) + 2 * o, tall + 2 * o)
	f.dots = {}
	local function Dot(key, n, x, y)
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetSize(dot, dot)
		t:SetPoint("BOTTOMLEFT", o + x, o + y)
		f.dots[#f.dots + 1] = { t, key, n }
	end
	Housing(f, o + side + apart, o, across, tall)
	for row = 1, 3 do
		for i = 0, 11 do Dot("rows", row, side + apart + i * (dot + gap), (row - 1) * (dot + gap)) end
	end
	for s = 1, 2 do
		local x = s == 1 and side + apart + across + apart or 0
		Housing(f, o + x, o, side, tall)
		for row = 0, 2 do
			for i = 0, 1 do Dot("sides", s, x + i * (dot + gap), row * (dot + gap)) end
		end
	end
	function f:Paint(have, want)
		for _, d in ipairs(self.dots) do
			local count = d[2]
			if have and d[3] <= have[count] then
				UI.Paint(d[1], C.text, 0.75)
			elseif want and d[3] <= want[count] then
				UI.Paint(d[1], ACCENT, 1)
			else
				UI.Paint(d[1], C.rowEdge, 1)
			end
		end
	end
	return f
end

-- Where the bag buttons are: f:Paint("window") for a column beside your open bags, f:Paint("screen") for a row under
-- the menu.
function P.BagsDrawing(parent)
	local f = CreateFrame("Frame", nil, parent)
	local o = HOUSED
	f:SetSize(34 + 2 * o, 24)
	f.sets = { window = {}, screen = {} }
	f.housings = { window = {}, screen = {} }
	local function Dot(set, x, y, w, h, lit)
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetSize(w, h)
		t:SetPoint("TOPLEFT", o + x, -y)
		table.insert(f.sets[set], { t, lit })
	end
	-- `top` counts from the top, like Dot's y. Housing counts from the bottom.
	local function House(set, x, top, w, h)
		local edge, fill = Housing(f, o + x, 24 - top - h, w, h)
		table.insert(f.housings[set], edge)
		table.insert(f.housings[set], fill)
	end
	House("window", 0, 3, 23, 17)
	House("window", 28, 3, 5, 17)
	House("screen", 0, 3, 34, 7)
	House("screen", 7, 13, 27, 6)
	for row = 0, 2 do
		for i = 0, 3 do Dot("window", i * 6, 3 + row * 6, 5, 5) end
		Dot("window", 28, 3 + row * 6, 5, 5, true)
	end
	for i = 0, 6 do Dot("screen", i * 5, 3, 4, 7) end
	for i = 1, 4 do Dot("screen", 35 - i * 7, 13, 6, 6, true) end
	function f:Paint(where)
		for key, set in pairs(self.sets) do
			for _, d in ipairs(set) do
				d[1]:SetShown(key == where)
				if d[2] then UI.Paint(d[1], ACCENT, 1) else UI.Paint(d[1], C.text, 0.4) end
			end
			for _, t in ipairs(self.housings[key]) do t:SetShown(key == where) end
		end
		self.where = where
	end
	return f
end

-- The side bars. f:Paint(out, there), both { left =, right = }: `there` is whether you have that bar, `out` whether it
-- shows. If it's tucked away, only the pull of its drawer is drawn.
function P.SidesDrawing(parent)
	local dot, gap, apart = 4, 1, 2 * HOUSED + 3
	local rowsW, block = 10 * dot + 9 * gap, 2 * dot + gap
	local tall = 3 * dot + 2 * gap
	local o = HOUSED
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(rowsW + 2 * (block + apart) + 2 * o, 24)
	local y = (24 - tall) / 2
	f.rows, f.blocks, f.pulls, f.housings = {}, { left = {}, right = {} }, {}, { left = {}, right = {} }
	local function Dot(list, x, row)
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetSize(dot, dot)
		t:SetPoint("BOTTOMLEFT", o + x, y + row * (dot + gap))
		list[#list + 1] = t
	end
	Housing(f, o + block + apart, y, rowsW, tall)
	for side, x in pairs({ left = 0, right = block + apart + rowsW + apart }) do
		local edge, fill = Housing(f, o + x, y, block, tall)
		f.housings[side] = { edge, fill }
	end
	for row = 0, 2 do
		for i = 0, 9 do Dot(f.rows, block + apart + i * (dot + gap), row) end
		for i = 0, 1 do
			Dot(f.blocks.left, i * (dot + gap), row)
			Dot(f.blocks.right, block + apart + rowsW + apart + i * (dot + gap), row)
		end
	end
	for side, x in pairs({ left = block + apart - HOUSED - 3, right = block + apart + rowsW + HOUSED + 1 }) do
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetSize(2, tall)
		t:SetPoint("BOTTOMLEFT", o + x, y)
		f.pulls[side] = t
	end
	for _, t in ipairs(f.rows) do UI.Paint(t, C.text, 0.4) end
	function f:Paint(out, there)
		for _, side in ipairs({ "left", "right" }) do
			local here = there[side] and true or false
			local shown = here and out[side] == true
			for _, t in ipairs(self.blocks[side]) do
				t:SetShown(shown)
				UI.Paint(t, ACCENT, 1)
			end
			for _, t in ipairs(self.housings[side]) do t:SetShown(shown) end
			self.pulls[side]:SetShown(here and out[side] ~= true)
			UI.Paint(self.pulls[side], ACCENT, 1)
		end
		self.out, self.there = out, there
	end
	return f
end

-- The layouts page in the /shy window

-- Sizes for the page.
--   ROW       the row above the cards. APART is between its parts, BETWEEN between its search and button.
--   UNDER     from that row to the cards
--   TALL      the page's height if the caller doesn't give one
--   RESET, RESET_W, RESET_GAP   the reset button's height, width and gap to its words
--   PAIR      the two pictures on the bar at the bottom while you try another design
local M = { ROW = 26, BETWEEN = 8, UNDER = 12, APART = 20, TALL = 400, RESET = 30, RESET_W = 180, RESET_GAP = 14,
	PAIR = { wide = 82, gap = 6 } }
local sections = {}

-- Picking a layout needs no reload, but it leaves the game's Edit Mode tainted until the next one (Layout.Owed).
-- Opening Edit Mode reloads first (HUD.EditModeWritten). Otherwise we only ask for a reload once the game blocks one of
-- our addons.
--   tries, WAIT, TRIES   when the window closes while a pick is still being applied, look again every WAIT seconds,
--                        TRIES times at most
local owe = { tries = 0, WAIT = 0.1, TRIES = 20,
	BLOCKED = "The game blocked something after your layout changed. A reload clears it." }

do
	local blocked = CreateFrame("Frame")
	blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
	blocked:SetScript("OnEvent", function(self, _, addon)
		if type(addon) ~= "string" or issecretvalue(addon) or not addon:find("^Shy") then return end
		if not ns.Layout.Owed() then return end
		self:UnregisterEvent("ADDON_ACTION_BLOCKED")
		Shy.Reload(owe.BLOCKED)
	end)
end

-- Whether you still have the layouts page open, on any of its tabs (section.host is the page).
local function AnyShown()
	for _, section in ipairs(sections) do
		if (section.host or section):IsVisible() then return true end
	end
	return false
end

-- Runs a frame after a section hides or the window closes. The page also hides its sections for a moment when it lays
-- them out again, so check if you really left.
local function Left()
	local L = ns.Layout
	if AnyShown() then return end
	P.Ask()
	-- Setup is using the window now and handles this itself.
	if Shy.Hub.Lent() then return end
	if L.Wearing() and owe.tries < owe.TRIES then
		owe.tries = owe.tries + 1
		C_Timer.After(owe.WAIT, Left)
		return
	end
	owe.tries = 0
	-- You left without answering. Your own layout or an earlier design comes back. Otherwise the pick stays.
	if L.Previewing() then
		local mine, was = P.Tried() or P.Designing() ~= nil, P.Was()
		P.Let()
		if mine then P.Undo(was) else L.Keep(true) end
	end
	P.Gone()
end
local function Leave() C_Timer.After(0, Left) end
-- Placeholders. The real ones are further down.
function P.Designing() return nil end
function P.Tried() return false end
function P.Was() return nil end
function P.Let() end
function P.Gone() end
function P.Ask() end

-- Changes the layout or size from the Settings list, live. field: "style" or "size".
function P.Wear(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local pick = { style = L.Style(), size = L.Size(), grow = false }
	pick[field] = value
	local opts = {}
	if pick.grow ~= L.Grows() then opts.grow = pick.grow end
	if L.IsActive() and pick.style == L.Style() and pick.size == L.Size() and pick.grow == L.Grows() then return true end
	opts.picked = field == "style"
	local bars = P.Next(field, value)
	P.KeysTo(bars)
	opts.step = P.Step(bars)
	local ok, why = L.Wear(pick.size, pick.style, opts, function()
		T:Apply()
		P.Refresh()
	end)
	if not ok then L.Report(ok, why) end
	P.Refresh()
	return ok
end

-- Applies the cooldown manager settings (Options.lua) and lays the screen out again to fit them. If no layout of ours
-- is in use or you've moved pieces of it, only the game's settings change.
function P.Switch()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	-- You use our cooldown manager without a layout (Layout.PlateUp).
	if not L.IsActive() and L.Plated() then
		local setup = Shy.Setup
		-- Setup, or a layout you're trying, decides later whether the change is kept.
		local tried = L.Previewing() or (setup ~= nil and setup.IsOpen ~= nil and setup.IsOpen())
		local ok, why = L.PlateUp({ live = true })
		if ok and not tried then L.Keep() end
		return L.Report(ok, why)
	end
	if not L.IsActive() or L.Custom() then
		L.Switch()
		T:Apply()
		return true
	end
	local ok, why = L.Wear(L.Size(), L.Style(), {}, function()
		T:Apply()
		P.Refresh()
	end)
	if not ok then L.Report(ok, why) end
	return ok
end

Shy:On("SHY_HUB_CLOSED", Leave)

-- Trying layouts. P.Section, P.SizeSection and P.ResetSection are tabs of one page (ShyDock.lua) and share this state.
-- A pick shows on screen at once (Layout.Wear). A bar at the bottom then asks if you want to keep it or go back
-- (P.Bar), and you can't open another page until you answer. You can pick other cards meanwhile. If you close the
-- window instead, see Left above.
--   K.own     the pick being applied
--   K.game    the row of the game layout you're trying (P.GameCards)
--   K.was     what you had before the first pick: { mine = it was your own layout, keys = ShyKeys was on your bars,
--             card = its card, designs = the design of each layout }
--   K.gone    your keys were taken off because a pick here doesn't have room for them
--   K.sides   the side bars you switched on yourself, and on which layout
--   K.hand    the last pick after you changed your bars here. Its `set` counts while its bars are still the ones on, so
--             a bar you put away stays away on the next layout, even with buttons on it
local K = {}

-- Returns the bars you have on (a P.Steps table). ShyKeys turns them all on, so with your keys laid out it's the bars
-- the layout comes with.
local function BarsNow(style)
	if P.Keys.Laid() then return P.Worn(style) end
	local on = ns.Layout.Toggles()
	return P.Steps(on[2] and 3 or on[1] and 2 or 1, on[3], on[4])
end

-- Returns the current pick. `bars` leaves out the ones ShyKeys adds, `keys` says whether it's on.
local function Picks()
	local L = ns.Layout
	if K.own then return K.own end
	local style = L.Style()
	return { style = style, size = L.Size(), grow = false, bars = BarsNow(style), keys = P.Keys.Laid() }
end
-- Returns the bars a pick ends up with, with the ones ShyKeys adds.
local function Step(pick) return pick.keys and P.KEYED or pick.bars end
-- Whether the bars in `step` are exactly the ones you have on now.
local function Stands(step)
	local on = ns.Layout.Toggles()
	return (on[1] and true or false) == step.bar2 and (on[2] and true or false) == step.bar3
		and (on[3] and true or false) == step.right and (on[4] and true or false) == step.left
end
-- Whether to show anything about ShyKeys: it's on, or was until you picked something here.
local function KeysAbout() return Shy.Keys ~= nil and (P.Keys.Laid() or K.gone == true) end

-- Returns which bars of a pick you changed yourself (P.SetByHand).
local function SetOf(p)
	if p.set then return p.set end
	if K.hand and K.hand.bars == p.bars then return K.hand.set end
	return P.SetByHand(p.style, p.bars, p.size)
end

-- Returns a new pick: `p` with one field changed. A new layout brings its bars, except for what you changed yourself
-- (P.Carried). ShyKeys turns off on a layout without room for it, and on again on one that has it.
local Next = P.OnNowOnce(function(p, field, value)
	local set = SetOf(p)
	local pick = { style = p.style, size = p.size, grow = p.grow, bars = p.bars, keys = p.keys, set = set }
	if field == "style" then
		pick.style, pick.bars = value, P.Carried(value, p.bars, set, p.size)
		if Shy.Keys then pick.keys = (p.keys or K.gone == true) and P.HoldsKeys(value) end
	elseif field == "keys" then
		pick.keys = value and true or false
	elseif field == "bars" then
		pick.bars = value
		local rows, was = Console.RowsOf(value), Console.RowsOf(p.bars)
		-- If the number of rows changed too, a side bar may have gone or come back for lack of room. That's not your
		-- change.
		local fits = rows ~= was
		pick.set = { rows = set.rows or fits or nil, left = set.left or not fits and value.left ~= p.bars.left or nil,
			right = set.right or not fits and value.right ~= p.bars.right or nil }
	else
		pick[field] = value
	end
	return pick
end)

-- Turns ShyKeys on or off to match `pick`. Call it before switching the bars, because ShyKeys switches them too.
-- Returns false if that didn't work. Then it tells you why and sets pick.keys to what you have.
local function KeysTo(pick)
	local laid = P.Keys.Laid()
	if not Shy.Keys or pick.keys == laid then return true end
	local ok, why, space
	if pick.keys then ok, why, space = P.Keys.Lay() else ok, why = P.Keys.Unlay() end
	if not ok then
		P.Keys.Say(why, space)
		pick.keys = laid
		return false
	end
	if not pick.keys then K.gone = true end
	return true
end
-- For P.Wear.
function P.Next(field, value) return Next(Picks(), field, value) end
P.KeysTo, P.Step = KeysTo, Step

-- Returns the id of the card for the layout on screen now: a style, or the id of a P.GameCards row. "yours" if you've
-- changed it or made it yourself.
function P.Standing()
	local L = ns.Layout
	if L.Changed() then return "yours" end
	if L.IsActive() then return L.Style() end
	for _, def in ipairs(P.GAME.presets) do
		if L.OnPreset(def.preset) then return def.id end
	end
	return "yours"
end

-- Puts back what you had before the first pick. `was` is K.was. ShyKeys comes off before the bars change back, and goes
-- on after.
function P.Undo(was)
	local L = ns.Layout
	local laid = P.Keys.Laid()
	local keys = was and was.keys
	if keys == false and laid then P.Keys.Unlay() end
	L.Unpreview()
	if keys and not laid then
		local ok, why, space = P.Keys.Lay()
		if not ok then P.Keys.Say(why, space) end
	end
end

-- Returns what you have now, for K.was.
local function Before()
	local L = ns.Layout
	P.OnNow()   -- so the first card keeps saying what you had
	return { mine = not L.IsActive() or L.Changed(), keys = P.Keys.Laid(), card = P.Standing(),
		designs = Shy.CopyTable(ns.char.designs or {}), old = ns.Places and ns.Places.old }
end

-- Tries a pick live.
--   field    "style", "size", "keys" (true or false) or "bars" (a P.Steps table)
--   design   for "style": which design of the layout. nil keeps the one you're on.
--   again    true: set the layout up again even if it's in use and L.Changed() is false. Chat tabs you docked or took
--            out don't count as a change there. Ignored during a try, so a second click doesn't repeat it.
function P.Choose(field, value, design, again)
	local L = ns.Layout
	if InCombatLockdown() then return end
	local p = Picks()
	local base = field == "style" and Console.Base(value) or nil
	design = base and L.Designs.Valid(base, design) or nil
	if design == Console.Rev(base or p.style) then design = nil end
	local pick
	if design then
		-- Read your own changes against the design you have now, before Console.As switches to the new one.
		p.set = SetOf(p)
		pick = Console.As(base, design, Next, p, field, value)
	else
		pick = Next(p, field, value)
	end
	local yours = not L.IsActive() or L.Changed()
	local laid = P.Keys.Laid()
	local held = L.Previewing()
	local same = not design and not yours and not K.own and pick.style == L.Style() and pick.size == L.Size() and pick.grow == L.Grows()
		and pick.keys == laid and Stands(Step(pick))
	if same and (held or not again) then return P.Refresh() end
	if not held then
		K.was = Before()
		-- Or the next click on this layout's card would count as going back to it (P.Section).
		if same then K.was.card = P.YOURS.id end
	end
	if not KeysTo(pick) and field == "keys" then
		if not held then K.was = nil end
		return P.Refresh()
	end
	-- ShyKeys came off, so the bars hold your own buttons again and P.Used can say which ones you need.
	if laid and not P.Keys.Laid() then
		if design then
			pick.bars = Console.As(base, design, P.Carried, pick.style, pick.bars, pick.set, pick.size)
		else
			pick.bars = P.Carried(pick.style, pick.bars, pick.set, pick.size)
		end
	end
	K.hand = (field == "bars" or K.hand and K.hand.set == pick.set) and pick or nil
	local opts = { picked = field == "style", step = Step(pick), design = design }
	if pick.grow ~= L.Grows() then opts.grow = pick.grow end
	K.own, K.game = pick, nil
	local ok, why = L.Wear(pick.size, pick.style, opts, function()
		if K.own == pick then K.own = nil end
		T:Apply()
		P.Refresh()
	end)
	if not ok then
		K.own = nil
		if P.Keys.Laid() ~= laid then
			if laid then P.Keys.Lay() else P.Keys.Unlay() end
		end
		if not held then K.was = nil end
		L.Report(ok, why)
	end
	P.Refresh()
end

-- Changes your bars live, from the row above the cards or the Settings list. field: "rows" (1 to 3), "left" or "right"
-- (true or false), or "sides" ("none", "left", "right" or "both").
function P.Bars(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local p = Picks()
	local b = p.bars
	local rows, right, left = Console.RowsOf(b), b.right, b.left
	local used = P.Used()
	-- Side bars can be off only because there's no room. Then go by what you last switched on for this layout, or else
	-- the ones it comes with.
	local wish = K.sides and K.sides.style == p.style and K.sides
	if wish then
		right, left = wish.right, wish.left
	elseif not right and not left then
		local fit = { P.SidesFit(p.size, p.style, rows, P.From(), true, true, used) }
		if not fit[1] and not fit[2] then
			local wears = Console.Wears(p.style)
			right, left = wears.right, wears.left
		end
	end
	if field == "rows" then
		rows = value
	elseif field == "left" then
		left = value and true or false
	elseif field == "right" then
		right = value and true or false
	elseif field == "sides" then
		left, right = value == "left" or value == "both", value == "right" or value == "both"
	end
	K.sides = { style = p.style, right = right, left = left }
	-- Don't offer more bars until you have more abilities than you do now (Grow.lua).
	ns.char.asked = max(ns.char.asked or 0, L.StepFor(L.Abilities()))
	right, left = P.SidesFit(p.size, p.style, rows, P.From(), right, left, used)
	P.Choose("bars", P.Steps(rows, right, left))
end
-- Returns your bars: rows (1 to 3), left, right.
function P.BarsShown()
	local p = Picks()
	local b = Step(p)
	return Console.RowsOf(b), b.left, b.right
end
-- Returns why you can't change your bars now, or nil.
function P.BarsLocked()
	if Picks().keys then return P.KEYS_LINE.locked end
	return nil
end
-- Whether the picked layout has room for that side bar.
function P.SideThere(side)
	local p = Picks()
	local rows, from = P.BarsShown(), P.From()
	local right, left = P.SidesFit(p.size, p.style, rows, from, true, true, P.Used())
	if not (side == "left" and left or side == "right" and right) then return false end
	return P.SidesThere(p.size, p.style, rows, from)[side] == true
end
-- Whether you can switch the picked layout's side bars (P.Sided).
function P.BarsSided()
	return P.Sided(Picks().style)
end

-- Puts a row of P.FirstCards on screen as a try. Returns what Layout.TryGame does.
function P.WearRow(row, done)
	local L = ns.Layout
	if row.key then return L.TryYours(row.key, done) end
	return L.TryGame(row.preset)
end

-- Tries one of the game's layouts live, or your own version of a layout. `game` is a row from P.FirstCards.
function P.TryGame(game)
	local L = ns.Layout
	if InCombatLockdown() or game.here and game.here() then return end
	local held = L.Previewing()
	if not held then K.was = Before() end
	local ok, why = P.WearRow(game, function()
		T:Apply()
		P.Refresh()
	end)
	if ok then
		K.own, K.game = nil, game
	else
		if not held then K.was = nil end
		L.Report(ok, why)
	end
	P.Refresh()
end
function P.Trying() return K.game end

function P.Tried() return K.was ~= nil and K.was.mine == true end
function P.Was() return K.was end
function P.Let() K.was, K.own, K.game, K.sides = nil, nil, nil, nil end
function P.Gone() K.gone = nil end

-- If you're trying another design of a layout you've used, returns the layout, the design on screen and the one you
-- had. Otherwise nil.
function P.Designing()
	local had = K.was and K.was.designs
	if not had or K.game or not ns.Layout.Previewing() then return nil end
	local base = Console.Base(Picks().style)
	local now = Console.Rev(base)
	if had[base] == nil or had[base] == now then return nil end
	return base, now, had[base]
end
-- Which design a layout's card offers. "newer": you've used it in an old design, and a click tries the newest.
-- "earlier": you're using it now and can go back a design. nil for neither, or while you're trying something.
function P.Offers(style)
	local L = ns.Layout
	local base = Console.Base(style)
	if Console.Latest(base) < 2 or L.Previewing() or L.Wearing() or not L.Designs.Worn(base) then return nil end
	local on = L.Designs.Of(base)
	if on < Console.Latest(base) then return "newer" end
	return on > 1 and Console.Base(P.Standing()) == base and "earlier" or nil
end

-- Keeps what you're trying. Returns false if it's still being applied.
function P.Keep()
	local L = ns.Layout
	if L.Wearing() then return false end
	if L.Previewing() then L.Keep(true) end
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	P.Refresh()
end

function P.Back()
	local L = ns.Layout
	if InCombatLockdown() or not L.Previewing() then return end
	local was = K.was
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	P.Undo(was)
	P.Refresh()
end

-- Sets the layout up from scratch, live, so every piece goes back to its place and size. It's kept at once.
function P.Fresh()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local p = Picks()
	-- Your bars stay on or off as they are, unless some were still hidden: then all of them come on.
	local opts = { step = L.BarsNow() }
	if p.grow ~= L.Grows() then opts = { grow = p.grow } end
	if L.Previewing() then L.Keep() end
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	local ok = L.Report(L.Wear(p.size, p.style, opts, function()
		T:Apply()
		L.Keep(true)
		P.Refresh()
	end))
	P.Refresh()
	return ok
end

-- The bar at the bottom of the page (Shy.HubBar). While you're trying something it asks if you want to keep it.
-- Otherwise it says what you have now (Told).
local Told
-- Returns a frame with pictures of the design you had and the one you're trying, or nil if drawing them fails.
local function Pair(base, had, now)
	local L = ns.Layout
	local pair = K.pair
	if not pair then
		pair = CreateFrame("Frame")
		pair:Hide()
		pair.was = Stage(pair, M.PAIR.wide)
		pair.now = Stage(pair, M.PAIR.wide)
		pair.arrow = pair:CreateTexture(nil, "ARTWORK")
		local size = UI.GlyphArt(pair.arrow, "right")
		UI.Tint(pair.arrow, DIM)
		pair.was.holder:SetPoint("LEFT")
		pair.arrow:SetPoint("LEFT", pair.was.holder, "RIGHT", M.PAIR.gap, 0)
		pair.now.holder:SetPoint("LEFT", pair.arrow, "RIGHT", M.PAIR.gap, 0)
		pair:SetSize(2 * M.PAIR.wide + 2 * M.PAIR.gap + size, pair.was.holder:GetHeight())
		K.pair = pair
	end
	local p = Picks()
	local from, bars = P.From(), Step(p)
	if pair.base == base and pair.had == had and pair.to == now and pair.style == p.style and pair.size == p.size
		and pair.bars == bars and pair.from == from then return pair end
	local ok, err = pcall(function()
		-- What you had is drawn on the rules it was on (Before.lua), or both pictures could be the same.
		ns.Places.As(K.was and K.was.old, function()
			Console.As(base, had, pair.was.Lay, pair.was, p.size, p.style, Console.As(base, had, P.Shown, p.style, P.Used()), from, L.Planner(p.size))
		end)
		pair.now:Lay(p.size, p.style, bars, from, L.Planner(p.size))
	end)
	if not ok then
		geterrorhandler()(err)
		return nil
	end
	pair.base, pair.had, pair.to, pair.style, pair.size, pair.bars, pair.from = base, had, now, p.style, p.size, bars, from
	return pair
end
function P.Bar()
	local L = ns.Layout
	if not L.Previewing() then return Told() end
	local ask = K.ask
	if not ask then
		-- hold: you can't leave the page until you answer.
		ask = { yes = "Keep it", no = "Go back", hold = true, onYes = function() return P.Keep() end, onNo = function() P.Back() end }
		K.ask = ask
	end
	local name = K.game and (K.game.said or K.game.title) or P.STYLES[Picks().style] or "This layout"
	local mine = K.was ~= nil and K.was.mine == true
	local base, now, had = P.Designing()
	if base then
		ask.words = (now > had and P.DESIGN.newer or P.DESIGN.older):format(name)
		ask.sub, ask.lead = P.Differs(base, now, had), Pair(base, had, now)
	else
		ask.words = (mine and "You're trying %s." or "%s is on."):format(name)
		ask.sub = mine and "Yours comes back if you close this window." or "It stays if you close this window."
		ask.lead = nil
	end
	ask.noOff = InCombatLockdown() and "After the fight." or nil
	return ask
end
-- Updates the bar at the bottom.
function P.Ask() Shy.HubBarAgain("screen") end

-- Returns the layout that suits your build.
local function Suited()
	local offer = ns.Offer
	return offer and offer.Suited and offer.Suited({}) or ns.Layout.Style()
end

-- Builds what the bar says while you're not trying anything. The table is reused.
--   Say.Line(words, sub, color)   two lines of text
--   Say.Fresh(at, label)   adds a button that sets the layout up again (P.Fresh)
--   Say.Try(at, label)     adds a button that tries the layout for your build. It's where "Go back" will be, with
--                          "Keep it" dimmed, so a double click can't keep the layout by accident.
local Say = { at = {} }
function Say.Line(words, sub, color)
	local at = wipe(Say.at)
	at.rest, at.words, at.sub, at.color = true, words, sub, color
	return at
end
function Say.Fresh(at, label)
	at.yes, at.onYes = label, function()
		if not InCombatLockdown() then P.Fresh() end
	end
	return at
end
function Say.Try(at, label)
	at.yes, at.yesOff = "Keep it", true
	at.no, at.onNo = label, function()
		if not InCombatLockdown() then P.Choose("style", Suited()) end
	end
	return at
end
function Told()
	local L = ns.Layout
	if InCombatLockdown() then return Say.Line("You're in combat.", "You can change your layout after the fight.") end
	if not L.IsActive() then
		if not L.CanSetUp() then return Say.Line("This is a layout you made.", "Pick one to try it. You won't lose yours.") end
		local name = P.STYLES[Suited()] or "Layout"
		if L.Custom() == "own" then
			return Say.Try(Say.Line("This is a layout you made.", ("Reset tries %s. You won't lose yours."):format(name)), "Reset")
		end
		local G = Enum.EditModePresetLayouts
		local game = L.OnPreset(G.Modern) and LAYOUT_STYLE_MODERN or L.OnPreset(G.Classic) and LAYOUT_STYLE_CLASSIC or nil
		return Say.Try(Say.Line(game and ("%s is on."):format(game) or "This is a layout you made.",
			"Pick one to try it. You won't lose yours."), "Try " .. name)
	end
	if L.IsStale() then
		return Say.Fresh(Say.Line("Your bars, frames or skins changed.", L.Changed() and "Refit sets your layout up again. Your version is saved with your layouts."
			or "Refit fits your layout to them.", C.alert), "Refit")
	end
	if L.Grows() then return Say.Fresh(Say.Line("Some of your bars are still hidden.", "This turns them all on."), "Show all") end
	if L.Changed() then
		return Say.Fresh(Say.Line(("This is %s with your changes."):format(P.STYLES[L.Style()] or "your layout"),
			"Reset undoes your changes. Your version is saved with your layouts."), "Reset")
	end
	return Say.Line(("%s is on."):format(P.STYLES[L.Style()] or "Your layout"), "Pick another layout to try it.")
end

-- Returns which side bars a layout has room for with that many rows: { left =, right =, rows = }. `rows` is true if
-- they become extra rows above your bars instead. Cached until `from` (P.From) changes.
local sided = {}
function P.SidesThere(size, style, rows, from)
	if sided.from ~= from then
		wipe(sided)
		sided.from = from
	end
	-- The gryphons take room beside the bars. Console.As can switch the design for one call, so that's in the key too.
	local key = tostring(size) .. "|" .. tostring(style) .. "|" .. tostring(rows) .. "|" .. tostring(ns.Gryphons())
		.. "|" .. Console.Rev(style)
	local there = sided[key]
	if not there then
		local g = ns.Layout.Plan(size, true, style, P.Steps(rows, true, true))
		local rack = g.rack or {}
		there = { left = rack.left == true, right = rack.right == true, rows = g.sideRows == true }
		sided[key] = there
	end
	return there
end
-- Returns the side bars you get out of the ones you want (right, left). If they'd fit beside three rows but not beside
-- this few, you get only the ones in `used` (P.Used, or nil), as extra rows. In Console.Mid layouts they depend on the
-- rows.
P.MOST_ROWS = 3
function P.SidesFit(size, style, rows, from, right, left, used)
	if Console.Mid(style) then return true, rows >= 2 end
	if P.SidesThere(size, style, rows, from).rows and not P.SidesThere(size, style, P.MOST_ROWS, from).rows then
		if not used then return false, false end
		return right and used.right or false, left and used.left or false
	end
	return right and true or false, left and true or false
end
-- Whether you can switch this layout's side bars yourself.
function P.Sided(style)
	return not Console.Mid(style)
end

-- The controls for your bars: how many rows, and a switch for each side bar. The width is set here, not by the caller.
--   get()               returns rows, left, right
--   set(field, value)   as P.Bars
--   there(side)         whether the layout has room for that side bar
--   locked()            returns why nothing can be changed or nil, and true if no layout of ours is picked
--   sided()             whether you can switch the side bars. Optional.
local STRIP = { ROWS = { "1", "2", "3" }, SIDES = { { "left", "Left" }, { "right", "Right" } }, LABEL = 8, GAP = 16 }
function P.BarsStrip(parent, get, set, there, locked, sided)
	local f = CreateFrame("Frame", nil, parent)
	local tall = M.ROW - 4
	f:SetHeight(tall)
	local label = UI.Text(f, "Rows", UI.TYPE.body)
	label:SetPoint("LEFT")
	local rows = UI.Segmented(f, STRIP.ROWS, function() return not f.idle and (get()) end, function(i) set("rows", i) end,
		{ width = UI.SegmentedNeeds(STRIP.ROWS), height = tall })
	rows:SetPoint("LEFT", label, "RIGHT", STRIP.LABEL, 0)
	local sides, at = {}, rows
	for _, def in ipairs(STRIP.SIDES) do
		local key = def[1]
		local function Value()
			if f.idle then return false end
			local _, left, right = get()
			if key == "left" then return left and true or false end
			return right and true or false
		end
		local function Enabled()
			return not locked() and (sided == nil or sided()) and there(key) and true or false
		end
		local row = UI.SwitchRow(f, def[2], Value, function(v) set(key, v and true or false) end, { height = tall, enabled = Enabled })
		row.Value, row.Enabled = Value, Enabled
		row:SetPoint("LEFT", at, "RIGHT", STRIP.GAP, 0)
		sides[key], at = row, row
	end
	f.label, f.rows, f.sides, f.get, f.set = label, rows, sides, get, set
	-- While it's locked, the strip takes the mouse instead of its buttons, so it can say why.
	f:SetScript("OnEnter", function(self)
		if self.why then UI.Tip(self, "Bars", self.why) end
	end)
	f:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	function f:Least()
		return math.ceil(label:GetStringWidth() or 0) + STRIP.LABEL + rows:GetWidth() + #STRIP.SIDES * STRIP.GAP
			+ sides.left:GetWidth() + sides.right:GetWidth()
	end
	function f:Refresh()
		local why, idle = locked()
		self.why, self.idle = why, idle and true or false
		self:EnableMouse(why ~= nil)
		rows:SetAlpha(why and GAL.DIM or 1)
		label:SetAlpha(why and GAL.DIM or 1)
		for _, b in ipairs(rows.buttons) do b:EnableMouse(not why) end
		rows:Refresh()
		for _, row in pairs(sides) do
			row:Refresh()
			row:EnableMouse(not why)
		end
		self:SetWidth(self:Least())
	end
	return f
end

-- The switch that keeps ShyKeys on a layout with too few bars for it, by turning the missing bars on. It's locked on if
-- the layout has them all.
--   choose(keep)                   called when you switch it
--   row:Tell(about, style, kept)   updates it. about: show it at all. style: the picked layout, nil if not one of ours.
P.KEYS_LINE = { keep = "Keep keys", design = "%s has %s. Your keys need every bar.", kept = "Your keys add the bars in gold.",
	locked = "Your keys need every bar.", pick = "Pick one of our layouts first.", map = "You can't move the map in this layout." }
function P.KeepKeys(parent, choose)
	local W = P.KEYS_LINE
	local on, can, why = false, false, nil
	local row = UI.SwitchRow(parent, W.keep, function() return on end, function(v) choose(v and true or false) end,
		{ height = M.ROW - 4, enabled = function() return can end })
	row:HookScript("OnEnter", function(self)
		if why then UI.Tip(self, W.keep, why) end
	end)
	row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- The same switch as a menu row, or nil if it's hidden.
	function row:Item()
		if not self.about then return nil end
		return { text = W.keep, keep = true, on = function() return on end, disabled = not can, tip = why,
			click = function() choose(not on) end }
	end
	function row:Tell(about, style, kept)
		self.about = about and true or false
		self:SetShown(self.about)
		if not about then return end
		local holds = style ~= nil and P.HoldsKeys(style)
		can = style ~= nil and not holds
		on = holds or (can and kept and true or false)
		why = style == nil and W.pick or holds and P.KEYS_READY or kept and W.kept
			or W.design:format(P.STYLES[style] or style, P.BarsSaid(P.Worn(style)))
		self.why = why
		self:Refresh()
	end
	return row
end

-- The row above the cards: which corner the map is in, the ShyKeys switch and your bars. On a narrow page it's the
-- search box and one button, with the rest in a menu (bar.tight).
--   style(), choose(style)   returns and changes the picked layout or way
--   strip, keep              from P.BarsStrip and P.KeepKeys
--   tabs                     the tabs the search box would go next to
--   bar:Refresh(any)         any: whether one of our layouts is picked
--   bar:Find(search)         puts the search box in the row, if it's tight
--   bar.map, bar.strip, bar.keep, bar.menu
function P.WaysBar(parent, width, style, choose, strip, keep, tabs)
	local Con = ns.Console
	local bar = CreateFrame("Frame", nil, parent)
	local map = CreateFrame("Frame", nil, bar)
	local label = UI.Text(map, "Map", UI.TYPE.body)
	label:SetPoint("LEFT")
	local labels = {}
	for i, w in ipairs(P.WAYS.map) do labels[i] = w[2] end
	local function At()
		if not map.can then return false end
		local now = style()
		return Con.LOW[Con.Base(now)] == now and 2 or 1
	end
	local function Take(i)
		local base = Con.Base(style())
		choose(P.WAYS.map[i][1] == "low" and Con.LOW[base] or base)
	end
	local seg = UI.Segmented(map, labels, At, Take, { width = UI.SegmentedNeeds(labels), height = M.ROW - 4 })
	seg:SetPoint("LEFT", label, "RIGHT", STRIP.LABEL, 0)
	map:SetSize(math.ceil(label:GetStringWidth() or 0) + STRIP.LABEL + seg:GetWidth(), M.ROW)
	map:SetPoint("TOPLEFT")
	map.label, map.seg = label, seg
	map:SetScript("OnEnter", function(self)
		if self.why then UI.Tip(self, "Map", self.why) end
	end)
	map:SetScript("OnLeave", function(self) UI.TipHide(self) end)

	local tight = map:GetWidth() + M.APART + keep:GetWidth() + M.APART + strip:Least() > width
		or (tabs ~= nil and UI.GallerySearchBeside(tabs, width) == nil)
	bar:SetSize(width, M.ROW)
	local holder = bar
	if tight then
		holder = CreateFrame("Frame", nil, bar)
		holder:SetAllPoints()
		holder:Hide()
		map:SetParent(holder)
	end
	for _, part in ipairs({ strip, keep }) do
		part:SetParent(holder)
		part:ClearAllPoints()
	end
	keep:SetPoint("LEFT", map, "RIGHT", M.APART, 0)
	strip:SetPoint("RIGHT")
	if tight then
		local function Items()
			local list = {}
			local ways, rows = {}, {}
			for i, text in ipairs(labels) do
				ways[i] = { text = text, on = function() return At() == i end, disabled = not map.can, click = function() Take(i) end }
			end
			for i, text in ipairs(STRIP.ROWS) do
				rows[i] = { text = text, on = function() return not strip.idle and strip.get() == i end, disabled = strip.why ~= nil,
					click = function() strip.set("rows", i) end }
			end
			list[1] = { text = "Map", info = true, keep = true, choice = ways }
			list[2] = { text = "Rows", info = true, keep = true, choice = rows }
			for _, def in ipairs(STRIP.SIDES) do
				local row = strip.sides[def[1]]
				list[#list + 1] = { text = def[2] .. " side bar", keep = true, on = row.Value, disabled = not row.Enabled(),
					click = function() strip.set(def[1], not row.Value()) end }
			end
			list[#list + 1] = keep:Item()
			return list
		end
		bar.menu = UI.MenuButton(bar, { plate = true, height = M.ROW, items = Items,
			menu = { align = "RIGHT", foot = function() return strip.why or map.why end } })
		bar.menu:SetLabel("Bars and map")
		bar.menu:SetPoint("RIGHT")
		function bar:Find(search)
			search:SetParent(self)
			search:ClearAllPoints()
			search:SetPoint("LEFT")
			search:SetPoint("RIGHT", self.menu, "LEFT", -M.BETWEEN, 0)
			search:SetHeight(M.ROW)
			if search.FitHint then search:FitHint() end
		end
	end
	bar.map, bar.strip, bar.keep, bar.tight = map, strip, keep, tight
	function bar:Refresh(any)
		local can = any and Con.LOW[Con.Base(style())] ~= nil or false
		map.can, map.why = can, not can and (any and P.KEYS_LINE.map or P.KEYS_LINE.pick) or nil
		map:EnableMouse(not can)
		label:SetAlpha(can and 1 or GAL.DIM)
		seg:SetAlpha(can and 1 or GAL.DIM)
		for _, b in ipairs(seg.buttons) do b:EnableMouse(can) end
		seg:Refresh()
		strip:Refresh()
	end
	return bar
end

-- The page of layout cards. The cards scroll inside `height`. Call f:Fit(height) when the window changes size. The
-- search goes next to the tabs (parent.strip) if there's room, else in the row above the cards.
function P.Section(parent, width, height)
	local L = ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	f.host = parent.room
	local tall = height or M.TALL
	f:SetSize(width, tall)

	-- Whether one of our layouts is picked. The row above the cards only works on those.
	local function Ours()
		local game = P.Trying()
		return (game == nil or game.style ~= nil) and (L.IsActive() or K.own ~= nil)
	end
	local keys = P.KeepKeys(f, function(keep) P.Choose("keys", keep) end)
	local strip = P.BarsStrip(f, P.BarsShown, P.Bars, P.SideThere, function()
		if not Ours() then return P.KEYS_LINE.pick, true end
		return P.BarsLocked()
	end, P.BarsSided)
	local ways = P.WaysBar(f, width, function() return Picks().style end, function(style) P.Choose("style", style) end, strip, keys, parent.strip)
	ways:SetPoint("TOPLEFT")
	local top = ways:GetHeight() + M.UNDER
	local beside = not ways.tight and parent.strip ~= nil

	local Y = P.YOURS
	local first, games = P.FirstCards(function() return L.Previewing() and K.was ~= nil end)
	local gallery = P.Gallery(f, width, max(1, tall - top), { head = not (beside or ways.tight), keep = first, keys = KeysAbout,
		designs = P.Offers,
		differs = function(id) return P.Differs(id, Console.Latest(id), L.Designs.Of(id)) end,
		earlier = function(id) P.Choose("style", L.Style(), Console.Rev(id) - 1) end,
		pick = function(picked)
			-- Clicking the card you came from takes you back.
			local was = L.Previewing() and K.was and K.was.card
			if was and (picked == Y.id or Console.Base(was) == Console.Base(picked)) then return P.Back() end
			if picked == Y.id then return end
			if games[picked] then return P.TryGame(games[picked]) end
			P.Choose("style", picked, Console.Latest(picked), true)
		end })
	gallery:SetPoint("TOPLEFT", 0, -top)
	if beside then UI.GallerySearchOnTabs(gallery, f, parent.strip, width, parent.above) end
	if ways.tight then ways:Find(gallery.search) end
	f.gallery, f.ways, f.keys, f.strip = gallery, ways, keys, strip

	function f:Fit(room)
		if room == tall then return end
		tall = room
		self:SetHeight(room)
		gallery:Fit(max(1, tall - top))
	end
	function f:Choose(field, value) P.Choose(field, value) end

	f.Refresh = P.OnNowOnce(function()
		local p = Picks()
		-- Highlight the card you're trying, or else the first one: the layout you're on. "In use" stays on the first.
		local held, trying = L.Previewing(), P.Trying()
		-- Only take the picture for "Yours" while your own screen is up.
		if not held and not L.Wearing() then
			f.live = P.Blocks.Live(f.live)
			gallery:Live(f.live, UIParent:GetWidth(), UIParent:GetHeight())
		end
		gallery:Check()
		gallery:Again(Y.id)
		gallery:Set((held or K.own ~= nil) and (trying and trying.id or p.style) or Y.id, Y.id)
		gallery:Designs()
		gallery:Keys()
		gallery:Draw(p.size, Step(p), P.From(), p.keys and not P.HoldsKeys(p.style) and P.Gained(p.bars) or nil)
		gallery:SetAlpha(InCombatLockdown() and GAL.DIM or 1)
		local ours = Ours()
		ways:Refresh(ours)
		keys:Tell(KeysAbout(), ours and p.style or nil, p.keys)
		if not K.telling then P.Ask() end   -- P.Refresh does it once for all sections
	end)

	f:SetScript("OnHide", Leave)
	-- If you leave the page from another tab, this section is already hidden and gets no OnHide.
	if parent.room then parent.room:HookScript("OnHide", Leave) end
	sections[#sections + 1] = f
	return f
end

-- The tab with the size cards.
function P.SizeSection(parent, width)
	local L = ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	f.host = parent.room
	local sizes = P.Sizes(f, width, { pick = function(size) P.Choose("size", size) end })
	sizes:SetPoint("TOPLEFT")
	f:SetSize(width, sizes:GetHeight())
	f.sizes = sizes
	function f:Refresh()
		local p = Picks()
		sizes:Set(p.size, L.IsActive() and L.Size() or nil, InCombatLockdown())
		sizes:Draw(p.style, p.grow, P.From())
	end
	f:SetScript("OnHide", Leave)
	sections[#sections + 1] = f
	return f
end

-- The button that puts every piece back (P.Fresh).
function P.ResetSection(parent, width)
	local L = ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	f.host = parent.room
	f:SetSize(width, M.RESET)
	local apply = UI.Button(f, "Put it back", M.RESET_W, function() P.Fresh() end)
	apply:SetHeight(M.RESET)
	apply:SetPoint("TOPLEFT")
	local words = UI.Text(f, "Puts every piece of your layout back to its place and size. Your version is kept with your layouts, as Custom.", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", apply, "TOPRIGHT", M.RESET_GAP, 2)
	words:SetWidth(width - M.RESET_W - M.RESET_GAP)
	words:SetWordWrap(true)
	f.apply, f.words = apply, words
	function f:Refresh()
		local can = L.IsActive() and not InCombatLockdown()
		apply:SetAlpha(can and 1 or GAL.DIM)
		apply:EnableMouse(can)
	end
	f:SetScript("OnHide", Leave)
	sections[#sections + 1] = f
	return f
end

function P.Refresh()
	K.telling = true
	for _, section in ipairs(sections) do
		if section:IsVisible() then section:Refresh() end
	end
	K.telling = nil
	P.Ask()
end
Shy.HubBar("screen", P.Bar)

-- The page's cards and buttons are off in combat.
do
	local fights = CreateFrame("Frame")
	fights:RegisterEvent("PLAYER_REGEN_DISABLED")
	fights:RegisterEvent("PLAYER_REGEN_ENABLED")
	fights:SetScript("OnEvent", function(_, event)
		-- Layout.Wear drops a pick it's still applying when combat starts, so forget it here too.
		if event == "PLAYER_REGEN_DISABLED" then K.own = nil end
		if #sections > 0 then P.Refresh() end
	end)
end
