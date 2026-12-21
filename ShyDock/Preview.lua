-- Preview of the arranged screen.
--   P.Section(parent, width)           the Screen room's console: the layouts as cards and the size, worn as you
--                                      pick them while the console is in use
--   P.Gallery(parent, width, height, opts)   the layouts to pick from: a card each by category, found as you type
--   P.Sizes(parent, width, opts)       the sizes to pick from: a card each, the layout picked drawn at it
--   P.Blocks                           a screen as flat blocks, a planned layout's or the one in front of you
--   P.Stage(parent, width, opts)       the drawing alone: S:Draw(size, style, grow, vessel), S.holder (the setup page's
--                                      picture); opts.focus = "vessel" draws the cooldown manager alone, large, `opts.height`
--                                      tall (Picker.lua), opts.mini a thumbnail of it (no names, no flap); `vessel` is a
--                                      choice of its scale and bars' side to draw; opts.look = function() -> look
--                                      dresses every housing drawn in that look (a setup plan's pick), else the theme's
--   P.BarsDrawing(parent, dot, gap)    a small drawing of a bars step: f:Paint(have, want)
-- The drawing is a screen-sized frame scaled down, so pieces are placed in
-- screen units straight from Layout.Plan and Layout.Cockpit. The cooldown manager
-- is drawn by Picker.lua (ns.Vessel.DrawOn) with the stage's tools (S.tools).

local ADDON, ns = ...
local T = ns.T
local UI, Skin, Theme, Console = Shy.UI, Shy.Skin, Shy.Theme, ns.Console
local floor, max, min = math.floor, math.max, math.min
local C = UI.colors

local P = {}
ns.Preview = P

-- A drawing's plan inputs (`all`, Layout.Shown's) with a row of cooldowns the character has nothing in yet (none
-- learned, or the row never seen in a fight) given a few of your class's cooldowns (Picker.lua draws their
-- pictures), or plain tiles: the vessel's drawing asks how big your cooldowns should be, and an empty plate can't
-- say. Returns `all`.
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

P.NAMES ={ compact = "Compact", roomy = "Roomy", grand = "Grand" }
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
-- The layouts as they are named in a sentence.
P.STYLE_NAMED = { console = "Bridge", flanks = "Side Racks", open = "Open Floor", stack = "Bar Stack", horizon = "Horizon",
	hearth = "Hearth", throwback = "Throwback", center = "Heads Up", wings = "Wings", zen = "Zen", twin = "Twin Decks",
	healer = "Huddle", healerside = "Sideline", lifeline = "Lifeline", tank = "Bulwark", tavern = "Tavern",
	porch = "Porch", compass = "Compass", duel = "Duel", spine = "Spine", bookends = "Bookends", minimal = "Minimal",
	fineline = "Fine Line" }
-- A way is named as its layout is (Console.BASE).
for way, base in pairs(ns.Console.BASE) do
	P.STYLES[way] = P.STYLES[way] or P.STYLES[base]
	P.STYLE_NAMED[way] = P.STYLE_NAMED[way] or P.STYLE_NAMED[base]
end
-- The categories they are offered in, by what you'd look for: { its name, its layouts }. Every layout is in one.
P.STYLE_ROWS = {
	{ "Along the bottom", { "console", "bookends", "flanks", "open", "stack", "horizon", "fineline", "porch", "throwback",
		"compass", "tavern" } },
	{ "Around you", { "center", "duel", "spine", "wings", "zen", "minimal" } },
	{ "Split down the middle", { "hearth", "twin" } },
	{ "Healing and tanking", { "healer", "healerside", "lifeline", "tank" } },
}
-- A layout that fits this screen but is tight on it (Parts.Tight): its card's words, and why.
P.TIGHT = { short = "Tight on this screen",
	quests = "Your quests get little room on this screen. Making everything smaller helps.",
	pieces = "Some pieces overlap on this screen. Making everything smaller helps." }
local STYLE_WORDS = {
	console = "Chat, your bars and the meter run together along the bottom.",
	bookends = "Chat, your bars and the meter in one band, with a tall side bar at each end.",
	flanks = "Your bars in the middle with a tall side bar either side. Chat and the meter keep the corners.",
	open = "Your side bars sit on low shelves at both ends, as big as your other bars.",
	stack = "Your side bars stack as rows over your bars in one tall block. You and your target stand at its ends.",
	horizon = "Everything in one low line along the floor, so you see the most of the world.",
	hearth = "The map sits in the middle of the floor, with your bars either side.",
	fineline = "Two rows of bars and a slim chat. Your party sits between you and your target.",
	throwback = "You and your target in the top left, two bars up the right side. The way it all began.",
	center = "Your frames sit either side of your character, with your bars under your feet.",
	wings = "A slim column down each side with a tall bar inside it. Chat and your group on the left, the map, quests and meter on the right.",
	zen = "One quiet line: you, your main bar, your target. Point at it and the rest opens out to both sides.",
	minimal = "One bar under your feet and your frames close beside you. Point at it and the rest opens up and out.",
	twin = "Your cooldowns sit in the middle of the floor, with a block of bars either side.",
	healer = "Your group sits in a row right under your character. Your frames stand at its ends.",
	healerside = "Your group stands left of your character, where many healers keep it.",
	lifeline = "Your group stands on chat, bottom left. Your bars stay on the floor.",
	tank = "Your party beside you, the threat list beside your target.",
	tavern = "Two chats. General and whispers on the left, party and combat on the right.",
	porch = "A bar runs along the top of chat and another along the meter. You and your target sit on them.",
	compass = "Your map moves to the top left with your group under it. Quests keep the top right.",
	duel = "You and your target stand face to face, each with a side bar hanging under the frame.",
	spine = "Your cooldowns lift to your feet with your frames at their ends. One bar stays, and the rest shows when you point at it.",
}
P.STYLE_WORDS = STYLE_WORDS
-- A layout in a few words, for under its picture: what sets it apart. Eighteen letters at most: never cut short.
P.STYLE_SHORT = {
	console = "One joined band", bookends = "Tall bars at ends", flanks = "Tall side bars", open = "Shelves either end",
	stack = "One tall stack", horizon = "One low line", hearth = "Map in the middle",
	fineline = "Party in between", minimal = "One bar, that's it",
	throwback = "As it all began", center = "Frames beside you", wings = "A column each side", zen = "One quiet line",
	twin = "Two mirrored decks", tavern = "Two chat windows",
	healer = "Group under you", healerside = "Group left of you", lifeline = "Group on chat", tank = "Party and threat",
	porch = "Bars on the roofs", compass = "Map top left", duel = "Bars under frames", spine = "Cooldowns up close",
}
-- A layout's ways (Console.LOW), as its Map choice names them.
P.WAYS = {
	map = { { "top", "Top right" }, { "low", "Bottom right" } },
}

-- What a layout does with each big piece, as short facts to list and to search: the map, your frames, your group,
-- the bars, the threat meter, who it is for. Read off the layout's own table (Console.ROLE), so they can't drift.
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
-- More words a layout is found by, beside its name, its line, its row and its facts.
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

-- A layout's words by design (Console.DESIGNS, by number). The tables above say the newest. An earlier design says
-- the words that were its own: line, short, search, facts.
--   differs   what the design changes from the one before, on the bar while you preview it
--   back      what going back to it changes
-- One line each, 46 letters at most: the bar never wraps.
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
		{ differs = "Two rows of bars. None down the right edge." },
	},
}
-- What the picker says of a design: on a card, on its quiet button, on the bar while one is previewed.
P.DESIGN = { new = "New design", earlier = "Earlier design", tip = "New design: %s",
	newer = "You're previewing the new %s.", older = "You're previewing the earlier %s." }

-- What a layout is filtered by in the search ("bars:1", "role:healer", "map:low"): a field each, its words. Read off
-- the layout's own tables, so they can't drift. Kept cards have none.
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
		screen = fits and (fits.wide and "wide big" or "tall big") or TAGGED.small[style] and "small" or "any",
	}
	local G = role and role.group
	out.group = not G and "top left"
		or G.under and TAGGED.group.under or G.left and TAGGED.group.left or G.corner and TAGGED.group.corner
		or G.over and (G.over == "chat" and TAGGED.group.over or "meter right")
		or G.low and TAGGED.group.low or "left side"
	-- (Read only while your keys can be laid out: P.TagNames.)
	out.keys = wears.rows >= 3 and wears.left and wears.right and "yes ready" or "no"
	tags[style] = out
	return out
end
-- The fields a search filters by now: "keys" too while ShyKeys is there to lay your keys out.
local KEYS_TAGS = {}
for i, field in ipairs(P.TAGS) do KEYS_TAGS[i] = field end
KEYS_TAGS[#KEYS_TAGS + 1] = "keys"
function P.TagNames()
	return Shy.Keys ~= nil and KEYS_TAGS or P.TAGS
end

local DIM, ACCENT = C.dim, Theme.Accent

-- What the bars come to, said in a line: with `grow`, the step the abilities call for.
local COUNT = { "One bar", "Two bars", "Three bars" }
function P.BarsWords(grow)
	if not grow then return "You get every bar from the start: three rows and both side bars." end
	local L = ns.Layout
	local step = L.STEPS[L.GrowStep()]
	local sides = step.sides > 1 and "both side bars" or "a side bar for food and potions"
	return COUNT[step.rows] .. " and " .. sides .. " for now, and more as you learn abilities."
end

-- The pieces: the planned screen as Parts.lua lists it. cockpit = false leaves the cockpit out. With them
-- the column down from the top's middle, every piece of it in its place (Shy.Top).
local function Pieces(g, now, cockpit)
	local c = cockpit ~= false and ns.Layout.Cockpit(now) or nil
	local skin = Shy.addons.Skin
	local stand = skin and skin.StandPiece and skin:StandPiece() or nil
	local threat = Shy.addons.Threat
	local farm = Shy.addons.Farm
	-- (the top's plan kept between drawings: nothing made while nothing changed)
	P.top = P.top or {}
	return ns.Parts.List(g, now, c, { deck = T.db.deck, arrange = T.db.arrange, top = Shy.Top and Shy.Top.Plan(true, P.top) or nil,
		stand = stand, threat = threat and threat.Piece and threat:Piece() or nil, farm = farm and farm.Piece and farm:Piece() or nil })
end
P.Pieces = Pieces

-- The stage: the scaled drawing

-- (The picture's colors are the core's, shared by every picture of the screen in blocks: UI.GALLERY.PICTURE.)
local FIELD = UI.GALLERY.PICTURE.field             -- under the backdrop
-- The backdrop the pieces stand on: one deep slate, flat, so the pieces stand clear of it.
local BACKDROP = UI.GALLERY.PICTURE.ground
local WELL = C.track                               -- bar track
local MAP = { 0.09, 0.14, 0.15 }                   -- minimap face
local GEM = { 0.20, 0.23, 0.29 }                   -- placeholder icon
local HEALTH = UI.SCENE.health
local POWER = { ROGUE = Theme.POWER[3], WARRIOR = Theme.POWER[1] }   -- energy, rage
local MANA = Theme.POWER[0]
local HOUSING = { cap = true, facets = false, line = false, brackets = UI.BRACKET_SIZE }   -- housing and racks
local WING = { cap = true, title = UI.HEAD_STRIP, facets = false }             -- pieces with a header
P.COLORS ={ HEALTH = HEALTH, POWER = POWER, MANA = MANA, GEM = GEM }   -- for the vessel's drawing (Picker.lua)
-- The bags drawn open: slots across and down, a slot's size, the gap, the pad round them, the seam before the column.
local BAG = { across = 8, down = 4, size = 34, gap = 4, pad = 10, seam = 13 }
local FAINT = 0.5                                  -- a piece that comes and goes, drawn where it would stand
-- A screen told in blocks (S:Blocks): each kind of piece a flat shape in a color of its own, so a thumbnail tells
-- them apart. { its color, its strength }; line: its outline alone (what is words on the screen, or shows only now
-- and then); track: a bar, filled over a track that strong. SMALL: a small frame beside a big one.
local INK = UI.GALLERY.PICTURE.ink
-- The bars' color in a picture: the accent. Where that reads as your target's red or your own green (a red or a green
-- theme), the text's light instead, so no two kinds of block share a color. NEAR: how close two hues are to clash,
-- in sixths of the wheel; GREY: an accent with less color than this clashes with nothing.
local CLASH = { NEAR = 0.6, GREY = 0.15 }
local function Hue(r, g, b)
	local hi, lo = max(r, g, b), min(r, g, b)
	if hi - lo < CLASH.GREY then return nil end
	local d = hi - lo
	if hi == r then return ((g - b) / d) % 6 end
	if hi == g then return (b - r) / d + 2 end
	return (r - g) / d + 4
end
local function Clashes(hue, other)
	local theirs = Hue(other[1], other[2], other[3])
	local apart = theirs and math.abs(hue - theirs)
	return apart ~= nil and min(apart, 6 - apart) < CLASH.NEAR
end
local function BarsInk()
	local r, g, b = ACCENT()
	local hue = Hue(r, g, b)
	if hue and (Clashes(hue, C.bad) or Clashes(hue, HEALTH)) then return C.text[1], C.text[2], C.text[3] end
	return r, g, b
end
local STRONG = UI.GALLERY.PICTURE.strong   -- (the kinds every picture of the screen shares, at the core's strengths)
local BLOCK = {
	bars = { BarsInk, STRONG.bars }, sides = { BarsInk, 0.6 },
	you = { HEALTH, STRONG.you }, target = { C.bad, STRONG.target }, group = { MANA, STRONG.group },
	chat = { { 0.36, 0.48, 0.68 }, 0.8 }, meter = { { 0.56, 0.45, 0.68 }, 0.8 },
	map = { { 0.16, 0.62, 0.6 }, 0.95 },
	quests = { INK, 0.55, line = true }, guide = { INK, 0.22 },
	buffs = { { 0.88, 0.8, 0.5 }, 0.6 }, cooldowns = { { 0.86, 0.88, 0.94 }, 0.7 },
	xp = { ACCENT, 0.95, track = 0.22 },
	pet = { INK, 0.2 }, deck = { INK, 0.55, line = true }, threat = { INK, 0.55, line = true },
	focus = { INK, STRONG.focus }, farm = { INK, 0.4, line = true }, window = { INK, STRONG.window },
	SMALL = 0.62,
	-- A bar your keys add to a layout's own: in gold, so the layout as designed still reads in the accent.
	ADDED = C.alert,
}
-- The kinds a legend names, in its order.
P.LEGEND = { { "bars", "Bars" }, { "you", "You" }, { "target", "Target" }, { "group", "Group" }, { "chat", "Chat" },
	{ "meter", "Meter" }, { "map", "Map" }, { "quests", "Quests" } }
local HIDDEN = 0.18                                -- a bar shown only while you point at the bars, and its housing

-- The bars a drawing is asked for, as Layout takes them (L.StepOf): one table a combination, so a drawing knows
-- what it shows by the table itself and nothing is made per ask.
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
-- A layout's own bars (Console.Wears): what its picture is drawn with until you pick it and change them.
-- (Kept by the design worn: another design of the layout has bars of its own.)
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

-- A design worn (Console.Wear): the layout's words are that design's, and what was read off its tables is read again.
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
	-- (Facts said by hand are a design's own. The rest are read off its tables: P.Facts.)
	FACTS[base] = said.facts or latest and new.facts or nil
	tags[base] = nil
	for way, of in pairs(Console.BASE) do
		if of == base then FACTS[way], tags[way] = nil, nil end
	end
end)
-- What a design changes, in a line: from the one before it, or going back to it from a later one. rev: the design
-- being put on; had: the one it takes the place of.
function P.Differs(style, rev, had)
	local words = P.DESIGN_WORDS[Console.Base(style)]
	local said = words and words[rev]
	return said and (rev > had and said.differs or rev < had and said.back) or ""
end

-- Your keys (ShyKeys) stand on every bar: three rows and both side bars.
P.KEYED = P.Steps(3, true, true)
-- Does a layout as designed hold your keys?
function P.HoldsKeys(style)
	return P.Worn(style) == P.KEYED
end
-- The bars your keys add to `base` (a P.Steps table), to mark in a picture. nil when they add none.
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
-- A layout's own bars said in words: "one row and no side bars".
local SAID = { rows = { "one row", "two rows", "three rows" }, sides = { [0] = "no side bars", "one side bar", "both side bars" } }
function P.BarsSaid(step)
	local rows = step.bar3 and 3 or step.bar2 and 2 or 1
	return SAID.rows[rows] .. " and " .. SAID.sides[(step.right and 1 or 0) + (step.left and 1 or 0)]
end
-- The bars a layout picked comes with (Console.Carry). to: the layout; now: a P.Steps table; set: what you set by
-- hand (Console.SetByHand), fitted to the room the layout has at `size` (P.SidesFit).
function P.Carried(to, now, set, size)
	local rows, left, right = Console.Carry(to, now.bar3 and 3 or now.bar2 and 2 or 1, now.left, now.right, set)
	right, left = P.SidesFit(size, to, rows, P.From(), right, left)
	return P.Steps(rows, right, left)
end
-- What you set by hand on `style` with the bars `now` (a P.Steps table). A side bar the rows left no room for was
-- not set by hand: it comes back with more rows.
function P.SetByHand(style, now, size)
	local rows = now.bar3 and 3 or now.bar2 and 2 or 1
	local set = Console.SetByHand(style, rows, now.left, now.right)
	local right, left = P.SidesFit(size, style, rows, P.From(), true, true)
	if not right or not P.Sided(style) then set.right = nil end
	if not left or not P.Sided(style) then set.left = nil end
	return set
end

-- ShyKeys as the pickers use it: whether your keys are laid out, and laying them out or putting them back from a
-- click. Without ShyKeys nothing here does anything.
P.Keys = {}
-- What the mark on a layout that holds your keys means, in its card's hover.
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
-- -> true, or false and why ("combat", "macros", "off") with what Lay said of the room for its macros.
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
-- A refusal said in chat: a fight, or no room for the keys' macros.
function P.Keys.Say(why, space)
	if why == "combat" then
		T:Print("you can change your keys once the fight is over.")
	elseif why == "macros" and space then
		T:Print(("your keys need room for %d more macros. Delete some you don't use, then try again."):format(space.short))
	end
end

-- A screen as blocks, from any source: a plain list a stage draws (S:Blocks), each { l, b, r, t, kind = } in screen
-- units, x from the screen's middle and y up, with list.n of them.
--   P.Blocks.Plan(g, now, c, out) -> list, wide, tall      a planned layout (Layout.Plan's, its cockpit)
--   P.Blocks.Planned(size, style, bars) -> list, wide, tall   the same, planned here
--   P.Blocks.Live(out) -> list, wide, tall                 the screen as it stands: the frames on it, measured now
-- `out`: the list to fill. None: Plan fills one list of its own again and again (draw it before the next), Live
-- makes a new one (a picture to keep).
-- THREAT, FARM: a piece drawn where it would stand while its addon is off, so a layout's picture shows what the
-- layout is about (a planned layout's only). TO: a planned piece's kind as a block's. COLOR: a frame's by its color.
-- GAME: the game's frames by kind. BOX: the family's pieces by their HUD id; LESSER: the small ones of those;
-- PALE: the ones that come and go. WHOLE: a frame that much of the screen is no piece.
P.Blocks = {}
local BLOCKS = {
	scratch = { n = 0 }, with = {}, seen = {},
	THREAT = { id = "sample", width = 220, head = 31, row = 29, rows = 6, height = 31 + 6 * 29, scale = 1 },
	FARM = { id = "sample", width = 220, height = 120, scale = 1 },
	TO = { chat = "chat", deck = "deck", xp = "xp", petbar = "pet", threat = "threat", map = "map", guide = "guide",
		objectives = "quests", menu = "window", bags = "window", farm = "farm" },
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
		["shyquest-objectives"] = "quests", ["shydock-deck"] = "deck", ["shydock-shell"] = "cooldowns",
		["shyskin.meter"] = "meter", ["shychat.second"] = "chat" },
	LESSER = { ["shyframes-pet"] = true, ["shyframes-targettarget"] = true, ["shyframes-focus"] = true },
	PALE = { ["shybuffs-debuffs"] = true },
	WHOLE = 0.9,
	-- A picture of one of the game's own layouts (P.Blocks.Game). LAID: the frames drawn where the layout anchors
	-- them. BASE: the main bar. STACK: the rows the game stacks over it, in the game's order, each with the step it
	-- shows by (P.Steps). SIDES: the bars at the screen's right, the outer one first, and SIDE_GAP between them.
	-- DEEP: how many frames an anchor is followed through.
	LAID = { { "map", "MinimapCluster" }, { "you", "PlayerFrame" }, { "target", "TargetFrame" }, { "chat", "ChatFrame1" },
		{ "quests", "ObjectiveTrackerFrame" }, { "buffs", "BuffFrame" }, { "window", "MicroMenuContainer" },
		{ "window", "BagsBar" } },
	BASE = "MainActionBar",
	STACK = { { "MultiBarBottomRight", "bar3" }, { "MultiBarBottomLeft", "bar2" } },
	SIDES = { { "MultiBarRight", "right" }, { "MultiBarLeft", "left" } },
	SIDE_GAP = 5, DEEP = 4, rects = {},
}

-- The next block of a list, its tables used again.
local function Block(out, kind, l, b, r, t)
	local n = out.n + 1
	local block = out[n]
	if block then
		block.faint, block.outline, block.small, block.apart, block.share, block.added = nil, nil, nil, nil, nil, nil
	else
		block = {}
		out[n] = block
	end
	out.n = n
	block[1], block[2], block[3], block[4], block.kind = l, b, r, t, kind
	return block
end

-- added: the bars to mark as your keys' ({ bar2, bar3, right, left }, P.Gained's), or nil.
function P.Blocks.Plan(g, now, c, out, added)
	out = out or BLOCKS.scratch
	out.n = 0
	local role = g.role
	local reveal, fights = role and role.reveal, role and role.combat
	-- The bars: a strip a row; a row shown only while you point at the bars as its outline.
	local w, x = g.width / 2, g.x or 0
	for _, bar in ipairs(g.stacked) do
		local y = g.rows[bar]
		local block = Block(out, "bars", x - w, y, x + w, y + g.button + g.gap)
		block.apart, block.outline = true, reveal and bar ~= "main" or nil
		block.added = added and added[bar] or nil
	end
	-- The pieces, as Parts.lua lists them. The threat meter stands in every picture: yours where you have one, else
	-- a sample.
	local with = BLOCKS.with
	local threat = Shy.addons.Threat
	with.deck, with.arrange = T.db.deck, T.db.arrange
	with.threat = threat and threat.Piece and threat:Piece() or BLOCKS.THREAT
	local list = ns.Parts.List(g, now, c or nil, with)
	out.tight = ns.Parts.Tight(list)
	-- (The sample threat meter takes no room on your screen: judged again without it.)
	if out.tight and with.threat == BLOCKS.THREAT then
		with.threat = nil
		out.tight = ns.Parts.Tight(ns.Parts.List(g, now, c or nil, with))
	end
	local party   -- the party's or the raid's outline: the cells in it are the group's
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
			-- (A rack's side by where it stands: left of the screen's middle is the left bar's.)
			block.added = added and added[l + r < 0 and "left" or "right"] or nil
		elseif kind == "xp" then
			Block(out, "xp", l, b, r, t).share = part.share
		elseif BLOCKS.TO[kind] then
			Block(out, BLOCKS.TO[kind], l, b, r, t)
		end
	end
	-- The cooldown manager: its box over the bars.
	local box = c and c.rects and c.rects.box
	if box then Block(out, "cooldowns", box[1], box[2], box[3], box[4]) end
	return out, now.screen, now.height
end

-- Whether a layout is tight on this screen at the size in use, with its own bars (Parts.Tight's answer, or nil).
-- Planned once each, and again when what the screen is planned from changes.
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

-- The screen now. Only rects are read, each checked for a secret; what is hidden, secret or off the screen is left
-- out. The family's windows are no part of a layout: left out too.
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
	-- The map: its panel where the family skins it.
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
	-- The family's pieces, and the game's frames it moves: each a plain block unless its kind is known.
	Shy.HUD.Each(function(box)
		if box.window then return end
		local block = Frame(BLOCKS.BOX[box.id] or "window", box.foreign or box)
		if block then block.small, block.faint = BLOCKS.LESSER[box.id], BLOCKS.PALE[box.id] end
	end)
	return out, wide, tall
end

-- One of the game's own layouts as it ships (Layout.Shipped), for its card's picture. Each of the game's frames
-- stands where that layout anchors it: a bar and chat at the size the layout gives them, any other frame at the size
-- it has now. The rows over the main bar are stacked as the game stacks them, and the second side bar stands left of
-- the first. The experience bar isn't drawn. Only read: nothing of the game's is called or moved.
--   P.Blocks.Game(preset, bars, out) -> list, wide, tall   bars: the bars you have on (a P.Steps table; nil: all)
-- nil while the game's layouts can't be read, or none of its frames can be placed.
local function Corner(l, b, r, t, point)
	local x = point:find("LEFT") and l or point:find("RIGHT") and r or (l + r) / 2
	local y = point:find("BOTTOM") and b or point:find("TOP") and t or (b + t) / 2
	return x, y
end
function P.Blocks.Game(preset, bars, out)
	local L = ns.Layout
	local layout = L.Shipped(preset)
	if not layout then return nil end
	out = out or {}
	out.n = 0
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local half, rects = wide / 2, wipe(BLOCKS.rects)
	local function Keep(frame, l, b, r, t)
		rects[frame] = { l, b, r, t }
		return l, b, r, t
	end
	-- A frame's rect as the layout has it, from the screen's bottom left: l, b, r, t, or nil.
	local Rect
	function Rect(frame, depth)
		if frame == UIParent then return 0, 0, wide, tall end
		local known = rects[frame]
		if known then return known[1], known[2], known[3], known[4] end
		if known == false then return nil end
		rects[frame] = false
		local a, entry = L.ShippedAt(layout, frame)
		if not a or depth > BLOCKS.DEEP then
			-- (A frame the layout doesn't place: where it stands now, while it shows.)
			local l, b, r, t = UI.ScreenRect(frame)
			if not l then return nil end
			return Keep(frame, l, b, r, t)
		end
		-- (A frame's own size and its offsets are in its own scale.)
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
	local function Put(kind, l, b, r, t)
		if not l or r <= 0 or l >= wide or t <= 0 or b >= tall then return nil end
		return Block(out, kind, l - half, b, r - half, t)
	end
	local function On(def) return _G[def[1]] ~= nil and (bars == nil or bars[def[2]] == true) end
	for _, def in ipairs(BLOCKS.LAID) do
		local frame = _G[def[2]]
		if frame then Put(def[1], Rect(frame, 0)) end
	end
	-- The rows: the main bar where the layout anchors it, the others over it.
	local base = _G[BLOCKS.BASE]
	local l, b, r, t
	if base then l, b, r, t = Rect(base, 0) end
	if l then
		local main = Put("bars", l, b, r, t)
		if main then main.apart = true end
		local y = t + BOTTOM_ACTION_BARS_SPACER_Y
		for _, def in ipairs(BLOCKS.STACK) do
			local a, entry
			if On(def) then a, entry = L.ShippedAt(layout, _G[def[1]]) end
			local w, h
			if entry then w, h = L.ShippedSize(entry) end
			if w then
				local x = l + (a.bottomBarOffsetX or 0)
				local row = Put("bars", x, y, x + w, y + h)
				if row then row.apart = true end
				if not a.bottomBarExcludeFromStackIncrement then y = y + h + BOTTOM_ACTION_BARS_SPACER_Y end
			end
		end
	end
	local over = 0
	for _, def in ipairs(BLOCKS.SIDES) do
		if On(def) then
			local sl, sb, sr, st = Rect(_G[def[1]], 0)
			if sl then
				Put("sides", sl - over, sb, sr - over, st)
				over = over + (sr - sl) + BLOCKS.SIDE_GAP - RIGHT_ACTION_BAR_DEFAULT_PADDING_X
			end
		end
	end
	-- (Nothing of it could be placed: no picture.)
	if out.n == 0 then return nil end
	return out, wide, tall
end

local function Stage(parent, width, opts)
	opts = opts or {}
	local focus = opts.focus == "vessel"
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local mid = sw / 2
	local holder = CreateFrame("Frame", nil, parent)
	-- A band stage (a layout's picture in the list) shows the screen's bottom band, BAND wide and tall, where
	-- the layouts differ: it is as tall as the band's shape makes it.
	local band = opts.band == true
	local height = focus and (opts.height or 190) or band and floor(width * P.BAND_SHAPE + 0.5) or floor(width * sh / sw + 0.5)
	holder:SetSize(width, height)
	holder:SetClipsChildren(true)
	UI.Skin(holder, FIELD, C.rowEdge)
	local ground = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
	ground:SetPoint("TOPLEFT", 1, -1)
	ground:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Paint(ground, BACKDROP)
	local stage = CreateFrame("Frame", nil, holder)
	stage:SetSize(sw, sh)
	stage:SetScale(width / sw)
	stage:SetPoint("BOTTOMLEFT")

	local S = { holder = holder, stage = stage, focus = focus, mini = opts.mini == true, mid = mid, corner = opts.corner, band = band,
		look = opts.look }
	local frames = {}

	-- The look the drawing's housings wear: a plan's pick, or nil for the theme's.
	function S:Look()
		return self.look and self.look() or nil
	end

	-- A part of the screen fitted to the holder exactly (no margin): a layout's band.
	function S:Band(l, b, r, t)
		local hw, hh = holder:GetWidth(), holder:GetHeight()
		local fit = min(hw / max(1, r - l), hh / max(1, t - b))
		local cx, cy = mid + (l + r) / 2, (b + t) / 2
		self.fit = fit
		stage:SetScale(fit)
		stage:ClearAllPoints()
		stage:SetPoint("BOTTOMLEFT", holder, "CENTER", -cx, -cy)
	end

	-- Focused on the vessel: the stage scaled so the vessel's group at its largest chip size (Picker.lua)
	-- fills the holder (a little past life size at most), so a smaller size draws smaller; centred. k: the vessel's scale in this drawing. A `corner`
	-- stage shows the group's top left corner at life size instead (a look's thumbnail: the rim, the
	-- gems' socket, the light), `corner` being how far down from the group's top its window's top lies.
	-- `fixed`: the stage's scale as an earlier fit had it (the vessel planned again for that scale). Returns
	-- the scale.
	function S:Focus(l, b, r, t, k, fixed)
		local hw, hh = holder:GetWidth(), holder:GetHeight() - (self.inset or 0)   -- inset: a caption band at the top
		local margin = min(12, hh / 10)
		local largest = 1.25 / (k or 1)
		local fit = fixed or min(1.35, (hw - 2 * margin) / max(1, (r - l) * largest), (hh - 2 * margin) / max(1, (t - b) * largest))
		local cx, cy = mid + (l + r) / 2, (b + t) / 2
		if self.corner then
			fit = 1
			cx, cy = mid + l + hw / 2 - 6, t - self.corner - hh / 2
		end
		self.fit = fit
		stage:SetScale(fit)
		stage:ClearAllPoints()
		stage:SetPoint("BOTTOMLEFT", holder, "CENTER", -cx, -cy - (self.inset or 0) / 2 / fit)
		return fit
	end

	-- Place a region at a plan rectangle.
	local function Put(region, l, b, r, t)
		region:ClearAllPoints()
		region:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", mid + l, b)
		region:SetSize(max(1, r - l), max(1, t - b))
		region:Show()
	end

	-- Frames are made once; their textures come from per-frame pools reset on each Draw.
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
	-- slice: one margin, or { left, top, right, bottom }; tile: the art repeats a texel a unit.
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
	-- A wash in `color` from alpha a1 at the top to a0 at the foot, additive when `add`.
	local function Wash(f, color, a1, a0, sub, l, b, r, t, add)
		local tex = Region(f, "wash" .. sub .. (add and "a" or ""), function()
			local made = f:CreateTexture(nil, "ARTWORK", nil, sub)
			made:SetTexture("Interface\\Buttons\\WHITE8x8")
			if add then made:SetBlendMode("ADD") end
			return made
		end)
		local cr, cg, cb
		if type(color) == "function" then cr, cg, cb = color() else cr, cg, cb = color[1], color[2], color[3] end
		tex:SetGradient("VERTICAL", CreateColor(cr, cg, cb, a0), CreateColor(cr, cg, cb, a1))
		Put(tex, l, b, r, t)
		return tex
	end
	-- A picture (a texture file or id) in a frame: an ability's icon as the game shows it.
	local function Picture(f, texture, l, b, size)
		local tex = Region(f, "picture", function() return f:CreateTexture(nil, "ARTWORK", nil, 0) end)
		tex:SetTexture(texture)
		tex:SetTexCoord(unpack(UI.ICON_TRIM))
		tex:SetVertexColor(1, 1, 1, 1)
		Put(tex, l, b, l + size, b + size)
		Art(f, Skin.FRAME, Theme.skin.metal, 1, 1, l, b, l + size, b + size, Skin.FRAME_SLICE)
	end

	-- A housing of the console's make, in the drawing's look; `fill` for one that isn't the HUD's graphite.
	local function Panel(key, level, opts, l, b, r, t, fill)
		local f = Piece(key, level, function(made) UI.Panel(made, opts) end)
		UI.SetFill(f, fill or ns.Graphite)
		UI.SetLook(f, S:Look())
		Put(f, l, b, r, t)
		f:SetAlpha(1)
		return f
	end

	local function Tile(f, l, b, size, alpha)
		Flat(f, C.rowEdge, alpha or 1, 0, l, b, l + size, b + size)
		Flat(f, C.bgHot, alpha or 1, 1, l + 1.5, b + 1.5, l + size - 1.5, b + size - 1.5)
	end
	local function Icon(f, l, b, size)
		Flat(f, GEM, 1, 0, l, b, l + size, b + size)
		Art(f, Skin.FRAME, Theme.skin.metal, 1, 1, l, b, l + size, b + size, Skin.FRAME_SLICE)
	end
	local function Bar(f, color, alpha, l, b, r, t, share)
		Flat(f, WELL, 1, 0, l, b, r, t)
		Art(f, Skin.HATCH, color, alpha, 1, l + 1, b + 1, l + 1 + (r - l - 2) * (share or 1), t - 1)
	end
	local LINES = { 0.9, 0.55, 0.75, 0.4, 0.8, 0.6 }
	local function Lines(f, l, b, r, t)
		local y, i = t - 12, 0
		while y - 5 > b and i < #LINES do
			i = i + 1
			Flat(f, DIM, 0.28, 0, l, y - 5, l + (r - l) * LINES[i], y)
			y = y - 16
		end
	end
	-- A ShyFrames unit frame; `k` fades it (a frame drawn only to show where it would stand).
	local function Plate(f, l, b, r, t, color, k)
		k = k or 1
		local h = t - b
		Flat(f, C.border, k, 0, l, b, r, t)
		Flat(f, WELL, k, 1, l + 1, b + 1, r - 1, t - 1)
		Art(f, Skin.HATCH, color, 0.9 * k, 2, l + 3, b + h * 0.40, r - 3, t - 5)
		Art(f, Skin.HATCH, DIM, 0.55 * k, 2, l + 3, b + 3, r - 3, b + h * 0.34)
		Flat(f, ACCENT, k, 3, l + 2, t - 3, r - 2, t - 1)
	end

	S.tools = { Put = Put, Piece = Piece, Region = Region, Flat = Flat, Art = Art, Panel = Panel, Tile = Tile, Icon = Icon, Bar = Bar,
		Wash = Wash, Picture = Picture }

	-- A drawing is laid once and kept. Shows: it stands as asked already (from: P.From, what it is planned from
	-- besides the choice; the bars by the table itself, P.Steps); Lay: laid for it. One asked for what it shows is
	-- left as it is, at a showing too. planner: Layout.Planner's, for a flat drawing with its bars given (the
	-- screen measured once for many drawings). added: the bars marked as your keys' (P.Gained's), a flat drawing's.
	local sign = {}
	function S:Shows(size, style, grow, from, added)
		return self.shows == true and sign[1] == size and sign[2] == style and sign[3] == grow and sign[4] == from
			and sign[5] == added
	end
	function S:Lay(size, style, grow, from, planner, added)
		if band and planner and (grow == "all" or type(grow) == "table") then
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
	-- size, style: the console's, or nil for the one in use. grow: draw the
	-- bars of the step the abilities call for (see Layout.Plan). vessel: the
	-- cooldown manager's scale and bars' side to draw, or nil for the ones in use.
	-- drawer: the menu in a drawer (tucked, as a setup leaves it) or not; nil for as it is.
	-- bags: where the bag buttons are, "screen" (their row under the menu's) or "window" (ShyBags' column);
	-- nil for as they are. look: that choice is being looked at, so the drawer is drawn out, and for
	-- "window" the bags are drawn open with their column.
	function S:Draw(key, style, grow, vessel, drawer, bags, look)
		local L = ns.Layout
		Clear()
		local g, now = L.Plan(key, true, style, grow)
		if vessel then now.vessel = vessel end
		if drawer ~= nil then now.drawer, now.tucked = drawer, drawer end
		if bags ~= nil then L.WithBags(now, bags == "screen") end
		if look then now.tucked = false end
		local c = L.Cockpit(now)
		local half = now.screen / 2
		if focus and ns.Vessel and ns.Vessel.DrawOn then
			-- The vessel with everything it has showing, the cooldowns that wait for a fight and the cast
			-- bar's row too: one state, planned and drawn, so every piece stands in the plate and nothing is
			-- planned where another will come.
			local all = P.Sampled(L.Shown(now, true))
			local function Show(plan, fixed)
				local l, b, r, t = ns.Vessel.DrawOn(self, plan, all)
				if self.corner then
					local bx = plan.rects.box
					l, b, r, t = bx[1], bx[2], bx[3], bx[4]
				end
				return self:Focus(l, b, r, t, plan.scale, fixed)
			end
			-- The drawing is the vessel planned for the drawing: once to learn the scale it is shown at, then
			-- again on that scale's own pixels (the stage's and the page's), so a small vessel's paddings and
			-- icons are whole pixels like the real one's, never a big one shrunk.
			local fit = Show(L.Cockpit(all))
			local own = (now.ppu or 1) * fit * holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
			if math.abs(own - (now.ppu or 1)) > 0.001 then
				Clear()
				all.ppu = own
				Show(L.Cockpit(all), fit)
			end
			return
		end

		if band and P.Blocks then
			self:Blocks(P.Blocks.Plan(g, now, c))
			return
		end

		-- Every piece as Parts.lua lists it, each kind drawn its way: the panels (chat, the meter, the
		-- housing, the racks, the minimap, the guide and the objectives) are frames of their own with
		-- the console's art; the rest (buttons, plates, icons, cells) are textures in one frame over them.
		local loose = Piece("loose", 3)
		Put(loose, -half, 0, half, sh)
		local FILL = { health = HEALTH, bad = C.bad, mana = MANA }
		local share = { 1, 0.78, 0.6, 0.41 }   -- the meter's bars
		local parts = Pieces(g, now)
		-- What comes and goes is drawn faint: in a layout that reveals its bars (the minimal one) every bar but the main
		-- one, with its housing and the racks; in one whose meter shows only in a fight, the meter.
		local fights = g.role and g.role.combat
		local reveal = g.role and g.role.reveal
		local main = g.rows.main
		local function Faint(l, b, r)   -- a button off the main bar: a row over it, or a rack's
			return reveal and (math.abs(b - main) > 0.5 or l < -g.width / 2 - 0.5 or r > g.width / 2 + 0.5)
		end
		for _, part in ipairs(parts) do
			local l, b, r, t, kind = part[1], part[2], part[3], part[4], part.kind
			if part.group then
				-- a labelled outline round smaller pieces: nothing to draw
			elseif kind == "chat" then
				local chat = Panel("chat", 2, WING, l, b, r, t)
				Lines(chat, l + 12, b + 10, r - 12, t - UI.HEAD_STRIP - 6)
			elseif kind == "meter" then
				local meter = Panel("meter", 2, WING, l, b, r, t)
				if fights then meter:SetAlpha(FAINT) end
				local top = t - UI.HEAD_STRIP - 6
				for i = 1, #share do
					local y = top - (i - 1) * 18
					if y - 16 > b + 6 then Bar(meter, ACCENT, 0.85, l + 6, y - 16, r - 6, y, share[i]) end
				end
			elseif kind == "housing" and reveal then
				-- the main bar's housing, and over it the rows' own (Drawers.lua's reveal), faint
				local half = g.width / 2
				local wl, wb, wr, wt = Console.Wrap(-half, main, half, main + g.button)
				Panel("housing", 2, HOUSING, wl, wb, wr, wt)
				if g.shown > 1 then
					wl, wb, wr, wt = Console.Wrap(-half, main + g.lane, half, main + (g.shown - 1) * g.lane + g.button)
					Panel("rows", 2, HOUSING, wl, wb, wr, wt):SetAlpha(HIDDEN)
				end
			elseif kind == "housing" then
				Panel("housing", 2, HOUSING, l, b, r, t)
			elseif kind == "rack" then
				local rack = Panel(l < 0 and "rackLeft" or "rackRight", 2, HOUSING, l, b, r, t)
				if reveal then rack:SetAlpha(HIDDEN) end
			elseif kind == "deck" then
				Panel("deck", 2, HOUSING, l, b, r, t)   -- the pet bar's, of the housing's make
			elseif kind == "tray" then
				Panel("tray", 2, HOUSING, l, b, r, t)
			elseif kind == "pull" and reveal and part.side ~= "top" then
				-- the side bars come with the reveal: no drawer of their own
			elseif kind == "pull" then
				-- a drawer's pull: a steel strip with the accent's light along the edge it hangs from
				Flat(loose, C.border, 1, 1, l, b, r, t)
				Flat(loose, C.hud, 1, 2, l + 1, b + 1, r - 1, t - 1)
				if part.side == "top" then Flat(loose, ACCENT, 0.9, 3, l + 2, b + 1, r - 2, b + 2)
				elseif part.side == "left" then Flat(loose, ACCENT, 0.9, 3, r - 2, b + 2, r - 1, t - 2)
				else Flat(loose, ACCENT, 0.9, 3, l + 1, b + 2, l + 2, t - 2) end
			elseif kind == "button" then
				Tile(loose, l, b, r - l, Faint(l, b, r) and HIDDEN or 1)
			elseif kind == "xp" then
				-- ShyXP's piece: a steel edge round the HUD's graphite, your experience filled in your color
				Flat(loose, C.border, 1, 0, l, b, r, t)
				Flat(loose, C.hud, 1, 1, l + 1, b + 1, r - 1, t - 1)
				-- (share 0: only the line of small facts stands there, nothing to fill)
				if (part.share or 1) > 0 then
					Art(loose, Skin.HATCH, ACCENT, 0.9, 2, l + 1, b + 1, l + 1 + (r - l - 2) * (part.share or 1), t - 1)
				end
			elseif kind == "plate" or kind == "small" then
				Plate(loose, l, b, r, t, FILL[part.color] or HEALTH, part.faint and 0.5 or 1)
			elseif kind == "petbar" then
				local pitch = (r - l) / part.cells
				for i = 0, part.cells - 1 do Tile(loose, l + i * pitch, b, t - b, 0.5) end
			elseif kind == "map" then
				local map = Panel("map", 2, WING, l, b, r, t)
				Flat(map, MAP, 1, 0, l + 4, b + 4, r - 4, t - UI.HEAD_STRIP - 4)
			elseif kind == "buff" then
				-- an icon (its duration line is too small to draw here)
				Icon(loose, l, b, r - l)
			elseif kind == "debuff" then
				Flat(loose, C.bad, 1, 2, l - 2, b - 2, r + 2, t + 2)
				Icon(loose, l, b, r - l)
			elseif kind == "menu" then
				local cell = (r - l) / part.cells
				for i = 1, part.cells do Flat(loose, C.rowEdge, 1, 0, r - i * cell + 1, b, r - (i - 1) * cell - 1, t) end
			elseif kind == "bags" then
				local size = t - b
				for i = 1, part.cells do Tile(loose, r - i * size, b, size - 2) end
			elseif kind == "guide" or kind == "objectives" then
				local panel = Panel(kind, 2, WING, l, b, r, t)
				Lines(panel, l + 12, b + 10, r - 12, t - UI.HEAD_STRIP - 6)
			elseif kind == "extra" then
				-- the slot an extra ability comes up in, over the cockpit: there only while there is one
				Tile(loose, l, b, r - l, FAINT)
			elseif kind == "threat" and not band then
				-- the threat meter at the deck's lower end, there only in a fight: a seam, the mob's line, then its
				-- bars in the threat colors, the holder's full, faint as what comes and goes
				Flat(loose, C.rowEdge, 0.9 * FAINT, 1, l + 3, t - 1, r - 3, t)
				Flat(loose, DIM, 0.28 * FAINT, 0, l + 12, t - 14, l + (r - l) * 0.5, t - 9)
				local THREAT = Theme.THREAT
				local rows = { { 1, THREAT.held }, { 0.86, THREAT.slipping }, { 0.6, THREAT.held }, { 0.45, THREAT.held } }
				local top = t - 20
				for i, row in ipairs(rows) do
					local y = top - (i - 1) * 18
					if y - 16 > b + 6 then Bar(loose, row[2], 0.85 * FAINT, l + 10, y - 16, r - 6, y, row[1]) end
				end
			elseif kind == "farm" and not band then
				-- a farming session in the top left's corner, there only while you farm: its plate, what it made in gold
				-- and an hour in your color, then loot rows (a picture, a name, its worth), faint as what comes and goes
				local k = FAINT
				Flat(loose, C.panel, 0.85 * k, 0, l, b, r, t)
				Flat(loose, ACCENT, 0.9 * k, 1, l + 2, t - 2, r - 2, t - 1)
				Flat(loose, C.alert, 0.7 * k, 0, l + 10, t - 16, l + 10 + (r - l) * 0.24, t - 9)
				Flat(loose, ACCENT, 0.8 * k, 0, r - 10 - (r - l) * 0.2, t - 16, r - 10, t - 9)
				local share = { 0.5, 0.62, 0.42, 0.3 }
				local y = t - 26
				for i = 1, #share do
					if y - 12 < b + 4 then break end
					Tile(loose, l + 10, y - 12, 12, k)
					Flat(loose, DIM, 0.28 * k, 0, l + 28, y - 9, l + 28 + (r - l - 80) * share[i], y - 4)
					Flat(loose, C.alert, 0.45 * k, 0, r - 34, y - 9, r - 10, y - 4)
					y = y - 17
				end
			elseif (kind == "top" or kind == "stand") and part.piece.sample and not band then
				-- A piece of the top's column (or the armor stand): at this size its own picture is a clutter of
				-- small words, so it stands as a plain plaque, the accent's light along its top; one that comes
				-- and goes is drawn faint, one with no picture keeps its room and is left out. A band shows the
				-- screen's foot: nothing of the column.
				local k = part.piece.passing and FAINT or 1
				Flat(loose, C.panel, 0.85 * k, 0, l, b, r, t)
				Flat(loose, ACCENT, 0.9 * k, 1, l + 2, t - 2, r - 2, t - 1)
			end
		end

		-- The bags open, left of the minimap's column over the console: their items, and past a hairline
		-- the column of bag slots, lit.
		if look and bags == "window" then
			local size, gap, pad, seam = BAG.size, BAG.gap, BAG.pad, BAG.seam
			local wide = pad + BAG.across * (size + gap) - gap + seam + size + pad
			local tall = UI.HEAD_STRIP + pad + BAG.down * (size + gap) - gap + pad
			local r = half - Console.CORNER - now.map.width - 2 * Console.SEAM
			local b = ns.Parts.ColumnFloor(g, now)
			local l, t = r - wide, b + tall
			local window = Panel("bags", 4, WING, l, b, r, t)
			for row = 0, BAG.down - 1 do
				local y = b + pad + row * (size + gap)
				for i = 0, BAG.across - 1 do Tile(window, l + pad + i * (size + gap), y, size) end
			end
			local x = r - pad - size
			Flat(window, C.border, UI.RULE.line, 0, x - seam / 2, b + pad, x - seam / 2 + 1, t - UI.HEAD_STRIP - pad)
			for row = 0, BAG.down - 1 do
				local y = b + pad + row * (size + gap)
				Flat(window, ACCENT, 1, 0, x, y, x + size, y + size)
				Flat(window, C.bgHot, 1, 1, x + 2, y + 2, x + size - 2, y + size - 2)
			end
		end

		-- The cockpit (Picker.lua draws it with the stage's tools).
		if ns.Vessel and ns.Vessel.DrawOn then ns.Vessel.DrawOn(self, c, now) end
	end

	-- A screen in blocks: a plain list of shapes, whatever listed them (P.Blocks), fitted to the holder corner to
	-- corner. Each { l, b, r, t, kind = (BLOCK's; any other a plain window), faint =, outline =, small =, apart =,
	-- share = } in screen units, x from the screen's middle and y up, on a screen `wide` by `tall`. faint: it comes
	-- and goes; outline: its outline alone; small: a small frame; apart: a pixel clear of its like over and under
	-- it (a bar's rows); share: how far a bar is filled. A line is a screen pixel wide (`px`).
	function S:Blocks(list, wide, tall)
		Clear()
		self.shows, self.count = nil, list.n or #list
		-- (Whether the layout shown is tight on this screen: told to the card when that changes.)
		if self.tight ~= list.tight then
			self.tight = list.tight
			if self.onTight then self.onTight() end
		end
		local half = wide / 2
		self:Band(-half, 0, half, tall)
		local px = 1 / max(0.01, self.fit)
		local f = Piece("flat", 3)
		Put(f, -half, 0, half, tall)
		for i = 1, list.n or #list do
			local block = list[i]
			local make = BLOCK[block.kind] or BLOCK.window
			local ink = block.added and BLOCK.ADDED or make[1]
			local l, b, r, t = block[1], block[2], block[3], block[4]
			local alpha = make[2] * (block.small and BLOCK.SMALL or 1) * (block.faint and FAINT or 1)
			if block.apart then b, t = b + px / 2, t - px / 2 end
			if block.outline or make.line then
				Flat(f, ink, alpha, 0, l, t - px, r, t)
				Flat(f, ink, alpha, 0, l, b, r, b + px)
				Flat(f, ink, alpha, 0, l, b + px, l + px, t - px)
				Flat(f, ink, alpha, 0, r - px, b + px, r, t - px)
			elseif make.track then
				Flat(f, INK, make.track, 0, l, b, r, t)
				if (block.share or 1) > 0 then Flat(f, ink, alpha, 1, l, b, l + (r - l) * (block.share or 1), t) end
			else
				Flat(f, ink, alpha, 0, l, b, r, t)
			end
		end
	end

	-- A band stage made another width (a card that grew with its page): what it showed is forgotten.
	function S:Size(wide)
		if not band or holder:GetWidth() == wide then return end
		holder:SetSize(wide, floor(wide * P.BAND_SHAPE + 0.5))
		self.shows, self.count = nil, nil
	end

	return S
end

P.Stage = Stage
P.WORDS, P.STYLE_WORDS = WORDS, STYLE_WORDS

-- What a drawing is planned from besides the choice: the console's inputs as its setup signs them
-- (L.Signatures) and the look it wears (a plan's pick, nil: the theme's). Unreadable: never the same, so every
-- drawing is laid.
function P.From(look)
	local ok, _, inputs = pcall(ns.Layout.Signatures)
	if not ok or inputs == nil then return tostring(GetTime()) end
	-- (A design worn since: every drawing is another's.)
	return tostring(inputs) .. "|" .. tostring(look or Shy.Theme.Look()) .. "|" .. Console.Designed()
end

-- Drawings laid one a frame, so many of them asked for at once are no one long hitch. A stage already as asked is
-- left alone, and with nothing left to lay the painter stops: nothing runs while the page is still.
-- painter:Ask(stage, size, style, grow, from, added) (in the order to lay them; added: S:Lay's); painter:Forget()
-- before asking anew.
-- painter:Turn(deadline) lays what waits until debugprofilestop() passes the deadline, out of sight too: true once
-- none waits.
-- The flat drawings of a pass are planned from one look at the screen (Layout.Planner), kept while they are
-- asked for the same size from the same inputs and dropped with the last of them.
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
			if L.Planner and (not planner or plannedSize ~= job[2] or plannedFrom ~= job[5]) then
				planner, plannedSize, plannedFrom = L.Planner(job[2]), job[2], job[5]
			end
			job[1]:Lay(job[2], job[3], job[4], job[5], planner, job[6])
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
	function painter:Ask(st, size, style, grow, from, added)
		if st:Shows(size, style, grow, from, added) then return end
		last = last + 1
		local job = waiting[last]
		if not job then
			job = {}
			waiting[last] = job
		end
		job[1], job[2], job[3], job[4], job[5], job[6] = st, size, style, grow, from, added
		self:Show()
	end
	return painter
end

-- BAND_SHAPE: a flat drawing's height to its width, a wide screen's.
P.BAND_SHAPE = 9 / 16

-- Between two facts said in a line.
P.DOT = "  \194\183  "

-- What the blocks' colors mean, in a line: a swatch and a word a kind (P.LEGEND). As wide as it comes to.
-- The gallery's measures. Its cards are the theme's (ShyCore's Chooser.lua): GAP between them, CARD_WIDE the
-- widest one grows before a row takes another, PER_ROW the fewest to a row, WORDS the room under a picture for its
-- name and its line (NAME_AT, IN: where they start), EDGE the card's hairline round the picture. CAPTION: a
-- category's caption, CAPTION_UNDER under it, STRIP between two rows of cards. SEARCH, UNDER: the search's row.
-- (The search's row, the gaps and the captions are ShyCore's gallery measures, which the theme's presets share.)
-- KEYS_RING, KEYS_GLYPH: the mark on a layout's picture that holds your keys; KEYS_DIM its strength on a card not picked.
local GAL = setmetatable({ BAR = 14, CARD_WIDE = 190, PER_ROW = 4, DIM = 0.4,
	RING = 38, GLYPH = 20, SWATCH = 8, WORD = 5, EACH = 12, LEGEND = 12, LEGEND_GAP = 18,
	KEYS_RING = 20, KEYS_GLYPH = 12, KEYS_DIM = 0.8 },
	{ __index = UI.GALLERY })
function P.Legend(parent)
	local f = CreateFrame("Frame", nil, parent)
	local x = 0
	for _, entry in ipairs(P.LEGEND) do
		local make = BLOCK[entry[1]]
		local size = GAL.SWATCH
		if make.line then
			for _, edge in ipairs({ { 0, 0, size, 1 }, { 0, size - 1, size, 1 }, { 0, 0, 1, size }, { size - 1, 0, 1, size } }) do
				local line = f:CreateTexture(nil, "ARTWORK")
				line:SetSize(edge[3], edge[4])
				line:SetPoint("BOTTOMLEFT", f, "LEFT", x + edge[1], edge[2] - size / 2)
				UI.Paint(line, make[1], make[2])
			end
		else
			local swatch = f:CreateTexture(nil, "ARTWORK")
			swatch:SetSize(size, size)
			swatch:SetPoint("LEFT", x, 0)
			UI.Paint(swatch, make[1], make[2])
		end
		local word = UI.Text(f, entry[2], UI.TYPE.small, false, DIM)
		word:SetPoint("LEFT", x + size + GAL.WORD, 0)
		x = x + size + GAL.WORD + math.ceil(word:GetStringWidth() or 0) + GAL.EACH
	end
	f:SetSize(max(1, x - GAL.EACH), GAL.LEGEND)
	return f
end

-- A card: ShyCore's gallery card (UI.GalleryCard), the same one every page of cards is made of. CardBase makes the
-- button; with its picture set (card.picture, a stage's holder: card.stage), CardWords adds the rest. CardSize makes
-- it `wide` (extra: more room under the picture, for words on two lines). CardLit paints it picked or not (hot: the
-- mouse on it).
local function Pictured(wide) return floor((wide - 2 * GAL.EDGE) * P.BAND_SHAPE + 0.5) end
local CardBase, CardWords, CardLit = UI.GalleryCard, UI.GalleryCardWords, UI.GalleryCardLit
local function CardSize(card, wide, extra)
	if card.stage then card.stage:Size(wide - 2 * GAL.EDGE) end
	UI.GalleryCardSize(card, wide, Pictured(wide), extra, card.stage ~= nil)
end

-- The game's own layouts, a Gallery's group of cards: the layout you had before setup, and the game's Modern and
-- Classic. Setup's Screen step and the Screen room both show them, and a click tries one live as a console's card
-- does (Layout.TryGame with the row's `preset`, nil for the one from before). `off` says why one can't be tried now.
--   local group, games = P.GameCards()   games[id]: its row
-- Yours, the first card of the Screen room: the screen as you have it. Lit while you're on it. While you try
-- another over it, it wears "In use" and a click takes you back. group: its row's caption, with the game's own.
P.YOURS = { id = "yours", title = "Yours", group = "Yours and the game's own", own = "Your own layout",
	changed = "With your changes", back = "Click to go back", none = "Nothing of your own yet",
	line = "Your screen as you have it. Trying another layout never changes it." }
P.GAME = { title = "The game's own", short = "The game's own", line = Shy.Brand.FAMILY .. " stands aside for the game's %s layout.",
	before = "Before " .. Shy.Brand.FAMILY, beforeShort = "From before setup",
	beforeLine = "Your layout from before setup.", none = "Nothing from before", on = "You're on it",
	presets = {
		{ id = "game:modern", preset = Enum.EditModePresetLayouts.Modern, text = LAYOUT_STYLE_MODERN },
		{ id = "game:classic", preset = Enum.EditModePresetLayouts.Classic, text = LAYOUT_STYLE_CLASSIC },
	},
}

function P.GameCards()
	local L, G = ns.Layout, P.GAME
	-- (While another is tried, the console's record still says where you were before it.)
	local function Back()
		return ns.char ~= nil and ns.char.previous ~= nil and (L.IsActive() or L.Started() or L.Previewing())
	end
	local group, games = { title = G.title }, {}
	local function Add(row)
		group[#group + 1] = row
		games[row.id] = row
	end
	Add({ id = "game:before", title = G.before, glyph = "home", short = G.beforeShort, line = G.beforeLine,
		off = function() return not Back() and G.none or nil end })
	for _, def in ipairs(G.presets) do
		-- (Tried now, it is still pickable: you're on it only once kept.)
		-- (Its picture: the layout as the game ships it. The glyph stands in while that can't be read.)
		Add({ id = def.id, title = def.text, glyph = "home", short = G.short, line = G.line:format(def.text), preset = def.preset,
			picture = function(bars, out) return P.Blocks.Game(def.preset, bars, out) end,
			off = function() return L.OnPreset(def.preset) and not L.Previewing() and G.on or nil end })
	end
	return group, games
end

-- The layouts to pick from: every one a card with a picture of the whole screen, in rows under its category
-- (P.STYLE_ROWS), found as you type (Shy.Search: words in any order, each found in a layout's name, its short
-- words, its line, its facts, its category or the further words it is found by; and UI.GalleryQuery's -word, a|b
-- and field:value over P.Tags). A category folds to its caption alone at a click, kept for the account.
--   local g = P.Gallery(parent, width, height, opts)
--     opts.pick(id)       a card clicked, or come to with Up and Down in the search: a layout's key, a kept card's id
--     opts.over(id)       the card under the mouse (nil: none). Only told: resting on a card does nothing
--     opts.keep           groups of cards of their own before the layouts: { { title = , { id = , title = , short =
--                         (words, or a function saying them), glyph = (a glyph in a well), live = true (the screen
--                         as it stands, g:Live) or picture = function(bars, out) -> list, wide, tall (blocks of its
--                         own, drawn with the bars g:Draw was given; nil: its glyph instead),
--                         off = function() -> why it can't be picked now, or nil }, ... }, ... }
--     opts.look           the pictures' look (a Stage's opts.look);  opts.legend = false: no legend;
--                         "caption": at the right end of the first category's caption
--     opts.tips = false   no hover on a card (its line and its facts, or why it can't be picked)
--     opts.head = false   no row for the search over the cards: g.search, g.legend and g.count are the host's to place
--     opts.natural        as tall as its cards come to, with no scrolling of its own (it stands in a page that
--                         scrolls): g:GetHeight() says how tall; `height` is not read
--     opts.perRow         the fewest cards to a row (4)
--     opts.search, opts.none   the search's own words, and what it says when it finds nothing
--     opts.folds          the key its folds are kept by ("screens")
--     opts.keys()         whether your keys are about (laid out, or put back for a layout picked here): each layout
--                         that holds them as designed carries a mark, and the search takes keys:yes
--   g:Set(picked, used, custom)   the card lit and the card badged "In use" ("Custom": changed by hand); nil: none
--   g:Draw(size, bars, from, added)   the pictures: the picked card with `bars` (Layout.Plan's `grow`), every other
--                                 with its layout's own (P.Worn). added: the picked card's bars your keys add, in gold
--                                 (P.Gained). Laid one a frame, for the cards in sight, once each
--     opts.designs(id)    what a layout's card offers of its designs (P.Offers): "newer", the card says New design
--                         in place of its short words; "earlier", a quiet button on its picture; nil, neither
--     opts.earlier(id)    that button clicked;  opts.differs(id): what the newer design changes, for the hover
--   g:Keys()              opts.keys() read again: the marks shown or taken away
--   g:Designs()           opts.designs read again, and the words of the layouts that have designs
--   g:Live(list, wide, tall)      the live card's picture (P.Blocks.Live's)
--   g:Fit(height)         as tall as that
--   g:Type(text)          typed into the search
--   g:List()              listed again (the screen changed: what fits)
--   g:Check()             which cards can be picked, read again (a kept card's off() may say otherwise now)
--   g:Card(id)            a card, made if it never came into sight;  g:Again(id): its words and state read again
--   g:Step(by)            the next card that can be picked, that way
--   g:Across() -> cards across, a card's width;  g:Needs(n) -> its height with n rows of cards whole
--   g.items               what is listed, in order: { head = a category } or { id = a card's }
--   g.search, g.count, g.none, g.legend, g.list (the UI.List of the rows), g.painter; g.clear once nothing was found
-- A layout that fits but is tight on the screen (Parts.Tight, read off its picture's plan) says so in place of its
-- short words, and why in its hover: it can be picked.
-- A layout the screen is too small for (Console.Fits) stays, dimmed, the reason in place of its short words: it
-- can't be picked. Each category starts a row of its own, its caption and a hairline over its cards; one with more
-- cards than a row holds goes on in the next. Four cards
-- to a row, more once each would be wider than CARD_WIDE: typing never changes that, so no picture is laid again.
-- No card is made with the gallery. The ones in sight are made as it first shows, or earlier in the /shy window's
-- spare frames with their pictures, and the rest there after them; a row that scrolls into sight before its cards are
-- made has them made as it does. A picture is laid as its card first shows. A row is laid only when what is listed
-- changed. Pointing and picking paint the cards they change, nothing else.
function P.Gallery(parent, width, height, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height or 1)
	local keep = opts.keep or {}
	local cards, said, kept = {}, {}, {}
	local groups = {}                       -- { title = , all = every id, now = the ids listed, n = how many }
	local items, heads, entries = {}, {}, {}
	local rows, listed, trial, strips, where = {}, {}, {}, {}, {}
	local fits, why, inName = {}, {}, {}
	-- (What field:value filters by: a layout's tags. Kept cards have none. Made again when the fields change: keys:
	-- comes and goes with ShyKeys.)
	local function Tagged(id) return P.Tags and not kept[id] and P.Tags(id) or nil end
	local query = { names = P.TagNames(), tags = Tagged }
	local folds = UI.GalleryFolds(opts.folds or "screens", f)
	local picked, used, custom, typed, found, layouts = nil, nil, false, "", nil, 0
	local keyed = opts.keys ~= nil and opts.keys() and true or false   -- (the layouts that hold your keys marked)
	local way   -- the way picked (Console.BASE): picked is its layout
	local list, painter, drawn, live, legend
	local captioned = opts.legend == "caption"
	local headed, natural = opts.head ~= false, opts.natural and true or false
	local top = headed and GAL.SEARCH + GAL.UNDER or 0
	local across, room = width - (natural and 0 or GAL.BAR), max(1, (height or 0) - top)
	local columns, cardW, stamp = 0, 0, 0
	local legendAt   -- the row the legend stands on: the first, folded or not, so it stays put as categories fold

	-- What each card says. What it is found by is built as something is first typed (Index).
	for _, own in ipairs(keep) do
		local group = { title = own.title, all = {}, now = {}, n = 0 }
		for _, row in ipairs(own) do
			kept[row.id] = row
			group.all[#group.all + 1] = row.id
			said[row.id] = { title = row.title, short = row.short, tip = row.line }
		end
		groups[#groups + 1] = group
	end
	for _, row in ipairs(P.STYLE_ROWS) do
		local group = { title = row[1], all = {}, now = {}, n = 0, counted = true }
		for _, key in ipairs(row[2]) do
			if P.STYLES[key] and not said[key] then
				layouts = layouts + 1
				group.all[#group.all + 1] = key
				said[key] = { title = P.STYLES[key] }   -- (its short words: P.STYLE_SHORT, the design worn's)
			end
		end
		groups[#groups + 1] = group
	end
	-- (A layout's words are its design's: what was built from them is built again once another is worn.)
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
					Add(id, row.short, row.line, nil, group.title)
				else
					Add(id, P.STYLE_SHORT[id], STYLE_WORDS[id], table.concat(P.Facts(id), " "), group.title, P.STYLE_SEARCH[id])
				end
			end
		end
		return index
	end
	-- A layout's line and its facts, for its hover; with the keys' mark on its picture, what that mark means.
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

	-- The layout in use, on a later design: the way to the one before, a quiet button on its picture's foot. Made the
	-- first time its card offers it.
	local function Earlier(card)
		local back = CreateFrame("Button", nil, card)
		back:SetFrameLevel(card:GetFrameLevel() + GAL.BADGE)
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
		card.marks:Set(say.title, typed ~= "" and Index():Ranges(id, 1, inName, true) or nil)
		-- (Tight on this screen: said in the place of its short words, in the alert color.)
		local cramped = fit and card.stage ~= nil and card.stage.tight ~= nil
		-- (A design of it you haven't taken: said there too, in your color. A click tries it.)
		local offer = fit and not kept[id] and opts.designs and opts.designs(id) or nil
		local newer = offer == "newer" and not cramped
		card.offer = offer
		card.short:SetText(cramped and P.TIGHT.short or newer and P.DESIGN.new or fit and (short or "") or (why[id] or ""))
		UI.Ink(card.short, cramped and C.alert or newer and ACCENT or DIM)
		if offer == "earlier" and not card.earlier and opts.earlier then Earlier(card) end
		if card.earlier then card.earlier:SetShown(offer == "earlier") end
		card.picture:SetAlpha(fit and 1 or GAL.DIM)
		card.name:SetAlpha(fit and 1 or GAL.DIM)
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

	-- A card as wide as the cards are now: its picture with it (a live one drawn again; a layout's is asked for
	-- again by the painter).
	-- A kept card's own picture (its row's `picture`), with the bars the gallery was last asked to draw: drawn again
	-- when they or the card's width changed.
	-- (The blocks read when the card was made are used once, not read again.)
	local function Own(card)
		local bars = drawn and drawn.bars or nil
		if card.ownBars == bars and card.ownWide == card.wide and card.blocks then return end
		local blocks, wide, tall
		local first = card.first
		if first and first.bars == bars then
			blocks, wide, tall = first.blocks, first.wide, first.tall
		else
			blocks, wide, tall = card.own(bars, card.blocks)
		end
		card.first = nil
		if not blocks then return end
		card.blocks, card.ownBars, card.ownWide = blocks, bars, card.wide
		card.stage:Blocks(blocks, wide, tall)
	end

	local function Size(card)
		if card.wide == cardW then return end
		card.wide = cardW
		CardSize(card, cardW)
		if card.live and live then card.stage:Blocks(live, live.wide, live.tall) end
		if card.own then Own(card) end
	end

	local function Card(id)
		local card = cards[id]
		if card then return card end
		local row = kept[id]
		card = CardBase(f)
		card:Hide()
		card.id = id
		-- (A picture of its own that can be drawn now. One that can't: the glyph.)
		local own, first = row and row.picture, nil
		if own then
			local bars = drawn and drawn.bars or nil
			local blocks, wide, tall = own(bars)
			if blocks then first = { bars = bars, blocks = blocks, wide = wide, tall = tall } else own = nil end
		end
		if row and not row.live and not own then
			-- No picture to draw honestly: a glyph on the pictures' ground.
			local well = CreateFrame("Frame", nil, card)
			local ground = well:CreateTexture(nil, "BACKGROUND", nil, 1)
			ground:SetAllPoints()
			UI.Paint(ground, BACKDROP)
			local ring = well:CreateTexture(nil, "ARTWORK")
			UI.Mipped(ring, Shy.MEDIA .. "Dial")
			ring:SetSize(GAL.RING, GAL.RING)
			ring:SetPoint("CENTER")
			UI.Tint(ring, Theme.skin.metal)
			card.glyph = well:CreateTexture(nil, "ARTWORK", nil, 1)
			card.glyph:SetSize(GAL.GLYPH, GAL.GLYPH)
			card.glyph:SetPoint("CENTER", ring, "CENTER")
			UI.GlyphArt(card.glyph, row.glyph)
			UI.Concentric(ring, card.glyph)
			card.picture = well
		else
			card.stage = Stage(card, max(1, cardW - 2 * GAL.EDGE), { band = true, look = opts.look })
			card.picture, card.live, card.own, card.first = card.stage.holder, row and row.live or nil, own or nil, first
			card.stage.onTight = function() Paint(card) end
		end
		CardWords(card)
		-- A layout that holds your keys as designed: the keys' glyph in the theme's well, on its picture's top left.
		if not row then
			local mark = CreateFrame("Frame", nil, card)
			mark:SetSize(GAL.KEYS_RING, GAL.KEYS_RING)
			mark:SetPoint("TOPLEFT", card.picture, "TOPLEFT", GAL.BADGE_IN, -GAL.BADGE_IN)
			mark:SetFrameLevel(card:GetFrameLevel() + GAL.BADGE)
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
		card:SetScript("OnEnter", function(self)
			self.over = true
			if self.fit then UI.SetBorder(self, C.hot) end
			-- (What a card has no room for: the layout's line and its facts, or why it can't be picked.)
			if opts.tips ~= false then
				local tip = not self.fit and why[id] or Tip(id)
				if self.fit and tip and self.stage and self.stage.tight then tip = P.TIGHT[self.stage.tight] .. "\n" .. tip end
				-- (A design to try: what it changes can't be seen on the card.)
				if self.fit and tip and self.offer == "newer" and opts.differs then tip = P.DESIGN.tip:format(opts.differs(id)) .. "\n" .. tip end
				if tip and tip ~= "" then UI.Tip(self, said[id].title, tip) end
			end
			if opts.over then opts.over(id) end
		end)
		card:SetScript("OnLeave", function(self)
			self.over = false
			UI.SetBorder(self, self.lit and C.hot or C.border)
			if opts.tips ~= false then UI.TipHide(self) end
			if opts.over then opts.over(nil) end
		end)
		card:SetScript("OnClick", function(self)
			if not self.fit or InCombatLockdown() then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			-- (A layout picked the way the one lit is worn: the map where it was, where it has that way.)
			if opts.pick then opts.pick(not kept[id] and way and ns.Console.Matched(id, way) or id) end
		end)
		cards[id] = card
		Size(card)
		Paint(card)
		return card
	end

	-- The categories poured into rows `n` cards across, into `out` (its tables used again): each row
	-- { n = cards, ids = , cols = , hn = captions, heads = { { title, col, span } } }; a folded one its caption
	-- alone. all: every card, else the ones listed. Returns how many rows.
	-- (The rows, as the theme's presets have them: ShyCore's gallery pieces.)
	local function Flow(n, out, all) return UI.GalleryFlow(groups, n, out, all, folds, cardW + GAL.GAP) end

	-- How many cards across, as the theme's cards go: four, more once each would be wider than CARD_WIDE. True
	-- when that changed.
	local function Columns()
		local n = max(opts.perRow or GAL.PER_ROW, floor((across + GAL.GAP) / (GAL.CARD_WIDE + GAL.GAP)))
		local wide = floor((across - (n - 1) * GAL.GAP) / n)
		if n == columns and wide == cardW then return false end
		columns, cardW = n, wide
		return true
	end

	-- The pictures of the layouts in sight, one a frame; one that stands as asked is left.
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
						-- (Each layout drawn the way it would be worn: the map where the one picked has it.)
						local style = way and ns.Console.Matched(card.id, way) or card.id
						local mine = card.id == picked
						painter:Ask(card.stage, drawn.size, style, mine and drawn.bars or P.Worn(style), drawn.from,
							mine and drawn.added or nil)
					end
				end
			end
		end
	end

	-- A row's frame: its captions and its cards, laid when the row was listed anew. (While the gallery is being made
	-- no card is: Cards makes them after.)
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
		-- (The first row of cards has the legend at its right end: its captions end short of it, however few cards
		-- they head, so their rule never runs under its keys.)
		local keyed = captioned and legend and row.i == legendAt
		local short = keyed and function(say, wide)
			local keys = columns * step - GAL.GAP - legend:GetWidth() - GAL.LEGEND_GAP
			return min(wide, keys - say.col * step)
		end
		UI.GalleryCaptions(strip, row, step, short or nil, folds, Tall(cardW))
		if keyed then
			legend:SetParent(strip)
			legend:ClearAllPoints()
			legend:SetPoint("RIGHT", strip, "TOPLEFT", columns * step - GAL.GAP, -GAL.CAPTION / 2)
			legend:Show()
		end
		for i = 1, row.n do
			-- (A card made here was sized and painted as it was made.)
			local fresh = cards[row.ids[i]] == nil
			local card = Card(row.ids[i])
			if not fresh then
				Size(card)
				Paint(card)
			end
			card:SetParent(strip)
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

	legend = opts.legend ~= false and P.Legend(f) or nil
	-- (With no scrolling of its own the list has no bar: its rows take the bar's room too.)
	local listW = width + (natural and GAL.BAR or 0)
	list = UI.List(f, listW, room, {
		draw = Strip,
		onPlace = Pictures,
		lead = UI.FoldHang(),   -- (each caption's caret hangs left of the cards, as every fold's does)
	})
	list.scroll:SetPoint("TOPLEFT", 0, -top)
	-- (Standing in a page that scrolls: the wheel is the page's.)
	if natural then list.scroll:EnableMouseWheel(false) end

	local Say = UI.GalleryNone(f, opts.none or "No layout has all of that.", list.scroll)
	f.none:SetPoint("TOP", list.scroll, "TOP", -GAL.BAR / 2, -UI.GALLERY.NONE)
	-- (How many are found, after the search, while something is typed.)
	f.count = UI.Text(f, "", UI.TYPE.note, false, DIM)
	f.count:Hide()

	-- What fits this screen, and which kept cards can be picked now: a card whose answer changed is painted.
	local function Fits()
		local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
		for id in pairs(said) do
			local ok, reason
			if kept[id] then
				reason = kept[id].off and kept[id].off() or nil
				ok = not reason
			else
				ok, reason = Console.Fits(id, wide, tall)
				ok = ok and true or false
			end
			if fits[id] ~= ok or why[id] ~= reason then
				fits[id], why[id] = ok, reason
				if cards[id] then Paint(cards[id]) end
			end
		end
	end

	-- Everything, or what the words typed find: cards are moved, shown and hidden, never drawn again. A folded
	-- category is listed by its caption alone.
	local function List()
		local n, at = 0, 0
		for _, group in ipairs(groups) do
			group.n = 0
			local shut = folds:Folded(group.title)
			for _, id in ipairs(group.all) do
				if not found or found[id] then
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
		legendAt = nil
		local tall, all = Tall(cardW), 0
		for i = 1, count do
			local row = rows[i]
			row.stamp, row.h = stamp, UI.GalleryRowTall(row, tall, i < count and rows[i + 1] or nil)
			all = all + row.h
			listed[i] = row
			for j = 1, row.n do where[row.ids[j]] = row end
			if not legendAt then legendAt = i end
		end
		-- (Shown again as its row is laid: it may stand on another row now.)
		if legend and captioned then legend:Hide() end
		-- (No scrolling of its own: as tall as every card, whatever is found.)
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

	-- Brought into sight, in the middle of the list, unless its row stands whole in it already.
	local function Reveal(id)
		local row = id ~= nil and where[id]
		if not row or not row.y then return end
		local at = list:At()
		if row.y >= at and row.y + row.h <= at + list.height then return end
		list:Go(row.y - (list.height - row.h) / 2, true)
	end

	-- Up and Down: the next card that can be picked, that way.
	local function Step(by)
		local at
		for i, item in ipairs(items) do
			if item.id ~= nil and item.id == picked then at = i end
		end
		local i = (at or (by > 0 and 0 or #items + 1)) + by
		while items[i] do
			local id = items[i].id
			if id ~= nil and fits[id] ~= false then
				if opts.pick and not InCombatLockdown() then opts.pick(id) end
				return Reveal(id)
			end
			i = i + by
		end
	end

	-- The search, and what the pictures' colors mean at the row's right end: the search gives it the room.
	local searchW = GAL.SEARCH_MOST
	if legend and headed and not captioned then
		searchW = max(GAL.SEARCH_LEAST, min(searchW, width - legend:GetWidth() - GAL.LEGEND_GAP))
		legend:SetPoint("RIGHT", f, "TOPRIGHT", 0, -GAL.SEARCH / 2)
		legend:SetShown(searchW + GAL.LEGEND_GAP + legend:GetWidth() <= width)
	end
	f.search = UI.SearchBox(f, min(searchW, width), { height = GAL.SEARCH,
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
			-- (The same cards found: nothing laid again, only the found words lit in their names.)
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

	-- now and inUse may be a layout's ways (Console.BASE): its card is lit, every card drawn the way it would be worn.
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
			-- (Brought into sight as the gallery first lights one. After that the list stays where it is: the card
			-- clicked is under the mouse already.)
			if was == nil then Reveal(now) end
			Pictures()
		end
	end
	function f:Draw(size, bars, from, added)
		drawn = drawn or {}
		if drawn.size == size and drawn.bars == bars and drawn.from == from and drawn.added == added then return end
		drawn.size, drawn.bars, drawn.from, drawn.added = size, bars, from, added
		Pictures()
	end
	function f:Keys()
		local now = opts.keys ~= nil and opts.keys() and true or false
		if now == keyed then return end
		keyed = now
		for _, card in pairs(cards) do Paint(card) end
	end
	-- The layouts that have designs: their words and what their cards offer, read again.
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
	function f:List()
		Fits()
		List()
	end
	function f:Check() Fits() end
	function f:Card(id) return said[id] and Card(id) or nil end
	function f:Again(id)
		if cards[id] then Paint(cards[id]) end
	end
	function f:Step(by) Step(by) end
	function f:Across() return columns, cardW end
	-- How tall it stands to show `n` rows of cards whole.
	function f:Needs(n)
		return top + n * (GAL.CAPTION + GAL.CAPTION_UNDER + Tall(cardW) + GAL.STRIP) - GAL.STRIP
	end
	f.items, f.list, f.legend, f.tall, f.painter = items, list, legend, height, painter
	f:SetScript("OnShow", Fits)
	Columns()
	Fits()
	List()
	holding = false

	-- The rows in sight, if only a sliver of one: the first and the last (0 for none).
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
	-- Every card a row in sight lacks, made while `deadline` (debugprofilestop) allows; all of them with none. True
	-- once they are all there, their rows laid.
	local function Seen(deadline)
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
	end
	-- Ahead, in the /shy window's spare frames: the cards in sight and their pictures, then every other card from
	-- the top down, so none is made as it scrolls into sight. True once all are made.
	local order, nextUp = {}, 1
	for _, group in ipairs(groups) do
		for _, id in ipairs(group.all) do order[#order + 1] = id end
	end
	local function Warm(deadline)
		if not Seen(deadline) or not painter:Turn(deadline) then return false end
		while order[nextUp] do
			if not cards[order[nextUp]] then
				if debugprofilestop() > deadline then return false end
				Card(order[nextUp])
			end
			nextUp = nextUp + 1
		end
		return true
	end
	-- As it first shows (now, if it shows already): the cards in sight, laid there and then, and the rest first in
	-- line for the window's turns.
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

-- The sizes as cards, the layout picked drawn at each: a card a size, its name and what it is under its picture.
--   local s = P.Sizes(parent, width, { pick = function(size), look = (a Stage's opts.look) })
--   s:Set(picked, used, locked)   the card lit, the one badged "In use"; locked: dimmed and closed to the mouse
--   s:Draw(style, bars, from)     the pictures: that layout with those bars, at each size, one a frame
--   s.cards[size], s.painter
-- MOST: a card's most width; LINES: the room for its words' second line.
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
		card.stage = Stage(card, max(1, wide - 2 * GAL.EDGE), { band = true, look = opts.look })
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

-- The small drawings beside the choices: each block of buttons stands in a housing of its own, a steel edge round
-- the HUD's graphite, as the bars do on screen. HOUSED: from the buttons to the edge's outside.
local HOUSED = 2

-- A housing behind the buttons from (x, y), w x h, in f; returns its two textures.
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

-- A small drawing of the bars of a step: three rows of twelve from the floor up, the side bars
-- beside them (the first at the right), each block in its housing. f:Paint(have, want): what step `have` has in
-- the text color, what `want` adds in the accent, every other button an empty slot. Either may be nil.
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

-- A small drawing of where the bag buttons are. f:Paint("window"): the bags with a column of slots at
-- their side, in the accent; f:Paint("screen"): the menu's row with the bags' row under it. Each in its housing.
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
	-- The housings, by their foot from the drawing's: the bags and their column; the menu's row and the bags' row.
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

-- A small drawing of the side bars beside the bars: f:Paint(out, there), each { left =, right = }. A bar out
-- stands as its block of buttons in its housing, in the accent; one tucked away is only its pull, a line at the
-- bars' side; with no bar on that side (there) nothing stands there.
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
	-- A tucked bar's pull: astride the seam beside the bars' housing.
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

-- The section: the layouts, the size and the bars, a line and a button

-- WIDE: the section's widest; LIST: the layouts' cards, their search with them; ROW: the size's choices; ROW_GAP:
-- between the rows; SIZE_W: their width; LABEL: a choice's name to the choice; BUTTON: the button's width; LINE:
-- the line's room, two lines of words.
-- The Screen room's measures. ROW: the row over the cards; BETWEEN: its search and its button, where it has them;
-- APART: between its parts; UNDER: from it to the cards; TALL: the cards' room until told; RESET, RESET_W, RESET_GAP:
-- the button that puts the console back, and from it to its words; SMALL: fewer cards to a row on a page under that
-- wide. PAIR: two designs drawn side by side on the bar at the room's foot, each that wide, and between them.
local M = { ROW = 26, BETWEEN = 8, UNDER = 12, APART = 20, TALL = 400, RESET = 30, RESET_W = 180, RESET_GAP = 14,
	SMALL = { under = 600, perRow = 3 }, PAIR = { wide = 82, gap = 6 } }
local sections = {}

-- A live pick asks for no reload. As the window closes it stays on, or yours comes back. A pick still being worn
-- is waited for (`tries` at most), so it isn't dropped.
-- The game applied the layout for an addon, so what its Edit Mode wrote stays tainted until the next reload
-- (Layout.Owed). Two things answer that, and neither asks as the window closes: the game's own Edit Mode reloads
-- before it opens (Shy.HUD.EditModeWritten), and a reload is asked for once the game blocks something of the
-- family's after such a pick (BLOCKED, below).
local owe = { tries = 0, WAIT = 0.1, TRIES = 20,
	BLOCKED = "The game blocked something after your layout changed. A reload clears it." }

-- The game blocked a protected action of the family's, and a layout was applied from here since the last reload:
-- the reload is asked for now, once. (In a fight the panel waits for its end.)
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

-- (In the room's tabs a part is put away with its tab: the room still on show, nothing was left.)
local function AnyShown()
	for _, section in ipairs(sections) do
		if (section.host or section):IsVisible() then return true end
	end
	return false
end

-- A frame after a section hid, or the window closed. (The room hides and shows its sections as it lays them
-- out again: still shown a frame later, nothing was left.)
local function Left()
	local L = ns.Layout
	if AnyShown() then return end
	P.Ask()   -- (the bar at the window's foot goes with the room)
	-- Setup took the window: its Finish reloads, and closing it asks.
	if Shy.Hub.Lent() then return end
	if L.Wearing() and owe.tries < owe.TRIES then
		owe.tries = owe.tries + 1
		C_Timer.After(owe.WAIT, Left)
		return
	end
	owe.tries = 0
	-- (Yours stood before the pick, and it wasn't kept: yours again. Else what is on the screen stays.)
	-- (No reload is coming: what the pick switched on is told now.)
	-- (A design previewed and not kept: what stood comes back too.)
	if L.Previewing() then
		local mine, was = P.Tried() or P.Designing() ~= nil, P.Was()
		P.Let()
		if mine then P.Undo(was) else L.Keep(true) end
	end
	P.Gone()   -- (your keys put back here: nothing of them shows once the window is left)
end
local function Leave() C_Timer.After(0, Left) end
-- (The picks behind the room's parts, further down: whether yours stood before the one being tried, what stood, let
-- go of, and your keys put back here forgotten. P.Undo puts back what stood.)
function P.Designing() return nil end
function P.Tried() return false end
function P.Was() return nil end
function P.Let() end
function P.Gone() end
function P.Ask() end

-- A pick of the console's layout, size or bars from outside the section (the Settings list): as a row's. With the
-- console in use and as laid out, on the screen at once, with no reload. Not set up, or a layout you changed
-- yourself: the console is laid out fresh with it, with a reload.
--   P.Wear(field, value)   field: "style" or "size"
function P.Wear(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	-- (Every bar: a console whose bars still grow with the character gets them all at its next setting up.)
	local pick = { style = L.Style(), size = L.Size(), grow = false }
	pick[field] = value
	local opts = {}
	if pick.grow ~= L.Grows() then opts.grow = pick.grow end
	if not L.IsActive() or L.Custom() then
		if L.Previewing() then L.Keep() end
		if field == "style" then ns.GryphonsOff(pick.style) end
		return L.Report(L.SetUp(pick.size, pick.style, next(opts) and opts or nil))
	end
	if pick.style == L.Style() and pick.size == L.Size() and pick.grow == L.Grows() then return true end
	opts.picked = field == "style"
	-- (Its bars and your keys as a card's pick has them: P.Choose.)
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

-- The cooldown manager or the display switched (Options.lua): the game's switches set now, and the console in use
-- laid out again with them as a pick is, with no reload. Not set up, or a layout you changed yourself: only the
-- switches; the next setup lays it out.
function P.Switch()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	-- (The plate alone: written again with the rows as they are now, live in setup.)
	if not L.IsActive() and L.Plated() then
		local setup = Shy.Setup
		return L.Report(L.PlateUp({ live = setup ~= nil and setup.IsOpen ~= nil and setup.IsOpen() }))
	end
	if not L.IsActive() or L.Custom() then
		L.Switch()
		T:Apply()
		return true
	end
	-- (The setup switches them, after what stood is kept for putting back.)
	local ok, why = L.Wear(L.Size(), L.Style(), {}, function()
		T:Apply()
		P.Refresh()
	end)
	if not ok then L.Report(ok, why) end
	return ok
end

-- The window closing from another room: left then.
Shy:On("SHY_HUB_CLOSED", Leave)

-- The console's parts of the /shy window's Screen room, a tab each (ShyDock.lua): the layouts as cards right under
-- the tabs (P.Section), the sizes as cards (P.SizeSection), the way back to a fresh console (P.ResetSection). One
-- set of picks behind them all.
-- A pick goes on the screen at once (Layout.Wear), whatever stood there: the console as laid out, one you changed
-- by hand, or a layout of your own. What stood is held, and Go back puts it there again in one press. The console
-- as it was laid out: the pick stays as the window closes, with no reload. Yours (changed by hand, or your own
-- layout): it comes back as you close the window, unless you press Keep it.
-- While a pick is held the window waits on your answer, on a bar at its foot (P.Ask): Keep it or Go back. The other
-- rooms are out of reach until then; the cards and the sizes are not, so one layout after another can be tried.
-- own: the pick being worn; was: what stood before the first pick still held ({ mine = it was your own, keys = yours
-- were laid out }); gone: your keys were put back for a layout picked while the window was open
local K = {}

-- Your bars now, as a P.Steps table: the game's switches. With your keys laid out they stand on every bar, so the
-- layout's own are yours then.
local function BarsNow(style)
	if P.Keys.Laid() then return P.Worn(style) end
	local on = ns.Layout.Toggles()
	return P.Steps(on[1] and (on[2] and 3 or 2) or 1, on[3], on[4])
end

-- What is picked: the layout, its size, its bars (without your keys) and whether your keys stand on them.
local function Picks()
	local L = ns.Layout
	if K.own then return K.own end
	local style = L.Style()
	return { style = style, size = L.Size(), grow = false, bars = BarsNow(style), keys = P.Keys.Laid() }
end
-- The bars a pick is worn with: every bar for your keys, else its own.
local function Step(pick) return pick.keys and P.KEYED or pick.bars end
-- Do the game's switches stand as `step` has them?
local function Stands(step)
	local on = ns.Layout.Toggles()
	return (on[1] and true or false) == step.bar2 and (on[2] and true or false) == step.bar3
		and (on[3] and true or false) == step.right and (on[4] and true or false) == step.left
end
-- Your keys about: laid out, or put back for a layout picked here. Only then is anything of them shown.
local function KeysAbout() return Shy.Keys ~= nil and (P.Keys.Laid() or K.gone == true) end

-- The pick `field` = `value` makes of `p` (Picks'). A layout comes with its own bars, but for what you set by hand
-- (P.Carried). Your keys stay on a layout that holds them, come back to one where a pick here had put them back, and
-- go for one with fewer bars: Keep keys over the cards brings them back.
local function Next(p, field, value)
	-- (What you set by hand: held while you pick, else read off the layout in use.)
	local set = p.set or P.SetByHand(p.style, p.bars, p.size)
	local pick = { style = p.style, size = p.size, grow = p.grow, bars = p.bars, keys = p.keys, set = set }
	if field == "style" then
		pick.style, pick.bars = value, P.Carried(value, p.bars, set, p.size)
		if Shy.Keys then pick.keys = (p.keys or K.gone == true) and P.HoldsKeys(value) end
	elseif field == "keys" then
		pick.keys = value and true or false
	elseif field == "bars" then
		pick.bars = value
		local rows, was = value.bar3 and 3 or value.bar2 and 2 or 1, p.bars.bar3 and 3 or p.bars.bar2 and 2 or 1
		-- (A side bar the rows took away or brought back was not set by hand: K.sides says what you switched.)
		local fits = rows ~= was
		pick.set = { rows = set.rows or fits or nil, left = set.left or not fits and value.left ~= p.bars.left or nil,
			right = set.right or not fits and value.right ~= p.bars.right or nil }
	else
		pick[field] = value
	end
	return pick
end

-- Your keys laid out or put back as `pick` has them, before its bars are switched (so the layout's switch is the one
-- that stands). -> whether they stand so; refused, said why and `pick` follows what stands.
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
-- (For the Settings list's picks, P.Wear: the same rules a card's pick goes by.)
function P.Next(field, value) return Next(Picks(), field, value) end
P.KeysTo, P.Step = KeysTo, Step

-- The card of what is on the screen with nothing tried: our layout in use as it was laid out, one of the game's own,
-- or "yours" (a layout of your own, or ours with pieces you moved). Held with a pick as K.was.card: the card that
-- takes you back.
function P.Standing()
	local L = ns.Layout
	if L.IsActive() then return L.Custom() and "yours" or L.Style() end
	for _, def in ipairs(P.GAME.presets) do
		if L.OnPreset(def.preset) then return def.id end
	end
	return "yours"
end

-- What stood before the first pick held, there again, your keys with it: put back before the bars go back, laid out
-- again once they are.   P.Undo(was)   was: K.was (P.Was)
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

-- A click on a layout or a size, Keep keys or As designed, or your bars.   P.Choose(field, value, design)
--   field: "style", "size", "keys" (true: your keys kept on the layout) or "bars" (a P.Steps table)
--   design: with a layout, the design of it to put on (Console.DESIGNS); nil: the one this character is on
function P.Choose(field, value, design)
	local L = ns.Layout
	if InCombatLockdown() then return end
	local p = Picks()
	local base = field == "style" and Console.Base(value) or nil
	design = base and L.Designs.Valid(base, design) or nil
	if design == Console.Rev(base or p.style) then design = nil end
	local pick
	if design then
		-- (Another design: what you set by hand is read off the one worn, the bars it comes with off its own tables.)
		p.set = p.set or P.SetByHand(p.style, p.bars, p.size)
		pick = Console.As(base, design, Next, p, field, value)
	else
		pick = Next(p, field, value)
	end
	local yours = not L.IsActive() or L.Custom()
	local laid = P.Keys.Laid()
	if not design and not yours and not K.own and pick.style == L.Style() and pick.size == L.Size() and pick.grow == L.Grows()
		and pick.keys == laid and Stands(Step(pick)) then return P.Refresh() end
	local held = L.Previewing()
	-- (designs: each layout's as they stood, so a design tried is known from one kept. P.Designing.)
	if not held then
		K.was = { mine = yours and true or false, keys = laid, card = P.Standing(), designs = Shy.CopyTable(ns.char.designs or {}) }
	end
	if not KeysTo(pick) and field == "keys" then
		if not held then K.was = nil end
		return P.Refresh()
	end
	-- (The bars are told as the pick has them. A layout picked: its gryphons off with it.)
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
		-- (Not worn: your keys as they stood.)
		if P.Keys.Laid() ~= laid then
			if laid then P.Keys.Lay() else P.Keys.Unlay() end
		end
		if not held then K.was = nil end
		L.Report(ok, why)
	end
	P.Refresh()
end

-- Your bars on the layout picked, from the line over the cards or the Settings list, worn as a card's pick is.
--   P.Bars(field, value)   field: "rows" (1 to 3), "left" or "right" (true or false), "sides" ("none", "left",
--                          "right" or "both")
-- Set by hand: the bars aren't offered again until your abilities need more than these (Grow.lua).
function P.Bars(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local p = Picks()
	local b = p.bars
	local rows, right, left = b.bar3 and 3 or b.bar2 and 2 or 1, b.right, b.left
	-- (The side bars you mean: those you switched on this layout, else its own while the rows left them no room.)
	local wish = K.sides and K.sides.style == p.style and K.sides
	if wish then
		right, left = wish.right, wish.left
	elseif not right and not left then
		local fit = { P.SidesFit(p.size, p.style, rows, P.From(), true, true) }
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
	ns.char.asked = max(ns.char.asked or 0, L.StepFor(L.Abilities()))
	right, left = P.SidesFit(p.size, p.style, rows, P.From(), right, left)
	P.Choose("bars", P.Steps(rows, right, left))
end
-- Your bars as the pick has them: rows (1 to 3), left, right. Your keys on: every bar.
function P.BarsShown()
	local p = Picks()
	local b = Step(p)
	return b.bar3 and 3 or b.bar2 and 2 or 1, b.left, b.right
end
-- Why your bars can't be changed now (your keys stand on every bar), or nil.
function P.BarsLocked()
	if Picks().keys then return P.KEYS_LINE.locked end
	return nil
end
-- Does the layout picked have a place for that side bar with the rows picked?
function P.SideThere(side)
	local p = Picks()
	local rows = P.BarsShown()
	local right, left = P.SidesFit(p.size, p.style, rows, P.From(), true, true)
	if not (side == "left" and left or side == "right" and right) then return false end
	return P.SidesThere(p.size, p.style, rows, P.From())[side] == true
end
-- Are the layout picked's side bars yours to switch? (Not the middle's deck: it follows the rows.)
function P.BarsSided()
	return P.Sided(Picks().style)
end

-- A click on one of the game's own layouts (P.GameCards' row): on the screen at once, held as a console's pick is.
function P.TryGame(game)
	local L = ns.Layout
	if InCombatLockdown() or game.off() then return end
	local held = L.Previewing()
	if not held then K.was = { mine = (not L.IsActive() or L.Custom()) and true or false, card = P.Standing() } end
	local ok, why = L.TryGame(game.preset)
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

-- A design being previewed: the layout picked stands in another design than this character had it in before the
-- first pick held. -> its layout, the design on the screen, the design it had. nil: none.
function P.Designing()
	local had = K.was and K.was.designs
	if not had or K.game or not ns.Layout.Previewing() then return nil end
	local base = Console.Base(Picks().style)
	local now = Console.Rev(base)
	if had[base] == nil or had[base] == now then return nil end
	return base, now, had[base]
end
-- What a layout's card offers of its designs, with nothing tried. "newer": this character has it in a design before
-- the newest, and a click tries the newest. "earlier": it is the layout in use, on a later design.
function P.Offers(style)
	local L = ns.Layout
	local base = Console.Base(style)
	if Console.Latest(base) < 2 or L.Previewing() or L.Wearing() or not L.Designs.Worn(base) then return nil end
	local on = L.Designs.Of(base)
	if on < Console.Latest(base) then return "newer" end
	return on > 1 and Console.Base(P.Standing()) == base and "earlier" or nil
end

-- What is on the screen is yours now: nothing comes back as you leave. false: still being put on, not kept.
function P.Keep()
	local L = ns.Layout
	if L.Wearing() then return false end
	-- (No reload is coming: what the pick switched on is told now.)
	if L.Previewing() then L.Keep(true) end
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	P.Refresh()
end

-- What stood before the first pick, there again.
function P.Back()
	local L = ns.Layout
	if InCombatLockdown() or not L.Previewing() then return end
	local was = K.was
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	P.Undo(was)
	P.Refresh()
end

-- The console set up again as it is: every piece back in its place and at its size, with a reload.
function P.Fresh()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local p = Picks()
	local opts
	if p.grow ~= L.Grows() then opts = { grow = p.grow } end
	-- (What live picks put on is kept: the reload settles it too.)
	if L.Previewing() then L.Keep() end
	K.was, K.own, K.game, K.sides = nil, nil, nil, nil
	local ok = L.Report(L.SetUp(p.size, p.style, opts))
	P.Refresh()
	return ok
end

-- The bar at the foot of the Screen room (Shy.HubBar). It always stands, so nothing over it moves. A pick held: what
-- you're trying, with Keep it and Go back, and it keeps you in the room until you answer. Nothing held: how your
-- layout stands (Told), with the button that has something to do.
local Told
-- The design you had and the one you're previewing, drawn side by side: the bar's lead. Each with its design's own
-- bars but the one on the screen, which has yours. Drawn again only for another pair. nil: it couldn't be drawn.
local function Pair(base, had, now)
	local L = ns.Layout
	local pair = K.pair
	if not pair then
		pair = CreateFrame("Frame")
		pair:Hide()
		pair.was = Stage(pair, M.PAIR.wide, { band = true })
		pair.now = Stage(pair, M.PAIR.wide, { band = true })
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
		local planner = L.Planner(p.size)
		Console.As(base, had, pair.was.Lay, pair.was, p.size, p.style, Console.As(base, had, P.Worn, p.style), from, planner)
		pair.now:Lay(p.size, p.style, bars, from, planner)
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
		-- (Keep it keeps what is on the screen, with no reload.)
		ask = { yes = "Keep it", no = "Go back", hold = true, onYes = function() return P.Keep() end, onNo = function() P.Back() end }
		K.ask = ask
	end
	local name = K.game and K.game.title or P.STYLES[Picks().style] or "This layout"
	local mine = K.was ~= nil and K.was.mine == true
	-- (Another design of a layout you've had: what it changes, and the two drawn. It comes back as the window closes.)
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
-- What it says changed: read again.
function P.Ask() Shy.HubBarAgain("screen") end

-- The console the bar's button tries on your own layout: the one your build's role has, else the console in use.
local function Suited()
	local offer = ns.Offer
	return offer and offer.Suited and offer.Suited({}) or ns.Layout.Style()
end

-- How your layout stands, as the bar says it with nothing held: its line, the quiet one under it, and a button where
-- there is something to do. Say.fresh: the console set up again, every piece back in its place. Say.try: the console
-- your build suits tried on, held as a card's pick is. That button stands where Go back will, with Keep it dimmed
-- beside it, so a second press by mistake takes the pick back and never keeps it.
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
		if not L.CanSetUp() then return Say.Line("You're on your own layout.", "Pick one to try it. Yours stays safe.") end
		local name = P.STYLES[Suited()] or "Layout"
		-- (A layout of your own: Reset tries the console your build suits, held until you keep it.)
		if L.Custom() == "own" then
			return Say.Try(Say.Line("You're on your own layout.", ("Reset tries %s. Yours stays safe."):format(name)), "Reset")
		end
		return Say.Try(Say.Line("You're on your own layout.", "Pick one to try it. Yours stays safe."), "Try " .. name)
	end
	if L.IsStale() then
		return Say.Fresh(Say.Line("Your bars, frames or skins changed.", L.Custom() and "Set up fits your layout again, with a reload. Your changes go."
			or "Set up fits your layout again, with a reload.", C.alert), "Set up")
	end
	if L.Grows() then return Say.Fresh(Say.Line("Some of your bars are still hidden.", "Set up turns them all on, with a reload."), "Set up") end
	-- (Pieces you moved or sized: one press puts every one back, as the console was laid out.)
	if L.Custom() == "changed" then
		return Say.Fresh(Say.Line("You've moved some pieces.", "Reset puts them all back, with a reload."), "Reset")
	end
	return Say.Line(("%s is on."):format(P.STYLES[L.Style()] or "Your layout"), "Pick another layout to try it.")
end

-- Which side bars a layout gives at a size with that many rows: racks beside the rows or rows over them, as the
-- screen has room. Planned once for each, and again when what the screen is planned from changes (`from`, P.From).
--   P.SidesThere(size, style, rows, from) -> { left = , right = , rows = }   (rows: rows over the bars, no racks;
--   the same table for the same ask: read it now)
local sided = {}
function P.SidesThere(size, style, rows, from)
	if sided.from ~= from then
		wipe(sided)
		sided.from = from
	end
	-- (The game's gryphons take room beside the bars: with them a narrow screen may make the side bars rows.)
	-- (And the design worn: one worn for a single ask keeps its own answer.)
	local key = tostring(size) .. "|" .. tostring(style) .. "|" .. tostring(rows) .. "|" .. tostring(ns.Gryphons())
		.. "|" .. Console.Rev(style)
	local there = sided[key]
	if not there then
		local g = ns.Layout.Plan(size, true, style, P.Steps(rows, true, true))
		-- (A bar with a place: beside the bars, in a rack of its own or the two bars' one block, or a row over them.)
		local rack = g.rack or {}
		there = { left = rack.left == true, right = rack.right == true, rows = g.sideRows == true }
		sided[key] = there
	end
	return there
end
-- The side bars a pick gets with `rows` on `style`: the ones you want, as the layout has room for them. A layout that
-- racks them beside more rows has none beside fewer: they go, never stacked over the bars as rows you didn't pick.
-- The middle's deck follows the rows (Console.Mid).   P.SidesFit(size, style, rows, from, right, left) -> right, left
P.MOST_ROWS = 3
function P.SidesFit(size, style, rows, from, right, left)
	if Console.Mid(style) then return true, rows >= 2 end
	if P.SidesThere(size, style, rows, from).rows and not P.SidesThere(size, style, P.MOST_ROWS, from).rows then
		return false, false
	end
	return right and true or false, left and true or false
end
-- Whether the layout's side bars are yours to switch (not the middle's deck, which follows the rows).
function P.Sided(style)
	return not Console.Mid(style)
end

-- Your bars on the layout picked, in one compact strip: how many rows, and each side bar on or off. Every part keeps
-- its place whatever is picked. A side bar the layout has no place for is dimmed, and so are both where they follow
-- the rows. Closed and dimmed while your keys stand on every bar, or no layout of ours is picked: its hover says why.
--   P.BarsStrip(parent, get, set, there, locked, sided) -> frame, as wide as it comes to
--     get() -> rows, left, right    set(field, value): "rows" (1 to 3), "left" or "right" (true or false)
--     there(side) -> whether the layout has a place for that side bar
--     locked() -> why, or nil, and whether there are no bars of a layout to show (no row is lit)
--     sided() -> whether the side bars are switches here
--   strip:Refresh()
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
	-- (Closed: the strip itself hears the mouse, to say why.)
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

-- The switch that keeps your keys on a layout picked with fewer bars than they need: off, the layout as designed; on,
-- with the bars your keys add (drawn in gold on its picture). On and dimmed on a layout that holds them anyway. Only
-- there while your keys are about, in a place of its own: nothing moves as it comes or goes.
--   P.KeepKeys(parent, choose) -> row;  choose(keep) picks one
--   row:Tell(about, style, kept)   about: your keys are about; style: the layout of ours picked (nil: none)
P.KEYS_LINE = { keep = "Keep keys", design = "%s has %s. Your keys need every bar.", kept = "Your keys add the bars in gold.",
	locked = "Your keys need every bar.", pick = "Pick one of our layouts first.", map = "This layout has one place for its map." }
function P.KeepKeys(parent, choose)
	local W = P.KEYS_LINE
	local on, can, why = false, false, nil
	local row = UI.SwitchRow(parent, W.keep, function() return on end, function(v) choose(v and true or false) end,
		{ height = M.ROW - 4, enabled = function() return can end })
	row:HookScript("OnEnter", function(self)
		if why then UI.Tip(self, W.keep, why) end
	end)
	row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- (The same switch as a row of a menu; nil while your keys aren't about.)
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

-- The row over the cards: where the layout's map stands (Console.LOW), your keys kept on it (P.KeepKeys), and at the
-- right end your bars on it (P.BarsStrip). It always stands, every part in its place, so the cards under it never
-- move: what the layout picked has no use for is dimmed. Always one line: on a page too narrow for them all, or for the
-- search beside the tabs, it is the search with one button whose menu holds the rest (bar.tight).
--   P.WaysBar(parent, width, style, choose, strip, keep, tabs) -> frame; style() the way picked now, choose(way) wears
--   one, as a card's click does; tabs: the ones the search would stand beside
--   bar:Refresh(any)   any: a layout of ours is picked (false: none, or one of the game's tried)
--   bar:Find(search)   (tight only) the layouts' search, put at its left
--   bar.map, bar.strip, bar.keep, bar.menu (tight only)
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
	-- (Dimmed: it hears the mouse itself, to say why.)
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

-- The layouts: a card each by category, the picture of the screen on it. `height`: the room it has (its cards
-- scroll in it; f:Fit as the window is sized). In the room's tab (parent.strip) the search stands at the tabs' right
-- end, where there is room for it; else in the row over the cards (P.WaysBar).
function P.Section(parent, width, height)
	local L = ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	f.host = parent.room
	local tall = height or M.TALL
	f:SetSize(width, tall)

	-- The row over the cards: the layout's map, your keys kept on it and your bars. Each the Settings list's rows too
	-- (Options.lua): one rule behind both. It and the cards under it never move: how your layout stands is said on the
	-- bar at the room's foot (P.Bar).
	-- (The game's own layout tried, or your own: there is nothing of ours to change.)
	local function Ours() return P.Trying() == nil and (L.IsActive() or K.own ~= nil) end
	local keys = P.KeepKeys(f, function(keep) P.Choose("keys", keep) end)
	local strip = P.BarsStrip(f, P.BarsShown, P.Bars, P.SideThere, function()
		if not Ours() then return P.KEYS_LINE.pick, true end
		return P.BarsLocked()
	end, P.BarsSided)
	local ways = P.WaysBar(f, width, function() return Picks().style end, function(style) P.Choose("style", style) end, strip, keys, parent.strip)
	ways:SetPoint("TOPLEFT")
	local top = ways:GetHeight() + M.UNDER
	local beside = not ways.tight and parent.strip ~= nil

	-- (The game's own layouts: a card each before ours, tried as ours are. Yours leads them: the screen as you have
	-- it, lit while you're on it and the way back while another is tried.)
	local classic, games = P.GameCards()
	local Y = P.YOURS
	local function Mine() return L.Previewing() and K.was ~= nil and K.was.card == Y.id end
	table.insert(classic, 1, { id = Y.id, title = Y.title, live = true, line = Y.line,
		short = function()
			if Mine() then return Y.back end
			return L.Custom() == "changed" and Y.changed or Y.own
		end,
		off = function()
			if Mine() or (not L.Previewing() and P.Standing() == Y.id) then return nil end
			return Y.none
		end })
	classic.title = Y.group
	-- (No legend in the room: the pictures read on their own here.)
	local gallery = P.Gallery(f, width, max(1, tall - top), { head = not (beside or ways.tight), legend = false, keep = { classic }, keys = KeysAbout,
		perRow = width < M.SMALL.under and M.SMALL.perRow or nil,
		-- (A layout's designs: a card click tries the newest, the quiet button on the card in use the one before.)
		designs = P.Offers,
		differs = function(id) return P.Differs(id, Console.Latest(id), L.Designs.Of(id)) end,
		earlier = function(id) P.Choose("style", L.Style(), Console.Rev(id) - 1) end,
		pick = function(picked)
			-- (The card of what stood before the pick: one press back.)
			local was = L.Previewing() and K.was and K.was.card
			if was and Console.Base(was) == Console.Base(picked) then return P.Back() end
			if picked == Y.id then return end
			if games[picked] then return P.TryGame(games[picked]) end
			P.Choose("style", picked, Console.Latest(picked))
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

	function f:Refresh()
		local p = Picks()
		-- One card is lit: the layout you're on, or the one you're trying. "In use" marks what you have: the lit card,
		-- or while you try another over yours, the card that takes you back. Only the cards in sight are drawn.
		local held, trying = L.Previewing(), P.Trying()
		-- (Yours as the screen has it, read while nothing is tried over it.)
		if not held and not L.Wearing() then
			f.live = P.Blocks.Live(f.live)
			gallery:Live(f.live, UIParent:GetWidth(), UIParent:GetHeight())
		end
		gallery:Check()
		gallery:Again(Y.id)
		local stood = held and K.was and K.was.card or P.Standing()
		local lit = (held or K.own ~= nil) and (trying and trying.id or p.style) or stood
		gallery:Set(lit, held and K.was and K.was.mine and stood or lit)
		gallery:Designs()
		-- (The picked card drawn with the bars it is worn with, those your keys add in gold.)
		gallery:Keys()
		gallery:Draw(p.size, Step(p), P.From(), p.keys and not P.HoldsKeys(p.style) and P.Gained(p.bars) or nil)
		gallery:SetAlpha(InCombatLockdown() and GAL.DIM or 1)
		local ours = Ours()
		ways:Refresh(ours)
		keys:Tell(KeysAbout(), ours and p.style or nil, p.keys)
		if not K.telling then P.Ask() end   -- (P.Refresh tells the bar itself, once)
	end

	-- A fight begins: a pick still being worn is dropped (Layout.Wear waits for no fight), never worn after it.
	f:RegisterEvent("PLAYER_REGEN_DISABLED")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:SetScript("OnEvent", function(self, event)
		if event == "PLAYER_REGEN_DISABLED" then K.own = nil end
		if self:IsVisible() then self:Refresh() end
		P.Ask()   -- (from another of the room's tabs too: Go back waits for the fight's end)
	end)
	f:SetScript("OnHide", Leave)
	-- (The room left from another of its tabs: this one was put away already, and hears nothing.)
	if parent.room then parent.room:HookScript("OnHide", Leave) end
	sections[#sections + 1] = f
	return f
end

-- The sizes: a card each, the layout in use drawn at it. A click wears it as a layout's card does.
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

-- Every piece back in its place: the console set up again as it is.
function P.ResetSection(parent, width)
	local L = ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	f.host = parent.room
	f:SetSize(width, M.RESET)
	local apply = UI.Button(f, "Put it back", M.RESET_W, function() P.Fresh() end)
	apply:SetHeight(M.RESET)
	apply:SetPoint("TOPLEFT")
	local words = UI.Text(f, "Every piece of your layout goes back to its place and its size. What you moved by hand is dropped, with a reload.", UI.TYPE.body, false, C.dim)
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
