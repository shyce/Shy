-- Console geometry, pure: no frames touched. Housing.lua uses Wrap, Layout.lua uses Build.
-- UI units; x from the screen's middle, y up from its bottom edge.
--
-- Ten layouts are offered (C.OFFERED), some in more than one way: the console with its side bars four ways (the
-- classic ones, the bars on the floor), and every layout that has it with the map low (C.LOW). Five by role (the
-- bars and your frames round your character) and four more laid the same way (C.ROLE has what each is). The
-- console: chat, bars and meter joined along the bottom, the side bars upright in racks at the wings' outer ends.
--
--   roof   ______ ___________ ____plate____|____plate____ ___________ ______
--         | rack |  chat     |  [][][][][][][][][][][]   |  meter    | rack |
--         |______|___________|__[][][][][][][][][][][]___|___________|______|  <- floor
--          ====================== experience bar ======================
--
-- Its other three ways give the middle to the world: the bars stand alone, chat in
-- the bottom left corner and the meter in the bottom right, mirrors of each
-- other: the same width, both feet on the corner's inset, both tops on the
-- roof. They differ in where the side bars go:
--   flanks   upright racks a seam off the housing's sides, no taller than the bars and plates
--   open     a shelf of six at either end of the bars, at the bars' own size
--   stack    rows in the one housing, under the bottom bars
--
-- The ones by role (one table each in C.ROLE, from the design board "WoW UI Layouts") lift the
-- bars off the floor to just under your character's feet, with the side bars as racks beside them, the
-- pet bar and the experience bar under them, the cooldown manager over them (health and power only when switched
-- on: your frame has them), your frame and your target's either side of your character, and chat and the meter
-- in the bottom corners at a fixed height:
--   center    DPS and levelling: your frame and your target's at about 290 either side, three bars
--   healer    your party in a row under your character and a raid in a band there, your frames out at its ends
--   healerside  your party and a raid left of your character, your frames close under them
--   tank      the threat meter a tall panel beside your target, your target's target over it
--   minimal   everything pulled in round your character and smaller; the main bar alone on the floor, bars 2 and 3
--             over it and the side bars beside them showing while you point there (Drawers.lua), the meter in a fight
-- Where each of their pieces stands is Parts.lua's (P.Role): one plan the game's layout, the live homes
-- (Arrange.lua, ShyFrames through Dock:UnitHomes) and every drawing read.
--
--    ________                ____plate____|____plate____               ________
--   |  chat  |       ______ |  [][][][][][][][][][][]   | ______       |  meter |
--   |        |      |[][][]||  [][][][][][][][][][][]   ||[][][]|      |        |
--   |________|      |______||__[][][][][][][][][][][]___||______|      |________|
--                    ========== experience bar ==========
--
-- The bottom corners hold nothing else. The bag bar and the micro menu are two
-- short rows under the minimap, with the objectives under them: the system
-- column at the screen's top right (Column). The raid frames hang from the top
-- left corner with the deck (the guide, the group status) under them, or from
-- the corner itself out of a raid: the group column (Raid, Arrange.lua); in the
-- layouts by role the group stands where its role wants it. Neither column is
-- part of the bottom band Build lays out.
--
-- With ShyFrames' plates on the housing, their top edge is the wings' roof (a
-- size's rise over it); without, the wings end STEP under the housing's top.
-- In the console the wings then stand as tall as the racks' buttons and a lip over
-- and under them (the buttons' size moves in steps), so a rack's rim is the bars'.
-- Its racks are two across and six down at every size (C.RACK_SHAPE).
-- A wing can't be lower than its window's smallest height and art: a console
-- of one or two rows then has open world over its plates up to the roof.
-- The XP bar goes under the floor: this client won't make it narrower than 596.
-- Wings respect the game's minimum chat and meter sizes. The meter's height only
-- moves in slider steps, so the roof is set from the meter and chat matches it.
-- On a narrow screen the wings shrink first, never the bars. Then the side bars
-- take a tighter shape, the next of their console's ladder (C.LADDER), so each
-- has a rack. Only a rack with no room in any shape beside a minimum-width wing
-- is left out, and its bar stays where it stood. In the corner layouts the wings also
-- keep clear of ShyFrames' small frames beside the plates, which go up on the
-- wings' roofs (g.roofed) where even the least wing wouldn't fit beside them.

local ADDON, ns = ...
local UI = Shy.UI
local floor, max, min = math.floor, math.max, math.min

local C = {}
ns.Console = C

-- Housing reach past the bars at each side, and above the top row / below the bottom one: room for a row of
-- rivets clear of the buttons (UI.LookArt.RIVETED's sew), the same in every look.
C.PAD = 8
C.LIP = 8
C.RIM = C.LIP
C.STEP = 16                  -- wing top below the housing top when no plates stand on it
-- The one gap between any two pieces, the same in every look (a look never moves a thing).
C.SEAM = Shy.HUD.SEAM
C.CORNER = C.SEAM            -- inset of a corner piece from the screen's edges
-- Sizes: wing width (art included) and how far the roof rises over the plates' top edge.
-- Each size: its wings' width and how far they rise over the bars (`rise`). Roomy is the size the layouts by role are
-- drawn at (Console.ROLE's `chat`): the others rise and fall from it by their own `rise`.
C.SIZES = {
	compact = { wing = 290, rise = 0 },
	roomy = { wing = 380, rise = 40 },
	grand = { wing = 470, rise = 80 },
}
C.SIZE_ORDER = { "compact", "roomy", "grand" }
C.DEFAULT = "roomy"
-- Layouts (see the header). CORNERS: the ones with chat and the meter in the corners; RACKED: the ones with
-- upright racks a seam off the housing's sides; ROLES: the four by role. CLASSIC_ORDER and ROLE_ORDER are the
-- two rows they are offered in.
C.STYLES = { console = true, flanks = true, open = true, stack = true }
C.CLASSIC_ORDER = { "console", "flanks", "open", "stack" }
C.ROLE_ORDER = { "center", "healer", "healerside", "tank", "minimal" }
-- More, laid as the ones by role are (a table each in C.ROLE). FAMED: screens players know from years of well-loved
-- interfaces, each rebuilt from our own pieces. MID: the minimap on the floor's middle, the bars a block either side
-- of it. WILD: the map low, a way of each layout that has one (C.LOW).
C.FAMED_ORDER = { "throwback", "fineline", "wings" }
C.MID_ORDER = { "hearth" }
-- A layout's ways: one layout offered, worn as one of these. BASE: a way's layout. LOW: a layout's way with the map
-- low in the bottom right corner (the meter on its roof), its own table made from the layout's (below). SIDES: the
-- console's ways with its side bars.
C.LOW = { center = "centerlow", healer = "healerlow", healerside = "healersidelow", tank = "tanklow",
	minimal = "minimallow", fineline = "finelinelow", wings = "wingslow" }
C.SIDES = { "console", "flanks", "open", "stack" }
C.BASE = { flanks = "console", open = "console", stack = "console" }
C.WILD_ORDER = {}
for _, style in ipairs({ "center", "healer", "healerside", "tank", "minimal", "fineline", "wings" }) do
	C.WILD_ORDER[#C.WILD_ORDER + 1] = C.LOW[style]
	C.BASE[C.LOW[style]] = style
end
-- The layouts offered, in their order: one a card, each worn as one of its ways.
C.OFFERED = { "center", "healer", "healerside", "tank", "console", "hearth", "throwback", "wings", "fineline", "minimal" }
function C.Base(style)
	return C.BASE[style] or style
end
-- The way of `base` to wear when it is picked while `now` is worn: the map where it was, where it has that way.
function C.Matched(base, now)
	if C.Base(now) == base then return now end
	local low = C.LOW[C.Base(now)] == now
	return low and C.LOW[base] or base
end
-- Layouts folded into another: a character or a shared setup that still names one wears the other.
C.MERGED = { triage = "healer", spine = "center", duel = "center", dashboard = "center", compass = "center",
	lookout = "centerlow", corners = "centerlow", band = "console", porch = "console", strip = "fineline",
	totem = "wingslow", cinema = "minimallow" }
function C.Known(style)
	return C.MERGED[style] or style
end
-- Where ShyPanel's info bars stand in each layout as it comes: two, yours under chat and your stats under the meter
-- (the corners keep room for them: Corners' `facts`). One row under your action bars where chat and the meter are
-- the bars' own wings (the console), and where the screen is kept quiet.
C.PANEL = { console = "under", minimal = "under", minimallow = "under", fineline = "under", finelinelow = "under" }
function C.Panel(style)
	return C.PANEL[style] or "split"
end
-- Every row, in the order they are offered: { key, its order }. BOARD_ORDER: every layout with a table in C.ROLE.
C.STYLE_GROUPS = { { "classic", C.CLASSIC_ORDER }, { "role", C.ROLE_ORDER }, { "famed", C.FAMED_ORDER },
	{ "mid", C.MID_ORDER }, { "wild", C.WILD_ORDER } }
C.STYLE_ORDER, C.BOARD_ORDER = {}, {}
C.CORNERS = { flanks = true, open = true, stack = true }
C.RACKED = { flanks = true }
C.ROLES = {}
for _, group in ipairs(C.STYLE_GROUPS) do
	for _, style in ipairs(group[2]) do
		C.STYLE_ORDER[#C.STYLE_ORDER + 1] = style
		if group[1] ~= "classic" then
			C.STYLES[style], C.CORNERS[style], C.RACKED[style], C.ROLES[style] = true, true, true, true
			C.BOARD_ORDER[#C.BOARD_ORDER + 1] = style
		end
	end
end
C.STYLE = "console"
-- A layout that needs room: the least screen it fits, in the interface's units (wide: across, tall: up). C.Fits:
-- whether a layout fits a screen that size (its height unread when not given), and why not in the player's words.
-- A way needs what its layout does. (The healer's band under you leaves room at its ends for your frames and your
-- tracked bars, and under your feet for forty, only on a screen this large: Healer side then. Wings needs room
-- beside its edges.)
C.FITS = { hearth = { wide = 1800 }, healer = { wide = 1500, tall = 1050 }, wings = { wide = 1500 } }
function C.Fits(style, width, height)
	local least = C.FITS[style] or C.FITS[C.Base(style)]
	if least and least.wide and width < least.wide then return false, "Needs a wider screen" end
	if least and least.tall and height and height < least.tall then return false, "Needs a taller screen" end
	return true
end
-- The layouts by role, as the design board has them on a screen 1080 tall (offsets from the screen's middle, y up;
-- the board's offsets anchored to the middle grow with the screen, by its height over 1080, never under ROLE_LEAST):
--   bars      the housing's top edge (the bars hang under it, the pet bar and the experience bar under them)
--   unitX, unitY   your frame's and your target's centres (mirrors). Your target's target hangs under your target
--             at its inner end, your pet under you at yours, your focus under your pet (Parts.lua, P.Role).
--   threat    the threat meter: under = the frame it hangs under ("targettarget" or "target"), its left edge on that
--             frame's border; or beside = "target" (a seam outside it, its top on your target's); w its width;
--             rows the most it shows
--   group     the party and raid: { x, y, w, h } its centre and size, or { left = true, y, w, h } on the group
--             column's left edge (the screen's left, past the raid manager's tab), or { under = true, w, h } right
--             under your character, over the cooldown manager; party: "row" (four across) or "column" (stacked);
--             raid: the raid frames' grouping (Enum.RaidGroupDisplayType key); near: ShyFrames' party is a
--             column this wide beside your frames, whatever the group's place and width, which are the raid's
--             then (Parts.lua, out.partyAt). Every role with a column has it: one rule, one width. low: ShyFrames'
--             party is one row under your character on the cooldown manager, one cell tall, while the group's
--             place is the raid's (five rows of raid cells can't stand under your character)
--   chat      the corners' height (chat and the meter alike: mirrors)
--   combat    the meter shows only in a fight (the minimal layout)
--   order     the bars from the floor up, when it is to be another than C.ORDER
--   reveal    every bar but the main one shows only while you point at the bars (Drawers.lua): faded, never
--             hidden, so their keys work all the while
-- The famed and the wild ones have more to say:
--   bars      none: the bars stay on the floor
--   unitY     none: your frames as low as the bars let them
--   frames    where your frames stand when not either side of your character with the small ones hung under them:
--             "low": on the bars' shoulders, the small ones over them; "corner": the top left's, your target right
--             of you
--   mapHead   which side of a low map its header stands: "foot" (the map over it, opening upward) or "top" (the map
--             hung under it). Unsaid: at its foot in the screen's lower half.
--   plays     "healer" or "tank": the role it is made for (the game is told; ShyFrames' party is the healing grid)
--   map       where the minimap stands when not at the top right: "low" the bottom right corner (the meter on its
--             roof), "mid" on the floor in the middle with the bars a block either side (C.FITS: the screen it needs).
--             The minimap's column keeps the top right in each (Layout.lua's now.low, Arrange.lua)
--   meter     "chat": the meter stands on chat's roof at its width, the bottom right corner left to the map or to
--             nothing. What stands "over chat" stands over the two.
--   wing      chat's and the meter's width, as a share of the size's (1 when not said)
--   threat    over = "meter" | "chat": standing on that roof at its width; over = "target": over your target's
--             frames
--   group     over = "chat" | "meter": on that roof at its width; corner = true: the top left's, under your frames
--             when they have it
C.ROLE = {
	-- By role. Damage: your frames and your target's close either side of your character, the bars under your feet.
	center = { bars = -249, unitX = 290, unitY = -150, chat = 190,
		threat = { beside = "target", w = 200, rows = 4 },
		group = { left = true, y = -40, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Healing, the group in the middle: your party a row right under your character, a raid a band of its groups
	-- there, as tall as your character's room leaves it (Parts.lua). Your frames out at the band's ends.
	healer = { plays = "healer", bars = -345, unitX = 460, unitY = -150, chat = 190,
		threat = { under = "targettarget", w = 220, rows = 3 },
		group = { under = true, w = 760, h = 200, low = true, near = 165, party = "row", raid = "SeparateGroupsVertical" } },
	-- Healing from the side: your party and a raid left of your character, where many healers keep them, your frames
	-- under the group's inner end and its mirror.
	healerside = { plays = "healer", bars = -345, unitX = 280, unitY = -190, chat = 190,
		threat = { under = "targettarget", w = 220, rows = 3 },
		group = { x = -440, y = 40, w = 380, h = 340, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	tank = { plays = "tank", bars = -264, unitX = 280, unitY = -140, chat = 190,
		threat = { beside = "target", w = 220, rows = 8 },
		group = { left = true, y = -60, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	minimal = { bars = -244, unitX = 230, unitY = -170, chat = 150,
		threat = { under = "targettarget", w = 190, rows = 2 },
		group = { x = -520, y = -90, w = 300, h = 260, near = 165, party = "column", raid = "SeparateGroupsHorizontal" },
		combat = true, order = { "main", "bar2", "bar3" }, reveal = true },
	-- Famed. As the game began: you and your target in the top left corner, your party down the edge under you.
	throwback = { frames = "corner", chat = 190,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- For a small screen: two rows along the floor, small narrow chat, your party between you and your target.
	fineline = { frames = "low", unitX = 260, chat = 130, wing = 0.85,
		threat = { over = "target", w = 190, rows = 3 },
		group = { x = -470, y = 40, w = 400, h = 300, low = true, party = "row", raid = "SeparateGroupsVertical" } },
	-- For a wide screen: the fight in the middle, chat with the meter on it and your group up the left edge, the
	-- map and the quests down the right. The floor between them is the world's.
	wings = { bars = -249, meter = "chat", unitX = 290, unitY = -150, chat = 160,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- The map in the middle. On the floor between the bars' two blocks, you over yours, your target over the other.
	hearth = { frames = "low", map = "mid", mapHead = "foot", unitX = 300, chat = 190,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
}
-- The ways with the map low: the layout's own table, the map in the bottom right corner.
for base, low in pairs(C.LOW) do
	local way = {}
	for key, value in pairs(C.ROLE[base]) do way[key] = value end
	way.map = "low"
	C.ROLE[low] = way
end
-- The bars a layout is drawn for: its rows and its side bars as it is first shown and first worn, yours to change
-- after. Only what isn't every bar is said here.
C.WEARS = { fineline = { rows = 2 }, finelinelow = { rows = 2 } }
function C.Wears(style)
	local w = C.WEARS[style]
	return { rows = w and w.rows or #C.ORDER, left = not (w and w.left == false), right = not (w and w.right == false) }
end
-- The role a layout is made for: "healer", "tank" or nil.
function C.Plays(style)
	local role = C.ROLE[style]
	return role and role.plays or nil
end
-- Your character's room: the screen's middle, `wide` of its width across, from `foot` to `top` of its height up.
-- No layout stands your party or a raid in it. C.Character: that room on a screen that size, { l, b, r, t }.
-- `give`: a party row under your character may reach this share of the screen's height into the room's foot, where a
-- short screen leaves it no lower place (your feet stand over it). Never more, and never in the middle. `band`: the
-- healer's raid band, five rows of the least cells that read, as far (your feet still stand over it).
C.CHARACTER = { wide = 0.22, foot = 0.30, top = 0.72, give = 0.06, band = 0.11 }
function C.Character(width, height)
	local Z = C.CHARACTER
	return { -width * Z.wide / 2, height * Z.foot, width * Z.wide / 2, height * Z.top }
end
-- Whether a rect { l, b, r, t } (x from the screen's middle) keeps out of your character's room on a screen that
-- size: beside it, over it, or under its foot and the give.
function C.ClearOfCharacter(rect, width, height, give)
	local z, Z = C.Character(width, height), C.CHARACTER
	if rect[3] <= z[1] + C.HAIR or rect[1] >= z[3] - C.HAIR then return true end
	if rect[2] >= z[4] - C.HAIR then return true end
	return rect[4] <= height * (Z.foot + (give or Z.give)) + C.HAIR
end
C.ROLE_BASE, C.ROLE_LEAST = 1080, 0.85   -- the board's screen height; the least its middle offsets shrink to
-- How much the board's offsets anchored to the middle grow on a screen `height` tall.
function C.RoleScale(height)
	return max(C.ROLE_LEAST, (height or C.ROLE_BASE) / C.ROLE_BASE)
end
-- The pet bar: ten of the game's small buttons (`base` across at full size), in a deck of the housing's make as
-- wide as they are. Its buttons are the bars' own size and gap (C.PET.row), each under a button of the bar above.
-- Every class has it, in every layout: whoever the game shows a pet bar for (a pet of your own, or one you have
-- for a while: a mind you took over). Under the main housing: under the experience bar while that stands under
-- the console, right under the bars when it doesn't. Its room is kept there whether the bar shows or not, so
-- nothing moves when it does.
-- `row` is the size and spacing the layout writes, and the button and gap those come to on screen; `pad` is the
-- slim piece's reach round a bar that stands anywhere else (PetBar.lua); `was` the slim row a layout from before
-- the deck kept under the bars, by role (Layout.lua, L.Drop).
C.PET = { count = 10, base = 30, pad = 4, was = 35 }
C.PARTY = 0.78   -- ShyFrames' party row over the plates, in a classic layout: as tall as this share of a plate
-- ShyFrames' plates as they ship: as tall as the game's frame (its Layout.lua's L.HEIGHTS.game) at its size (its
-- db.size). PLATES: their room on the housing, with the seam under them. The flanks keep that room over the bars
-- whether the plates stand there or not, so their racks never shrink with your frames off or moved.
C.FRAMES = { height = 64, size = 0.94 }
C.PLATES = C.FRAMES.height * C.FRAMES.size + C.SEAM
-- Less than this apart is rounding, not one thing standing over another.
C.HAIR = 0.5
-- Closer than this is the same size: what floating point leaves over a sum that fits exactly.
C.EPS = 0.001
C.SIDES = 4   -- a rect's sides ({ l, b, r, t }), or a reach's
C.SAME = 0.01 -- closer than this, a frame read back stands where it was put
-- The housing's frame level, the racks' and the pet deck's with it (LOW strata: under the bars' buttons, over
-- chat's window); the brackets of its panel; and where a piece stands until Arrange.lua gives it a home.
C.HOUSING_LEVEL, C.BRACKETS, C.PLACEHOLDER = 30, 10, 300
C.SHELF = C.SEAM             -- between the floor and what lies under it
C.DECK = Shy.HUD.COLUMN     -- deck width: the column's (the map's panel, the quests)
C.RACK_COLUMNS, C.RACK_ROWS = 2, 6
-- The flanks' racks are sized as beside two rows of bars and the plates on them, however many rows are on: the shape
-- they had while bars grew with you. Beside three they'd stretch tall, with small buttons.
C.FLANK_ROWS = 2
-- The rack shapes (columns, rows) the console once chose among, the one filling its wing best (Shape). Kept to
-- tell a console set up with another shape than it has now (rack.reshaped).
C.RACK_SHAPES = { { 2, 6 }, { 3, 4 }, { 4, 3 }, { 6, 2 } }
C.SHELF_COLUMNS = 6          -- buttons across a shelf (the open console's side bars)
-- The one shape each console's side bars keep, whatever is on, at every size, with your frames or without: the
-- number row reads across it, so a shape that moved would move your keys. Only the buttons' size fits the room.
-- The console's stand at its wings' ends, two across: the one shape with room for both on every screen. The open
-- one's are shelves at the bars' size (`shelf`).
C.RACK_SHAPE = { console = { 2, 6 }, flanks = { 3, 4 }, open = { C.SHELF_COLUMNS, 2, shelf = true } }
for _, style in ipairs(C.BOARD_ORDER) do C.RACK_SHAPE[style] = { 4, 3 } end
-- A screen too narrow for that shape beside chat and the meter: the tighter ones tried after it, in this order, so
-- a side bar that is on always has a rack. One shape a screen, for both bars; each reads 1 at the top left, across,
-- then down. C.LADDER: each console's rungs.
C.RACK_TIGHTER = { { 4, 3 }, { 3, 4 }, { 2, 6 } }
C.LADDER = {}
for style, shape in pairs(C.RACK_SHAPE) do
	local rungs = { shape }
	for _, tighter in ipairs(C.RACK_TIGHTER) do
		if tighter[1] < shape[1] then rungs[#rungs + 1] = tighter end
	end
	C.LADDER[style] = rungs
end
C.BUTTONS = 12               -- across a bar
-- Bottom bars from the floor up: the main bar is the top row (the reverse of Blizzard's default stack).
C.ORDER = { "bar3", "bar2", "main" }
-- The stack: the side bars are rows too, under the bottom bars (the first side bar, for food and potions, lowest).
C.STACK_ORDER = { "right", "left", "bar3", "bar2", "main" }
-- Unscaled action button slot (ActionBarButtonContainerTemplate, Blizzard_ActionBar/Shared/ActionBarTemplate.xml).
C.BUTTON = 45
-- The game's gryphons at the main bar's ends (Camelot's MainMenuBarEndCaps): each 154 x 95, as big as the game draws
-- them at its own bars' size (`size` of that, whatever ours are). The game lays
-- its own `toes` in over the bar, where their toes meet its end; ours come in until the toes stop `gap` short of the
-- buttons, their feet on the foot of the bars' background: the housing, or the game's own bar art, `art` under the bar
-- (MainActionBar.xml's BorderArt). Ours stand in for the game's (Housing.lua); GryphonReach is how far one stands out
-- past the bars at `scale`, which the layouts keep clear. On the game's own bars (no layout of ours) each stands just
-- where the game's end cap `cap` is: the left by the main bar, the right past the bags, or wherever Edit Mode moved it.
C.GRYPHON = { w = 154, h = 95, toes = 30, gap = 10, size = 1, art = 5, level = 100, sublevel = 5,
	sides = {
		{ key = "left", atlas = "ui-hud-actionbar-gryphon-left", point = "RIGHT", to = "LEFT", x = 1, cap = "LeftEndCap" },
		{ key = "right", atlas = "ui-hud-actionbar-gryphon-right", point = "LEFT", to = "RIGHT", x = -1, cap = "RightEndCap" },
	} }
function C.GryphonK()
	return C.GRYPHON.size
end
-- How far in over the bars' end one stands: its toes `gap` short of the buttons.
function C.GryphonIn(k)
	return C.GRYPHON.toes * k - C.GRYPHON.gap
end
function C.GryphonReach(scale)
	local k = C.GryphonK(scale)
	return C.GRYPHON.w * k - C.GryphonIn(k)
end
-- Bar settings used: 80% of 45 = 36; padding scales with the button, so 3 gives 2.4. Twelve across = 458.
C.ICON = 80
C.SPACING = 3
-- (A bar's spacing is drawn at its buttons' size: 3 at 80% is 2.4 on screen.)
local function PetMake(icon, spacing)
	local button, gap = C.PET.base * icon / 100, spacing * icon / 100
	return { icon = icon, spacing = spacing, button = button, gap = gap,
		width = C.PET.count * button + (C.PET.count - 1) * gap }
end
C.PET.row = PetMake(C.ICON * C.BUTTON / C.PET.base, C.SPACING * C.PET.base / C.BUTTON)
-- The group column: the raid frames five to a row from the top left corner, past the tab the raid
-- manager leaves at the screen's edge when it is folded away (222 wide, folded to 22 showing).
C.RAID_TAB = 22
C.RAID_CELLS = 5
C.RAID_H = { compact = 40, roomy = 44, grand = 48 }   -- a raid frame's height by size
C.RAID_W = { least = 72, most = 144, step = 2 }        -- a raid frame's width: Edit Mode's slider, in its steps

local function Round(v) return floor(v + 0.5) end

-- A row under the minimap (the micro menu, the bag bar) at the largest size its slider has that fits
-- `room` across, never smaller than the slider's least: `natural` is the row at 100% ({ w, h }),
-- `limits` { min, max, step } in percent. Returns { w, h, percent } (written into `into`, if given).
function C.RowFit(natural, room, limits, into)
	local step = limits[3] or 1
	local percent = floor(room / natural.w * 100 / step) * step
	percent = max(limits[1], min(limits[2], percent))
	into = into or {}
	into.w, into.h, into.percent = natural.w * percent / 100, natural.h * percent / 100, percent
	return into
end

-- A drawer's pull (Shy.Drawer's): the menu's is the header of its tray, a console piece's (C.HEAD, top
-- edge to the line's foot), and tucked it is a piece folded away, the header alone (C.PULL: UI.FOLDED, as the
-- deck's quests folded); a rack's is a grip C.GRIP wide astride the seam beside it, which is exactly the gap
-- between the dock's buttons and the rack's (a pad, the seam, a pad).
C.HEAD = Shy.UI.HEAD_STRIP + Shy.UI.LINE
C.PULL = Shy.UI.FOLDED
C.GRIP = 2 * C.PAD + C.SEAM

-- The system column's rows, from `now`: the screen (screen, height), the minimap (map.width, map.height,
-- a seam in from the top right corner) and the rows (column.menu, column.bags: RowFit's, or nil for none).
-- The rows stand in a tray of the console's make as wide as the column, its right edge on the map's, each
-- row in its middle, a seam apart and a pad over its foot. `under`: what the tray hangs a seam under: the
-- map's foot (nil), or the guide's while the deck stands in the column (Arrange.lua, Parts.lua). Edit
-- Mode's sliders stop at 70 and 75%, so as the layout has them a row can be wider than the map, and the
-- tray with it; `fit`: Shy.HUD homes the game's frames (Arrange.lua) and can size them, so a row wider
-- than the map's room is made to fit it (`scale`, by row) and the tray is never wider than the column.
-- There a row is laid as it stands: at the size the layout in use keeps it at (row.stands, in percent), which
-- a setup wrote for the map as it was then and need not be the one that fits the map now.
-- With the menu in a drawer (now.drawer) its `pull` is the tray's header (C.PULL), the rows a seam under
-- its line; and while the drawer is tucked (now.tucked) the column keeps only the pull's room: the tray
-- slides down out of it over what hangs below. Without one the rows stand a pad under the tray's top.
-- Returns rects as { left, bottom, right, top } (x from the screen's middle, y from its foot): `menu`,
-- `bags`, `tray` (under the pull), `pull`; `rows` (the room kept under `top`; 0 with nothing) and `foot`
-- (the bottom of that room, or `under`). `now.right`: where its right edge stands (from the screen's middle), when not
-- a corner's inset from the screen's edge: the minimap panel's (Arrange.lua).
-- `into`: a table of the caller's to write the answer into, its tables kept for the next (what was there is gone).
local COLUMN = { KEYS = { "menu", "bags" }, SIZE = { menu = "menuSize", bags = "bagsSize" } }
function COLUMN.Part(spare, key)
	if not spare then return {} end
	local t = spare[key]
	if t then wipe(t) else
		t = {}
		spare[key] = t
	end
	return t
end
function COLUMN.Rect(spare, key, l, b, r, t)
	local rect = COLUMN.Part(spare, key)
	rect[1], rect[2], rect[3], rect[4] = l, b, r, t
	return rect
end
function C.Column(now, under, fit, into)
	local half, H = now.screen / 2, now.height
	-- (Under the bars stacked on the screen's top edge: now.topStack.)
	local right, y = now.right or (half - C.CORNER), under or (H - C.CORNER - (now.topStack or 0) - now.map.height)
	local spare
	if into then
		spare = into.spare or {}
		wipe(into)
		into.spare = spare
	end
	local out = into or {}
	out.right, out.top, out.rows, out.foot, out.scale = right, y - C.SEAM, 0, y, COLUMN.Part(spare, "scale")
	local room = now.map.width - 2 * C.PAD
	local rows, wide = COLUMN.Part(spare, "rows"), 0
	for _, key in ipairs(COLUMN.KEYS) do
		local row = now.column and now.column[key]
		if row then
			local stands = (fit and row.stands) and row.stands / row.percent or 1
			local w, h = row.w * stands, row.h * stands
			local k = (fit and w > room) and room / w or 1
			local size = COLUMN.Part(spare, COLUMN.SIZE[key])
			size.w, size.h = w * k, h * k
			rows[key] = size
			out.scale[key] = k
			wide = max(wide, w * k)
		end
	end
	if wide <= 0 then return out end
	local left = right - max(now.map.width, wide + 2 * C.PAD)
	y = out.top
	local top = y
	if now.drawer then
		out.pull = COLUMN.Rect(spare, "pull", left, y - C.PULL, right, y)
		top = y - C.PULL
		y = y - C.HEAD - C.SEAM
	else
		y = y - C.PAD
	end
	for _, key in ipairs(COLUMN.KEYS) do
		local row = rows[key]
		if row then
			local r = right - C.PAD - floor((right - left - 2 * C.PAD - row.w) / 2 + 0.5)
			out[key] = COLUMN.Rect(spare, key, r - row.w, y - row.h, r, y)
			y = y - row.h - C.SEAM
		end
	end
	out.tray = COLUMN.Rect(spare, "tray", left, y + C.SEAM - C.PAD, right, top)
	out.foot = (now.tucked and out.pull) and out.pull[2] or out.tray[2]
	out.rows = out.top - out.foot
	return out
end

-- What a rack stands beside, its host: the outermost piece of the console on that side. In the console
-- that is the wing (the meter at the right, chat at the left; the housing where a wing is missing); in
-- the corner layouts the racks stand at the housing's sides, so the housing (the dock). side 1 right,
-- -1 left. Returns { left, bottom, right, top }.
function C.Host(g, side)
	-- (The map in the middle: the side bars lie between the map and the corner. The host is what is level with the
	-- grip's end: the map for the right rack, the two bars' block too; for a left bar alone the meter, the map with
	-- no meter.)
	local row = g.x and g.low and g.rack.rects[side]
	if row then
		local by = side < 0 and g.meter and g.meter.art or g.low
		return { by[1], row[2], by[3], row[4] }
	end
	if not C.CORNERS[g.style] then
		if side > 0 and g.meter then return g.meter.art end
		if side < 0 and g.chat then return g.chat.art end
	end
	local h = g.housing
	return { h.left, h.bottom, h.right, h.top }
end

-- A rack's grip: the pull of its drawer, C.GRIP wide astride the seam between the rack and its host
-- (C.Host), as tall as the host. It belongs to the host: it shows while the mouse is on that piece
-- (Drawers.lua). nil with no rack there.
function C.Grip(g, side)
	local r = g.rack and g.rack.rects and g.rack.rects[side]
	if not r then return nil end
	local centre = (side > 0 and r[1] or r[3]) - side * C.SEAM / 2
	local host = C.Host(g, side)
	return { centre - C.GRIP / 2, host[2], centre + C.GRIP / 2, host[4] }
end

-- A raid frame's size for a console size: as wide as a fifth of the wing allows, in the slider's steps
-- of 2 from 72 to 144 (compact 72, roomy 76, grand 94), and the size's height.
function C.Raid(size, into)
	local def = C.SIZES[size] or C.SIZES[C.DEFAULT]
	local w = floor(def.wing / C.RAID_CELLS / C.RAID_W.step) * C.RAID_W.step
	into = into or {}
	into.w, into.h = max(C.RAID_W.least, min(C.RAID_W.most, w)), C.RAID_H[size] or C.RAID_H[C.DEFAULT]
	return into
end

-- Frame rectangle in UIParent units as left, bottom, right, top. nil when off
-- screen, false when the rect is secret (it can be, when the anchoring is).
function C.Rect(frame)
	local visible = frame:IsVisible()
	if issecretvalue(visible) then return false end
	if not visible then return nil end
	local left, bottom, width, height = frame:GetScaledRect()
	if left == nil then return nil end
	if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height) then return false end
	local originX, originY = UIParent:GetScaledRect()
	local scale = UIParent:GetEffectiveScale()
	left, bottom = (left - originX) / scale, (bottom - originY) / scale
	return left, bottom, left + width / scale, bottom + height / scale
end

-- Housing rect around a block of bars. `head` overrides the top lip (see Build).
function C.Wrap(left, bottom, right, top, head)
	return left - C.PAD, bottom - C.RIM, right + C.PAD, top + (head or C.LIP)
end

local function Reach(wing)
	if not wing then return 0, 0, 0, 0 end
	return wing[1] or 0, wing[2] or 0, wing[3] or 0, wing[4] or 0
end

local function Clamp(v, range) return max(range[1], min(range[2], Round(v))) end

-- A window's art rect from its own rect and its art's reach.
local function Art(left, bottom, width, height, reach)
	local l, t, r, b = Reach(reach)
	return { left - l, bottom - b, left + width + r, bottom + height + t }
end

-- An upright block of side-bar buttons in a housing: `columns` x `rows` at `percent`.
local function Upright(percent, columns, rows)
	local k = percent / 100
	local block = (rows * C.BUTTON + (rows - 1) * C.SPACING) * k
	local width = (columns * C.BUTTON + (columns - 1) * C.SPACING) * k + 2 * C.PAD
	return block, width
end

-- The largest slider step of button size whose `rows` fit `room`, at most `cap`.
local function Fit(room, rows, limits, cap)
	local step = limits.iconSize[3] or 1
	local percent = room / (rows * C.BUTTON + (rows - 1) * C.SPACING) * 100
	percent = floor(percent / step) * step
	return max(limits.iconSize[1], min(limits.iconSize[2], cap or limits.iconSize[2], percent))
end

-- The shape of a rack for `room` of height: of `shapes` (C.RACK_SHAPES unless said), one that fits
-- before any that overflows; of those, the one whose rows fill the most of it
-- (a wing's worth of tiny buttons with bands of housing above and below is no
-- rack), fills within a twentieth counting as equal; then the bigger buttons,
-- then the earlier shape. Returns percent, columns, rows, block height, housing width, whether it fits.
-- least: the buttons' size they never go under; a shape too tall for the room at it stands taller than
-- the room, the flattest that does.
local NEAR = 0.05
local function Shape(room, limits, cap, least, shapes)
	local best
	for _, shape in ipairs(shapes or C.RACK_SHAPES) do
		local percent = Fit(room, shape[2], limits, cap)
		if least then percent = max(percent, min(least, cap or limits.iconSize[2])) end
		local block, width = Upright(percent, shape[1], shape[2])
		local fits = block <= room + C.EPS
		local fill = fits and block / max(room, 1) or room / block
		local better = not best
			or (fits and not best.fits)
			or (fits == best.fits and (fill > best.fill + NEAR or (fill > best.fill - NEAR and percent > best.percent)))
		if better then
			best = { fits = fits, fill = fill, percent = percent, columns = shape[1], rows = shape[2], block = block, width = width }
		end
	end
	return best.percent, best.columns, best.rows, best.block, best.width, best.fits
end

-- The room a rack fills beside the housing, floor to the plates' top, less its two rims, whatever is on: the
-- flanks' as beside their rows (g.topFlank), the layouts by role's as beside every row (g.topAll).
-- (The open one's, where its shelves have no room: as tall as the bars alone, with your frames on them or not, so
-- the same shape and size stand either way.)
function C.RackRoom(g)
	local top = g.style == "flanks" and g.topFlank or g.topAll
	return top + (g.style == "open" and 0 or g.plates) - g.floor - 2 * C.RIM
end
-- A racked layout's racks: its shape on this screen (g.rackShape, the rung picked; else its own, C.RACK_SHAPE) at
-- the buttons' size that fills their room.
-- -> percent, columns, rows, block height, housing width, whether it fits their room
function C.Racks(g, limits)
	return Shape(C.RackRoom(g), limits, C.ICON, nil, { g.rackShape or C.RACK_SHAPE[g.style] })
end

-- How wide a console's side bars are beside the housing as `shape` (a rack's or a shelf's housing, without the seam
-- to it), and whether that shape fits the height they have.
local function Across(g, limits, shape)
	if shape.shelf then return C.SHELF_COLUMNS * g.button + (C.SHELF_COLUMNS - 1) * g.gap + 2 * C.PAD, true end
	local was = g.rackShape
	g.rackShape = shape
	local _, _, _, _, width, fits = C.Racks(g, limits)
	g.rackShape = was
	return width, fits
end

-- The shape a corner console's side bars take on this screen: the first rung of its ladder (C.LADDER) that fits
-- their height and that `fits` beside (its width given). None does: its own, and the bars go without a rack.
-- Kept as g.rackShape, its place on the ladder as g.rung (nil: none fits).
local function Rung(want, g, fits)
	local ladder = C.LADDER[g.style]
	g.rackShape, g.rung = C.RACK_SHAPE[g.style], nil
	for i, shape in ipairs(ladder) do
		local width, tall = Across(g, want.limits, shape)
		if tall and fits(width) then
			g.rackShape, g.rung = shape, i
			break
		end
	end
end

-- How wide the side bars beside the housing are in a corner layout (a flank's or a shelf's housing, without
-- the seam to it); 0 where the layout has none beside it (the stack) or none is on.
local function Beside(want, g)
	if not (want.rackLeft or want.rackRight) or not g.rackShape then return 0 end
	return (Across(g, want.limits, g.rackShape))
end

-- The corner layouts' chat and meter: mirrors of each other in the screen's bottom corners, each a seam
-- in from the edges, as wide as the size's wing, up to the roof (the meter's height in its slider's
-- steps, rounded up as Build rounds the roof, so both tops are on one line).
-- On a screen too narrow for that the wings give way, both alike, so each stays a seam clear of what stands
-- at the middle's side: the housing, its side bars and ShyFrames' small frames beside the plates (want.beside,
-- the wider side's). Never under the windows' least: when that doesn't fit beside the small frames they go
-- up on the wings' roofs, flush with their inner ends, as in the console (g.roofed), and the side bars stay
-- while a least wing fits beside them (as in the console: the wings shrink first, a side bar goes last).
local function Corners(want, g, size)
	local limits = want.limits
	local half = want.screen / 2
	local cl, ct, cr, cb = Reach(want.chat)
	local ml, mt, mr, mb = Reach(want.meter)
	local line = g.wingTop
	g.line = line
	local least = max(limits.chatWidth[1] + cl + cr, want.meter and limits.meterWidth[1] + ml + mr or 0)
	-- (The map in the middle, the bars a block either side of it: the middle reaches as far as the left block does.)
	local core = (g.x and -g.housing.left or g.housing.right) + g.cap
	local function Room(inner) return floor(half - C.CORNER - inner - C.SEAM) end
	-- The side bars' shape: the widest of the console's ladder a least wing fits beside (and a map in the corner,
	-- which keeps its width).
	if not g.x and C.LADDER[g.style] and (want.rackLeft or want.rackRight) then
		local corner = g.role and g.role.map == "low" and want.low and want.low.width or 0
		local need = max(least, corner)
		Rung(want, g, function(across) return Room(core + C.SEAM + across) >= need end)
	end
	local bars = g.x and 0 or Beside(want, g)
	local racks = bars > 0 and core + C.SEAM + bars or core
	local small = g.plates > 0 and want.beside and max(want.beside.left or 0, want.beside.right or 0) or 0
	local room = Room(max(racks, small > 0 and core + C.SEAM + small or core))
	if small > 0 and room < least then
		g.roofed = true
		room = Room(racks)
	end
	if room < least then room = Room(core) end
	-- (A layout's own share of the size's width: role.wing.)
	local wing = min(Round(size.wing * (g.role and g.role.wing or 1)), room)
	-- The map away from the top right (want.low, the layout's map). "low": the bottom right corner is the map's, and
	-- the meter stands on its roof at its width, as tall as it would stand in the corner. "mid": on the floor in
	-- the middle, between the bars' two blocks.
	local low, where = want.low, g.role and g.role.map
	if low and where == "mid" then
		g.low = { -low.width / 2, g.housing.bottom, low.width / 2, g.housing.bottom + low.height }
	elseif low then
		g.low = { half - C.CORNER - low.width, C.CORNER + g.lift, half - C.CORNER, C.CORNER + g.lift + low.height }
	end
	low = where == "low" and low or nil
	local width = Clamp(wing - cl - cr, limits.chatWidth)
	-- (ShyPanel's bars under chat and under the meter: both stand up by the taller stack, want.facts. The corners
	-- stand on the bars stacked on the screen's bottom edge too, g.lift.)
	local fa, lift = want.facts or 0, g.lift
	g.chat = {
		width = width,
		height = Clamp(line - C.CORNER - lift - ct - cb - fa, limits.chatHeight),
		right = -half + C.CORNER + cl + width,
		bottom = C.CORNER + lift + cb + fa,
	}
	g.chat.art = Art(g.chat.right - width, g.chat.bottom, width, g.chat.height, want.chat)
	-- The meter: the bottom right corner's (on the low map's roof), or on chat's roof at its width (role.meter).
	local stacked = g.role and g.role.meter == "chat"
	if want.meter then
		local step = limits.meterHeight[3] or 1
		local height = math.ceil((line - C.CORNER - lift - mt - mb - (stacked and 2 or 1) * fa) / step - C.EPS) * step
		local across = stacked and g.chat.art[3] - g.chat.art[1] or (low and low.width or wing)
		local meterWidth = Clamp(across - ml - mr, limits.meterWidth)
		g.meter = {
			width = meterWidth,
			height = min(max(height, limits.meterHeight[1]), limits.meterHeight[2]),
			left = stacked and g.chat.art[1] + ml or half - C.CORNER - mr - meterWidth,
			bottom = (stacked and g.chat.art[4] + C.SEAM or low and g.low[4] + C.SEAM or C.CORNER + lift) + mb + fa,
		}
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		-- (The top of what stands in the bottom left corner, where chat isn't the last of it.)
		if stacked then g.leftTop = g.meter.art[4] end
	end
	-- What stands in the bottom right corner, highest: the meter, the low map, or nothing (nil).
	g.corner = g.meter and not stacked and g.meter.art or (low and g.low) or nil
	g.wings = { left = g.chat.art[1], right = g.corner and g.corner[3] or g.housing.right + g.cap }
	-- It begins here: or the screen's edge.
	g.cornerLeft = g.corner and min(g.corner[1], low and g.low[1] or g.corner[1]) or half - C.CORNER
end

-- The map in the middle (a layout's map = "mid"): the bars are a block left of it (the housing, Build's g.x) and the
-- side bars a block right of it, the housing's twin: one frame on the housing's floor, each bar a row of twelve at
-- the bars' size, a bar's gap apart as the housing's rows are: the number row, and under it the same with Shift.
-- The block is the first rack's (rack.joined: it holds both bars, and the second has no rack of its own). One bar
-- alone is a rack as any other, its row on the floor. (A bar can't be cut in two round the map: the game lays a
-- bar's buttons out as one block.)
local function Decked(want, g)
	local h = g.housing
	local l, r = -h.right, -h.left
	local both = want.rackLeft and want.rackRight
	local lower = h.bottom + C.RIM
	local upper = both and lower + g.pitch or lower
	local top = upper + g.button + C.LIP
	local block = { l, h.bottom, r, top }
	g.rack = {
		kind = "flank", flat = true, columns = C.BUTTONS, rows = 1,
		percent = C.ICON, width = r - l, bottom = lower,
		lines = 1, icons = C.BUTTONS,
		foot = h.bottom, top = top,
		left = want.rackLeft and true or false, right = want.rackRight and true or false,
		joined = both and true or false,
		slots = { [1] = { -g.x - g.width / 2, lower }, [-1] = { -g.x + g.width / 2, upper } },
	}
	g.rack.rects = {
		[1] = want.rackRight and block or nil,
		[-1] = not both and want.rackLeft and block or nil,
	}
	g.left, g.right = h.left - g.cap, r + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- The housing as what stands beside it sees it: its sides out by the gryphons' room (g.cap).
local function Capped(g)
	local h = g.housing
	return { left = h.left - g.cap, right = h.right + g.cap, bottom = h.bottom, top = h.top }
end

-- Open: a shelf of six at either end of the housing, one row beside a single bar, two beside more.
local function Shelves(want, g)
	local half = want.screen / 2
	local h = Capped(g)
	local lines = g.shown > 1 and 2 or 1
	local shelf = C.SHELF_COLUMNS * g.button + (C.SHELF_COLUMNS - 1) * g.gap
	local rackWidth = shelf + 2 * C.PAD
	local bottom = g.floor + C.RIM + g.under
	local top = bottom + lines * g.button + (lines - 1) * g.gap + C.LIP
	-- A shelf needs room between the housing and what stands in the corner on its side.
	local leftOuter = h.left - C.SEAM - rackWidth
	local rightOuter = h.right + C.SEAM + rackWidth
	local rightLimit = g.meter and g.meter.art[1] or half - C.CORNER
	local left = want.rackLeft and leftOuter - C.SEAM >= g.chat.art[3] - C.EPS or false
	local right = want.rackRight and rightOuter + C.SEAM <= rightLimit + C.EPS or false
	g.rack = {
		kind = "shelf", flat = true, columns = C.SHELF_COLUMNS, rows = lines,
		percent = C.ICON, width = rackWidth, bottom = bottom,
		lines = lines, icons = C.SHELF_COLUMNS * lines,
		foot = h.bottom, top = top,
		left = left and true or false, right = right and true or false,
		-- Where each shelf's bar stands: its inner edge and its bottom.
		slots = { [1] = { h.right + C.SEAM + C.PAD, bottom }, [-1] = { h.left - C.SEAM - C.PAD, bottom } },
	}
	g.rack.rects = {
		[1] = right and { h.right + C.SEAM, h.bottom, rightOuter, top } or nil,
		[-1] = left and { leftOuter, h.bottom, h.left - C.SEAM, top } or nil,
	}
	g.left = left and leftOuter or h.left
	g.right = right and rightOuter or h.right
	g.deck = { left = g.chat.art[1], beside = false }
end

-- Stack: the side bars are rows of the housing (Build gave them rows), with no housing of their own.
local function Stacked(want, g)
	local h = g.housing
	g.rack = {
		kind = "row", flat = true, columns = C.BUTTONS, rows = 1,
		percent = C.ICON, width = h.right - h.left, bottom = g.floor + C.RIM,
		lines = 1, icons = C.BUTTONS,
		foot = h.bottom, top = h.top,
		left = want.rackLeft and true or false, right = want.rackRight and true or false,
		slots = { [1] = { -g.width / 2, g.rows.right }, [-1] = { g.width / 2, g.rows.left } },
		rects = {},
	}
	g.left, g.right = h.left - g.cap, h.right + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- Flanks (and the racks of the layouts by role, and the open one's where its shelves have no room): racks a seam
-- off the housing's sides, in the shape the screen has room for (g.rackShape), standing on the
-- floor like it (by role, the bars' raised floor), no taller than the bars and the plates on them, at most the
-- bars' size. A flank needs room between the housing and what stands in the corner on its side.
local function Flanks(want, g)
	local half = want.screen / 2
	local h = Capped(g)
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	-- By role the bars hang from the housing's top, so fewer rows lift the floor. The racks stay where every row
	-- has them, so nothing beside the bars moves as rows come on.
	-- (Bars on the floor grow up from it: the racks stand on it too.)
	local foot = (g.role and g.role.bars) and g.floor - (g.topAll - g.housing.top) or g.floor
	local top = foot + block + 2 * C.RIM
	local leftOuter = h.left - C.SEAM - width
	local rightOuter = h.right + C.SEAM + width
	local rightLimit = g.cornerLeft
	local left = want.rackLeft and leftOuter - C.SEAM >= g.chat.art[3] - C.EPS or false
	local right = want.rackRight and rightOuter + C.SEAM <= rightLimit + C.EPS or false
	g.rack = {
		kind = "flank", flat = rows < columns, columns = columns, rows = rows,
		percent = percent, width = width, bottom = foot + C.RIM,
		lines = rows < columns and rows or columns, icons = columns * rows,
		foot = foot, top = top,
		left = left and true or false, right = right and true or false,
		slots = { [1] = { h.right + C.SEAM + C.PAD, foot + C.RIM }, [-1] = { h.left - C.SEAM - C.PAD, foot + C.RIM } },
	}
	g.rack.rects = {
		[1] = right and { h.right + C.SEAM, foot, rightOuter, top } or nil,
		[-1] = left and { leftOuter, foot, h.left - C.SEAM, top } or nil,
	}
	g.left = left and leftOuter or h.left
	g.right = right and rightOuter or h.right
	g.deck = { left = g.chat.art[1], beside = false }
end

-- The room round the tracked bars inside their housing: the plate's padding (c.m.pad), or more where the look's frame
-- round the housing is thicker than that (the native look's metal line round a small console), so the bars keep
-- BARS_CLEAR off its inner face (UI.LookBorder). In the plan's measure: pixels while `pixels`, else screen units, at
-- `ppu` pixels a unit. Kept as c.barsPad. Every bars' home is sized by it (Parts.lua) and laid in it (Layout.lua).
C.BARS_CLEAR = 2
function C.BarsPad(c, ppu, pixels)
	local flap = ns.Cockpit and ns.Cockpit.flap
	local l, t, r, b = UI.LookBorder(flap and flap.shyLook)
	local want = Round((max(l, t, r, b) + C.BARS_CLEAR) * ppu)
	c.barsPad = max(c.m.pad, pixels and want or want / ppu)
	return c.barsPad
end

-- The whole console from `want`:
--   bar2, bar3        whether those bars are on
--   rackLeft/Right    whether the side bars are on
--   order             bars from the floor up, when it is to be another than the layout's
--   under             height of what lies under the floor (XP bar)
--   plates            ShyFrames plate height on the housing; 0 for none
--   chat, meter       wing art reach { left, top, right, bottom }; meter = false for none
--   beside            ShyFrames' small frames beside the plates: { left, right } widths (0 or nil: none)
--   screen            the screen's width
--   size              key of C.SIZES (C.DEFAULT when nil)
--   style             key of C.STYLES (C.STYLE when nil)
--   limits            chatWidth, chatHeight, meterWidth, meterHeight, iconSize = { min, max, step }
-- What the plan says of the side bars (g.rack), by side (1 right, -1 left):
--   left, right       whether that side's bar has a place: slots[side] = { its inner edge, its foot }
--   rects[side]       the frame round it, its rack: { left, bottom, right, top }. None in the stack (rows of the housing)
--   joined            the two bars stand in one block, the first rack's: rects[1] is round both, and there is no rects[-1]
--   rung              the shape's place on the console's ladder (C.LADDER); nil with no side bar on, or no room for any
--   reshaped          a console set up before the ladder, or the console's one shape, had another shape or none here
-- One pass over one set of inputs (Arrange.lua's): each plan made from them is made once (this one, and
-- Layout.lua's cockpit and its fight). The inputs stay as they are while it lasts, and a plan handed out is only read.
--   C.Pass(now, g)   the pass begins, its plan given;  C.Pass(nil)   it ends
C.pass = {}
function C.Pass(now, g)
	local pass = C.pass
	pass.now, pass.g, pass.c, pass.fight, pass.checked = now, g, nil, nil, nil
end

-- The plan now as Layout.lua keeps it (its L.Plan): the console for those same inputs, made once.
C.kept = {}

function C.Build(want)
	if C.pass.g and want == C.pass.now then return C.pass.g end
	if C.kept.g and want == C.kept.now then return C.kept.g end
	local limits = want.limits
	local size = C.SIZES[want.size] or C.SIZES[C.DEFAULT]
	local style = C.STYLES[want.style] and want.style or C.STYLE
	local role = C.ROLE[style]
	-- ShyFrames' plates stand on the housing in the classic layouts; by role they stand round your character.
	local plates = role and 0 or (want.plates or 0)
	if style == "flanks" then plates = max(plates, C.PLATES) end
	local g = { style = style, plates = plates, role = role }
	g.scale = C.ICON / 100
	g.button = C.BUTTON * g.scale
	g.gap = C.SPACING * g.scale
	g.width = (C.BUTTONS * C.BUTTON + (C.BUTTONS - 1) * C.SPACING) * g.scale
	g.pitch = g.button + g.gap

	-- Bars that are on fill rows from the floor up; off bars get the rows above, where they land if turned on later.
	-- Under the main housing, from it down: the experience bar (want.under, its seam with it), then the pet deck
	-- (its room kept whether a pet bar shows or not, so nothing moves when one does). The experience bar is as
	-- wide as the housing and no wider, the deck as wide as its ten buttons, in the housing's middle: nothing lies
	-- under the wings or the side bars, which stand level with the housing in every layout. The floor stands on
	-- what there is.
	local below = want.under or 0
	local deck = g.button + 2 * C.RIM
	-- (Bars stacked on the screen's bottom edge: the whole console stands on them, want.footStack higher.)
	g.lift = want.footStack or 0
	local deckFoot = C.SHELF + g.lift
	g.xp = deckFoot + deck
	g.floor = g.xp + below + C.SHELF
	g.under = 0
	local on = { main = true, bar2 = want.bar2, bar3 = want.bar3 }
	local sequence = want.order or (role and role.order) or C.ORDER
	if style == "stack" then
		on.right, on.left = want.rackRight, want.rackLeft
		sequence = want.order or C.STACK_ORDER
	end
	local order = {}
	for _, bar in ipairs(sequence) do
		if on[bar] then order[#order + 1] = bar end
	end
	g.shown = #order
	g.stacked = {}   -- the rows in the housing, floor up
	for i, bar in ipairs(order) do g.stacked[i] = bar end
	for _, bar in ipairs(sequence) do
		if not on[bar] then order[#order + 1] = bar end
	end
	-- By role the bars hang from their top edge just under your character's feet (role.bars, from the screen's
	-- middle), with the same under them for every class: the experience bar a seam under the housing, the pet
	-- deck a seam under that. The floor is where that leaves the bottom row. Never so low the lowest of them
	-- leaves the screen.
	if role then
		local height = want.height or C.ROLE_BASE
		g.k = C.RoleScale(height)
		local blockTall = g.shown * g.button + max(0, g.shown - 1) * g.gap
		local function Foot() return g.floor - C.SEAM - below - deck end
		-- (A layout that keeps its bars on the floor: as low as what lies under them lets them.)
		g.floor = role.bars and height / 2 + role.bars * g.k - C.LIP - blockTall - C.RIM or 0
		if Foot() < C.SHELF + g.lift then g.floor = g.floor + C.SHELF + g.lift - Foot() end
		g.xp = g.floor - C.SEAM - below            -- the experience bar's foot (the second status bar stands on it)
		deckFoot = Foot()
	end
	g.rows = {}
	for i, bar in ipairs(order) do g.rows[bar] = g.floor + C.RIM + g.under + (i - 1) * g.pitch end

	local blockTop = g.floor + C.RIM + g.under + g.shown * g.button + (g.shown - 1) * g.gap
	local left, bottom, right, top = C.Wrap(-g.width / 2, g.floor + C.RIM, g.width / 2, blockTop)
	-- The housing's top with every row of bars on (C.ORDER's): the side bars are sized for it (C.RackRoom), so
	-- fewer rows never shrink them.
	local rowsAll = #C.ORDER
	local _, _, _, topAll = C.Wrap(-g.width / 2, g.floor + C.RIM, g.width / 2,
		g.floor + C.RIM + g.under + rowsAll * g.button + (rowsAll - 1) * g.gap)
	g.topAll = max(top, topAll)
	-- The housing's top with the flanks' rows (C.FLANK_ROWS): their racks are sized for it, however many rows are on.
	local _, _, _, topFlank = C.Wrap(-g.width / 2, g.floor + C.RIM, g.width / 2,
		g.floor + C.RIM + g.under + C.FLANK_ROWS * g.button + (C.FLANK_ROWS - 1) * g.gap)
	g.topFlank = topFlank

	local cl, ct, cr, cb = Reach(want.chat)
	local ml, mt, mr, mb = Reach(want.meter)
	-- Roof: level with the plates' top edge, or a step under the housing's top.
	-- A wing `tall` high as the windows can stand: never under their smallest; a whole number, rounded up so the
	-- housing never drops onto its top row; the meter's a slider step, rounded up to one so both wings share the roof.
	local function Stand(tall)
		tall = max(tall, limits.chatHeight[1] + ct + cb)
		if want.meter then tall = max(tall, limits.meterHeight[1] + mt + mb) end
		tall = math.ceil(tall - C.EPS)
		if want.meter then
			local step = limits.meterHeight[3] or 1
			local height = math.ceil((tall - mt - mb) / step - C.EPS) * step
			tall = min(height, limits.meterHeight[2]) + mt + mb
		end
		return tall
	end
	-- (As tall as with every row of bars on, however many you keep: the rows never resize chat and the meter.)
	local tall = Stand((plates > 0 and g.topAll + plates or g.topAll - C.STEP) + size.rise - g.floor)
	g.wingTop = g.floor + tall
	-- By role the bars stand off the floor: chat and the meter keep the corners at the role's height.
	-- (By role, the role's own height at Roomy, risen or lowered by the size picked as the classic layouts are.)
	if role then
		local base = C.SIZES[C.DEFAULT].rise
		g.wingTop = C.CORNER + g.lift + Stand(Round((role.chat + size.rise - base) * g.k))
	end
	-- The housing is always snug: wings that must stand taller than the bars and plates (the windows'
	-- smallest heights, with their art) leave open world over the plates, never a blank housing under them.
	-- The map in the middle (the layout's map = "mid", the map's size given): the bars stand left of it, a seam off
	-- its side. g.x: their middle, from the screen's.
	-- The gryphons' room past the housing on each side (want.gryphons): what stands beside it keeps clear.
	g.cap = want.gryphons and max(0, C.GryphonReach(g.scale) - C.PAD) or 0
	if role and role.map == "mid" and want.low then
		g.x = -(want.low.width / 2 + C.SEAM + g.cap + (right - left) / 2)
		left, right = left + g.x, right + g.x
	end
	g.housing = { left = left, bottom = bottom, right = right, top = top }
	-- The pet deck, under the housing, in its middle.
	local wide = C.PET.row.width + 2 * C.PAD   -- its buttons, and the housing's reach past them
	g.pet = { left = -wide / 2, bottom = deckFoot, right = wide / 2, top = deckFoot + deck }
	g.petRow = deckFoot + C.RIM   -- its buttons' foot
	g.head = top - blockTop   -- housing reach over its top row
	if C.CORNERS[style] then
		Corners(want, g, size)
		if g.x then
			Decked(want, g)
		elseif C.LADDER[style] and not (g.rackShape or C.RACK_SHAPE[style]).shelf then
			Flanks(want, g)
		elseif style == "open" then
			Shelves(want, g)
		else
			Stacked(want, g)
		end
		-- The rung the side bars stand on (nil: none on, or no room for any). One past the shapes a console had
		-- before the ladder says so: a console set up then stands again (rack.reshaped).
		g.rack.rung = g.rung
		g.rack.reshaped = g.rung ~= nil and g.rung > 1 or nil
		-- What lies under the floor is as wide as the main housing: never under the side bars or the corners.
		-- (The map in the middle: under the whole deck, the bars' block and its mirror. The pet deck is under the map.)
		g.span = { left = g.housing.left, right = g.x and -g.housing.left or g.housing.right }
		return g
	end

	-- Racks: the console's one shape (C.RACK_SHAPE) at the button size that best fills the wing's height less two
	-- lips (Shape), at most the bars' size.
	-- (At least the size they'd have with every row on: the roof every row would ask for.)
	local one = C.LADDER.console
	local tallAll = Stand((plates > 0 and g.topAll + plates or g.topAll - C.STEP) + size.rise - g.floor)
	local least = Shape(tallAll - 2 * C.RIM, limits, C.ICON, nil, one)
	-- (The shape the wing once chose for itself, where it was another: a console set up with it stands again.)
	local _, once = Shape(tall - 2 * C.RIM, limits, C.ICON, (Shape(tallAll - 2 * C.RIM, limits, C.ICON)))
	local percent, columns, rows, block, rackWidth = Shape(tall - 2 * C.RIM, limits, C.ICON, least, one)
	-- The wings come down to the racks: the buttons with a lip over and under them, as round the bars, so the
	-- console is one make (the buttons' size moves in steps; the band it left over a rack's rows read as a
	-- thicker rim). Never taller than the roof asked for, nor under a window's smallest. Racks kept at their
	-- size over fewer rows lift the wings to them.
	-- (Side bars on or off, the same: chat and the meter don't change height with them, as they don't with the rows.)
	tall = min(tall, Stand(block + 2 * C.RIM))
	if block + 2 * C.RIM > tall then tall = Stand(block + 2 * C.RIM) end
	g.wingTop = g.floor + tall

	-- Fit the screen: a rack's room (a seam plus its width) comes off both wings
	-- equally, so the console stays symmetric. A rack with no room beside a
	-- minimum-width wing isn't built.
	local half = want.screen / 2
	local past = C.SEAM + rackWidth
	-- (The housing's sides with the gryphons' room: g.cap.)
	left, right = left - g.cap, right + g.cap
	local rackLeft = want.rackLeft and right + C.SEAM + limits.chatWidth[1] + cl + cr + past <= half + C.EPS
	local rackRight = want.rackRight
		and right + (want.meter and C.SEAM + limits.meterWidth[1] + ml + mr or 0) + past <= half + C.EPS
	local room = half - right - C.SEAM
	if rackLeft or (rackRight and want.meter) then room = room - past end
	local wing = min(size.wing, floor(room))

	g.chat = {
		width = Clamp(wing - cl - cr, limits.chatWidth),
		height = Clamp(tall - ct - cb, limits.chatHeight),
		right = left - C.SEAM - cr,   -- the frame's own corner, art excluded
		bottom = g.floor + cb,
	}
	g.chat.art = Art(g.chat.right - g.chat.width, g.chat.bottom, g.chat.width, g.chat.height, want.chat)
	g.left = g.chat.right + cr - (g.chat.width + cl + cr)
	g.right = right
	if want.meter then
		g.meter = {
			width = Clamp(wing - ml - mr, limits.meterWidth),
			height = Clamp(tall - mt - mb, limits.meterHeight),
			left = right + C.SEAM + ml,   -- the frame's own corner, art excluded
			bottom = g.floor + mb,
		}
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		g.right = g.meter.left - ml + (g.meter.width + ml + mr)
	end

	g.rack = {
		kind = "rack", flat = false, columns = columns, rows = rows,
		percent = percent,
		width = rackWidth,
		bottom = g.floor + (tall - block) / 2,                                      -- bar centred in the wing's height
		left = rackLeft and true or false, right = rackRight and true or false,
		lines = columns, icons = columns * rows,   -- upright: Edit Mode's "rows" are its columns
		foot = g.floor, top = g.wingTop,
		rung = (rackLeft or rackRight) and 1 or nil,
		reshaped = once ~= columns or nil,
	}
	g.wings = { left = g.left, right = g.right }   -- wings' outer ends; racks are a seam beyond
	g.rack.slots = {
		[1] = { g.wings.right + C.SEAM + C.PAD, g.rack.bottom },
		[-1] = { g.wings.left - C.SEAM - C.PAD, g.rack.bottom },
	}
	g.rack.rects = {
		[1] = g.rack.right and { g.wings.right + C.SEAM, g.floor, g.wings.right + C.SEAM + rackWidth, g.wingTop } or nil,
		[-1] = g.rack.left and { g.wings.left - C.SEAM - rackWidth, g.floor, g.wings.left - C.SEAM, g.wingTop } or nil,
	}
	if g.rack.left then g.left = g.left - C.SEAM - g.rack.width end
	if g.rack.right then g.right = g.right + C.SEAM + g.rack.width end

	-- Deck beside the console's left end when the screen is wide enough; else on the chat roof (Arrange.lua).
	g.deck = { left = g.left - C.SEAM - C.DECK, beside = g.left - C.SEAM - C.DECK >= -want.screen / 2 }
	g.span = { left = g.housing.left, right = g.housing.right }   -- as in the corner layouts
	return g
end
