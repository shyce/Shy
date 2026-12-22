-- Console geometry, pure: no frames touched. Housing.lua uses Wrap, Layout.lua uses Build.
-- UI units; x from the screen's middle, y up from its bottom edge.
--
-- The layouts offered (C.OFFERED), some in more than one way: every layout that has it with the map low (C.LOW).
-- Five classic ones with the bars on the floor, and the rest laid round your character (C.ROLE has what each is).
-- The console (Bridge): chat, bars and meter joined along the bottom in one band.
--
--   roof    ___________ ______ ____plate____|____plate____ ______ ___________
--          |  chat     | rack |  [][][][][][][][][][][]   | rack |  meter    |
--          |___________|______|__[][][][][][][][][][][]___|______|___________|  <- floor
--                      ============ experience bar ============
--
-- The bookends (Bookends) are the same band with the side bars at its two ends, each a tall rack two across and six
-- down, past chat and past the meter (C.OUTER).
--
--   roof    ______ ___________ ____plate____|____plate____ ___________ ______
--          | rack |  chat     |  [][][][][][][][][][][]   |  meter    | rack |
--          |______|___________|__[][][][][][][][][][][]___|___________|______|  <- floor
--                             ====== experience bar ======
--
-- The flanks (Side Racks) give the middle to the world: the bars stand alone with your frames on them and a tall rack
-- at each side, three across and four down (C.TALL), chat in the bottom left corner and the meter in the bottom
-- right, mirrors of each other: the same width, both feet on the corner's inset, both tops on the roof. Two more
-- stand in the same corners:
--   open   (Open Floor)  a shelf six across at either end of the bars, on the floor at the bars' own size, two rows
--                        tall (C.SHELVES, laid by Flanks). No room is kept over the bars for your frames.
--   stack  (Bar Stack)   the side bars as rows in the one housing, over the bars (Stacked). Laid by role (C.ROLE):
--                        your frames at the block's two ends, never on it.
--
--    ________                    __________________________                    ________
--   |  chat  |                  |  [][][][][][][][][][][]  |                  |  meter |
--   |        |  ______________  |  [][][][][][][][][][][]  |  ______________  |        |
--   |        | | [][][][][][] | |  [][][][][][][][][][][]  | | [][][][][][] | |        |
--   |________| |_[][][][][][]_| |__[][][][][][][][][][][]__| |_[][][][][][]_| |________|   (Open Floor)
--
-- The side bars follow the rows in every other layout (C.SideShape), so your bars are one block in the middle: racks
-- level with the rows beside both ends (shelves on the floor in the open one), or rows over the bars. Never a rack
-- on one side only.
--
-- A few layouts by role stand them away from the rows (role.side, C.STANDS): along the roofs of chat and the meter
-- (Porch), hung under your frame and your target's (Duel), two columns at the right (Throwback), a column on the
-- floor a seam inside chat and inside the meter (Wings), or past your frames at the bars' two ends (Zen). Where a
-- screen has no room for that at every size they are racks beside the rows there.
--
-- The ones by role (one table each in C.ROLE) lift the bars off the floor to just under your character's feet, the
-- pet bar and the experience bar under them, the cooldown manager over them (health and power only when switched
-- on: your frame has them), your frame and your target's either side of your character, and chat and the meter in
-- the bottom corners at a fixed height. Others keep the bars on the floor with your frames on them, in the top left,
-- or round the map in the middle. Where each of their pieces stands is Parts.lua's (P.Role): one plan the game's
-- layout, the live homes (Arrange.lua, ShyFrames through Dock:UnitHomes) and every drawing read.
--
--    ________                ____plate____|____plate____               ________
--   |  chat  |       ______ |  [][][][][][][][][][][]   | ______       |  meter |
--   |        |      |[][][]||  [][][][][][][][][][][]   ||[][][]|      |        |
--   |________|      |______||__[][][][][][][][][][][]___||______|      |________|
--                    ========== experience bar ==========
--
-- The bottom corners hold nothing else. The bag bar and the micro menu are two short rows under the minimap, with
-- the objectives under them: the system column at the screen's top right (Column). The raid frames hang from the
-- top left corner with the deck (the guide, the group status) under them, or from the corner itself out of a raid:
-- the group column (Raid, Arrange.lua); in the layouts by role the group stands where its role wants it. Neither
-- column is part of the bottom band Build lays out.
--
-- With ShyFrames' plates on the housing, their top edge is the wings' roof (a size's rise over it); without, the
-- wings end STEP under the housing's top. A wing can't be lower than its window's smallest height and art: a
-- layout of one or two rows then has open world over its plates up to the roof. The XP bar goes under the floor:
-- this client won't make it narrower than 596. Wings respect the game's minimum chat and meter sizes. The meter's
-- height only moves in slider steps, so the roof is set from the meter and chat matches it. On a narrow screen the
-- wings shrink first, never the bars; then the racks' buttons, a step at a time; then the side bars become rows
-- over them. In the corner layouts the wings also keep clear of ShyFrames' small frames beside the plates, which go up
-- on the wings' roofs (g.roofed) where even the least wing wouldn't fit beside them.

local ADDON, ns = ...
local UI = Shy.UI
local floor, max, min = math.floor, math.max, math.min

local C = {}
ns.Console = C

-- Housing reach past the bars at each side (PAD), above the top row (LIP) and below the bottom one (RIM): the look's
-- border and a seam (Shy.Housings.Pads), so no button stands on the frame in any look. Read again by C.Refit as the
-- look changes, before anything is planned.
C.PAD, C.LIP, C.RIM = 8, 8, 8
C.STEP = 16                  -- wing top below the housing top when no plates stand on it
-- The one gap between any two pieces, the same in every look.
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
-- Layouts (see the header). Each is a picture of its own: where your bars, your frames, your group, chat, the meter
-- and the map stand. How big chat is, how many bars you have and how far your frames stand are the Size tab's and the
-- Bars tab's, never a layout of their own. CORNERS: the ones with chat and the meter in the corners; ROLES: the ones
-- laid by a table in C.ROLE. The orders are the rows they are offered in.
C.STYLES = { console = true, bookends = true, flanks = true, open = true, stack = true }
C.CLASSIC_ORDER = { "console", "bookends", "flanks", "open", "stack" }
C.ROLE_ORDER = { "center", "duel", "spine", "healer", "healerside", "tank", "zen", "minimal" }
-- FAMED: screens players know from years of well-loved interfaces, each rebuilt from our own pieces. MID: something
-- on the floor's middle (the minimap, the cooldown manager), the bars a block either side of it. WILD: the map low, a
-- way of each layout that has one.
C.FAMED_ORDER = { "throwback", "horizon", "fineline", "wings", "lifeline", "tavern", "porch", "compass" }
C.MID_ORDER = { "hearth", "twin" }
C.MORE_ORDER = {}
-- A layout's ways: one layout offered, worn as one of these. BASE: a way's layout. LOW: a layout's way with the map
-- low in the bottom right corner (the meter on its roof), its own table made from the layout's (below).
C.LOW = { center = "centerlow", healer = "healerlow", healerside = "healersidelow", tank = "tanklow",
	zen = "zenlow", minimal = "minimallow", horizon = "horizonlow", fineline = "finelinelow", wings = "wingslow",
	duel = "duellow", spine = "spinelow" }
C.BASE = {}
C.WILD_ORDER = {}
for _, style in ipairs({ "center", "duel", "spine", "healer", "healerside", "tank", "zen", "minimal", "horizon", "fineline",
	"wings" }) do
	C.WILD_ORDER[#C.WILD_ORDER + 1] = C.LOW[style]
	C.BASE[C.LOW[style]] = style
end
-- The layouts offered, in their order: one a card, each worn as one of its ways.
C.OFFERED = { "console", "bookends", "flanks", "open", "stack", "horizon", "fineline", "porch", "hearth", "throwback",
	"compass", "center", "duel", "spine", "wings", "zen", "minimal", "twin", "tavern", "healer", "healerside", "lifeline",
	"tank" }
function C.Base(style)
	return C.BASE[style] or style
end
-- The way of `base` to wear when it is picked while `now` is worn: the map where it was, where it has that way.
function C.Matched(base, now)
	if C.Base(now) == base then return now end
	local low = C.LOW[C.Base(now)] == now
	return low and C.LOW[base] or base
end
-- Layouts folded into another: a character or a shared setup that still names one wears the other. (Those that told
-- one from another by a number only: frames closer, chat bigger, a row fewer.)
C.MERGED = { triage = "healer", dashboard = "center",
	lookout = "centerlow", corners = "centerlow", band = "console", strip = "fineline",
	totem = "wingslow", cinema = "minimallow",
	parlor = "flanks",
	blade = "center", longshot = "center", solo = "center", duet = "center", stage = "center", huddle = "center",
	broad = "center", slim = "center", panorama = "center", vista = "center",
	medic = "healer", raidgrid = "healerside", bulwark = "tank", warden = "tank",
	oldguard = "throwback", nook = "throwback", trail = "hearth", wayfarer = "wingslow",
	sprout = "horizon", laptop = "horizon", pocket = "zen" }
function C.Known(style)
	return C.MERGED[style] or style
end
-- Where ShyPanel's info bars stand in each layout as it comes: two, yours under chat and your stats under the meter
-- (the corners keep room for them: Corners' `facts`). One row under your action bars where chat and the meter are
-- the bars' own wings (the console, the bookends), and where the screen is kept quiet or low.
C.PANEL = { console = "under", bookends = "under", zen = "under", zenlow = "under", minimal = "under", minimallow = "under",
	horizon = "under", horizonlow = "under", fineline = "under", finelinelow = "under" }
function C.Panel(style)
	return C.PANEL[style] or "split"
end
-- Every row, in the order they are offered: { key, its order }. BOARD_ORDER: every layout with a table in C.ROLE.
C.STYLE_GROUPS = { { "classic", C.CLASSIC_ORDER }, { "role", C.ROLE_ORDER }, { "famed", C.FAMED_ORDER },
	{ "mid", C.MID_ORDER }, { "more", C.MORE_ORDER }, { "wild", C.WILD_ORDER } }
C.STYLE_ORDER, C.BOARD_ORDER = {}, {}
C.CORNERS = { flanks = true, open = true, stack = true }
C.ROLES = {}
for _, group in ipairs(C.STYLE_GROUPS) do
	for _, style in ipairs(group[2]) do
		C.STYLE_ORDER[#C.STYLE_ORDER + 1] = style
		if group[1] ~= "classic" then
			C.STYLES[style], C.CORNERS[style], C.ROLES[style] = true, true, true
			C.BOARD_ORDER[#C.BOARD_ORDER + 1] = style
		end
	end
end
C.STYLE = "console"
-- A layout that needs room: the least screen it fits, in the interface's units (wide: across, tall: up). C.Fits:
-- whether a layout fits a screen that size (its height unread when not given), and why not in the player's words.
-- A way needs what its layout does. (The healer's band under you leaves room at its ends for your frames and your
-- tracked bars, and under your feet for forty, only on a screen this large: Sideline then. Wings needs room beside
-- its edges. Tavern needs room for two chat windows and the quests over the second.)
C.FITS = { hearth = { wide = 1800 }, twin = { wide = 1800 }, healer = { wide = 1500, tall = 1050 }, wings = { wide = 1500 }, tavern = { wide = 1300 },
	compass = { tall = 800 }, porch = { tall = 800 } }
-- (C.Needs: the least screen a layout needs, nil for any. Asked first, the screen is read only for one that has one.)
function C.Needs(style)
	return C.FITS[style] or C.FITS[C.Base(style)]
end
function C.Fits(style, width, height)
	local least = C.Needs(style)
	if least and least.wide and width < least.wide then return false, "Needs a wider screen" end
	if least and least.tall and height and height < least.tall then return false, "Needs a taller screen" end
	return true
end
-- The layouts by role, as the design board has them on a screen 1080 tall (offsets from the screen's middle, y up;
-- the board's offsets anchored to the middle grow with the screen, by its height over 1080, never under ROLE_LEAST):
--   bars      the housing's top edge (the bars hang under it, the pet bar and the experience bar under them)
--   unitX, unitY   your frame's and your target's centres (mirrors); unitX = "rack": over the racks' middles (C.RackWidth). Your target's target hangs under your target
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
--   combat    the meter shows only in a fight (Zen)
--   order     the bars from the floor up, when it is to be another than C.ORDER
--   reveal    every bar but the main one shows only while you point at the bars (Drawers.lua): faded, never
--             hidden, so their keys work all the while
--   edge      a row of the stack ("bar3") stood as a column of twelve at the screen's right edge, as the game's own
--             layouts stand their right bar
--   mapScale  the minimap's land at this share of its width (a map in the middle, as tall as reads with the bars beside it)
-- The famed and the wild ones have more to say:
--   bars      none: the bars stay on the floor
--   unitY     none: your frames as low as the bars let them
--   frames    where your frames stand when not either side of your character with the small ones hung under them:
--             "low": on the bars' shoulders, the small ones over them; "corner": the top left's, your target right
--             of you; "ends": at the bars' two ends past their racks, tops level with the bars' top (C.EndsReach;
--             where the rows over the floor come and go by the reveal, level with the floor's row); "roofs": you on
--             chat's roof and your target on the meter's, at their inner ends, the small ones over them
--   cockpit   the cooldown manager's foot, lifted off the bars to there (an offset from the screen's middle)
--   mapHead   which side of a low map its header stands: "foot" (the map over it, opening upward) or "top" (the map
--             hung under it). Unsaid: at its foot in the screen's lower half.
--   plays     "healer" or "tank": the role it is made for (the game is told; ShyFrames' party is the healing grid)
--   map       where the minimap stands when not at the top right: "low" the bottom right corner (the meter on its
--             roof), "mid" on the floor in the middle with the bars a block either side (C.FITS: the screen it needs),
--             "west" the top left corner (your group under it where the group has the corner). The minimap's column
--             keeps the top right in each (Layout.lua's now.low, Arrange.lua)
--   middle    the cooldown manager on the floor in the middle, the bars a block either side of it as round a map in
--             the middle: the room it keeps there, across (Layout.lua seats the plate on the blocks' foot)
--   meter     "chat": the meter stands on chat's roof at its width, the bottom right corner left to the map or to
--             nothing. What stands "over chat" stands over the two. "second": the bottom right corner is a home for a
--             second chat window, chat's mirror (g.second: ShyChat stands the party and combat tabs there), and the
--             meter stands on its roof at its width. What stands "over the meter" stands over the two.
--   wing      chat's and the meter's width, as a share of the size's (1 when not said)
--   column    chat and the meter are as wide as the minimap's column at every size: a size makes them taller only
--   side      where the two side bars stand when that isn't beside the rows (C.STANDS)
--   sideFoot  "floor": side bars at the screen's edges stand on the floor, not about the screen's middle
--   threat    over = "meter" | "chat": standing on that roof at its width; over = "target": over your target's
--             frames
--   group     over = "chat" | "meter": on that roof at its width; corner = true: the top left's, under your frames
--             when they have it
C.ROLE = {
	-- Heads Up: your frames either side of your character, the bars under your feet, your group on chat. The threat
	-- meter beside your target, your frame's width, mirrors the tracked bars beside you.
	center = { bars = -249, unitX = "rack", unitY = -150, chat = 190,
		threat = { beside = "target", w = 178, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Duel: your frames over your character's shoulders, face to face, a side bar hung under each. The fight is between
	-- them.
	duel = { bars = -249, unitX = "rack", unitY = 90, chat = 190, side = "hung",
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Spine: the cooldown manager lifted to your character's feet, your frames at its ends. One row of bars on the floor;
	-- the rest shows while you point at it, over the main bar and beside it.
	spine = { cockpit = -215, unitX = 250, unitY = -180, chat = 170,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { left = true, y = -20, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" },
		order = { "main", "bar2", "bar3" }, reveal = true },
	-- Huddle: your party a row right under your character and a raid a band of its groups there, as tall as your
	-- character's room leaves it (Parts.lua). Your frames out at the band's ends.
	healer = { plays = "healer", bars = -345, unitX = 460, unitY = -150, chat = 190,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { under = true, w = 760, h = 200, low = true, near = 165, party = "row", raid = "SeparateGroupsVertical" } },
	-- Sideline: your party and a raid left of your character, where many healers keep them, your frames close under
	-- the group's inner end and its mirror.
	healerside = { plays = "healer", bars = -345, unitX = 280, unitY = -190, chat = 190,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { x = -440, y = 40, w = 380, h = 340, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Bulwark: your party beside your frame, the threat list beside your target's, the same width.
	tank = { plays = "tank", bars = -264, unitX = "rack", unitY = -140, chat = 190,
		threat = { beside = "target", w = 165, rows = 8 },
		group = { left = true, y = -60, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Zen: your main bar under your feet, you and your target at its two ends, level with it. The rest shows while you
	-- point at the bars, bars 2 and 3 over the main bar and a side bar past each of your frames: one long line. The
	-- meter in a fight.
	zen = { bars = -244, frames = "ends", chat = 120, wing = 0.75, side = "past",
		threat = { over = "meter", w = 220, rows = 2 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" },
		combat = true, order = { "main", "bar2", "bar3" }, reveal = true },
	-- Minimal: your main bar under your feet, your frames close beside your character and your group outside you. The
	-- rest shows while you point at the bars, bars 2 and 3 over the main bar and a side bar out at each side, the meter
	-- in a fight.
	minimal = { bars = -244, unitX = 230, unitY = -170, chat = 150, wing = 0.85,
		threat = { under = "targettarget", w = 175, rows = 2 },
		group = { x = -520, y = -90, w = 300, h = 260, near = 165, party = "column", raid = "SeparateGroupsHorizontal" },
		combat = true, order = { "main", "bar2", "bar3" }, reveal = true },
	-- Throwback: as the game began. You and your target in the top left corner, your party down the edge under you, the
	-- side bars two columns up the right.
	throwback = { frames = "corner", chat = 190, side = "right",
		threat = { over = "meter", w = 220, rows = 4 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Horizon: everything in one low line along the floor, you and your target at the bars' two ends, slim chat and meter.
	horizon = { frames = "ends", chat = 120, wing = 0.85,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Fine Line: two rows along the floor, slim chat and meter, your party between you and your target.
	fineline = { frames = "low", unitX = 260, chat = 130, wing = 0.85,
		threat = { over = "target", w = 175, rows = 3 },
		group = { x = -490, y = 60, w = 400, h = 300, low = true, party = "row", raid = "SeparateGroupsVertical" } },
	-- Wings: a column down each side of the screen, as wide as the minimap's. Chat with your group on it at the left; the
	-- map, the quests and the meter at the right. A side bar stands upright on the floor inside each. Your bars under
	-- your feet, you and your target at their two ends, the threat meter beside your target as the tracked bars are
	-- beside you.
	wings = { bars = -249, frames = "ends", chat = 190, column = true, side = "edges", sideFoot = "floor",
		threat = { beside = "target", w = 180, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Hearth: the map in the middle. On the floor between the bars' two blocks, you over yours, your target over the
	-- other. Two rows of bars either side of the map, mirrored, and the third row a column at the screen's right edge.
	hearth = { frames = "low", map = "mid", mapHead = "foot", unitX = 300, chat = 190, edge = "bar3", mapScale = 0.75,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Twin Decks: the cooldown manager on the floor between two blocks of bars, your bars left of it and your side bars
	-- right of it, mirrored. You over your block, your target over the other. The third row a column at the right edge.
	twin = { frames = "low", middle = 300, unitX = 300, chat = 190, edge = "bar3",
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Tavern: chat and a second chat window mirrored in the bottom corners, the meter on the second's roof in a fight.
	-- Your frames on the bars' shoulders, your group on chat. (The corners a little slim: the meter's roof stands tall,
	-- and your frames stay clear of it.)
	tavern = { frames = "low", unitX = 280, meter = "second", combat = true, chat = 170, wing = 0.7,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Porch: the lower third holds everything. Tall wide chat and meter, a side bar along each roof, you on chat's and
	-- your target on the meter's.
	porch = { frames = "roofs", chat = 240, wing = 1.1, side = "roofs",
		threat = { over = "target", w = 175, rows = 3 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Compass: the map in the top left with your group under it, a tower each side of the sky: the quests the other.
	compass = { frames = "low", map = "west", mapHead = "top", unitX = 280, chat = 190,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Lifeline: healing from the corner. Your group on chat's roof, your frames on the bars.
	lifeline = { plays = "healer", frames = "low", unitX = 280, chat = 170,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 300, party = "row", raid = "SeparateGroupsHorizontal" } },
	-- Bar Stack: your side bars as rows over your bars, one tall block on the floor. You and your target at its two
	-- ends, level with its top, so nothing stands on the block but the cooldown manager.
	-- (The tracked bars are as wide as the threat meter is said: your target's width, so they fit over it.)
	stack = { frames = "ends", chat = 190,
		threat = { over = "meter", w = 175, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
}
-- A classic layout with a table here is laid by role too.
for _, style in ipairs(C.CLASSIC_ORDER) do
	if C.ROLE[style] then
		C.ROLES[style] = true
		C.BOARD_ORDER[#C.BOARD_ORDER + 1] = style
	end
end
-- The ways with the map low: the layout's own table, the map in the bottom right corner.
for base, low in pairs(C.LOW) do
	local way = {}
	for key, value in pairs(C.ROLE[base]) do way[key] = value end
	way.map = "low"
	C.ROLE[low] = way
end
-- The bars a layout is drawn for: its rows and its side bars as it is first shown and first worn, yours to change
-- after. Only what isn't every bar is said here.
C.WEARS = { horizon = { rows = 2, left = false, right = false }, horizonlow = { rows = 2, left = false, right = false },
	twin = { rows = 2 }, hearth = { rows = 2 }, fineline = { rows = 2 }, finelinelow = { rows = 2 } }
function C.Wears(style)
	local w = C.WEARS[style]
	return { rows = w and w.rows or #C.ORDER, left = not (w and w.left == false), right = not (w and w.right == false) }
end

-- A layout's designs, oldest first. A redesign is a new entry at the end of its list and the old ones stay: a
-- character keeps the design it is on until it picks the layout again (Layout.lua, L.Design).
--   role    the design's table in C.ROLE; false: none, a classic layout laid the classic way
--   wears   the design's entry in C.WEARS; false: every bar
-- A list says a field in every entry or in none. A layout with no list has one design. A way wears its layout's.
-- C.ROLE, C.ROLES, C.BOARD_ORDER and C.WEARS hold the designs worn (C.Wear): the newest until told otherwise.
C.DESIGNS = {
	-- Wings before: chat with the meter on it and your group up the left edge, a side bar upright about the middle.
	wings = {
		{ role = { bars = -249, meter = "chat", unitX = "rack", unitY = -150, chat = 160, side = "edges",
			threat = { over = "meter", w = 220, rows = 4 },
			group = { over = "chat", h = 260, party = "row", raid = "SeparateGroupsHorizontal" } } },
		{ role = C.ROLE.wings },
	},
	-- Bar Stack before: a classic layout, your frames on the block.
	stack = { { role = false }, { role = C.ROLE.stack } },
	-- Hearth before: every row from the start.
	hearth = { { wears = false }, { wears = C.WEARS.hearth } },
}
local design = { worn = {}, stamp = 0, told = {}, lows = {}, classic = {} }
for _, style in ipairs(C.CLASSIC_ORDER) do design.classic[style] = true end
for base, low in pairs(C.LOW) do design.lows[C.ROLE[base]] = C.ROLE[low] end
-- A role table's way with the map low, made once.
function design.Low(role)
	local way = design.lows[role]
	if not way then
		way = {}
		for key, value in pairs(role) do way[key] = value end
		way.map = "low"
		design.lows[role] = way
	end
	return way
end
-- How many designs a layout has.
function C.Latest(style)
	local list = C.DESIGNS[C.Base(style)]
	return list and #list or 1
end
-- The design of a layout that is worn now.
function C.Rev(style)
	local base = C.Base(style)
	return design.worn[base] or C.Latest(base)
end
-- A layout's tables at a design: its role table (nil: none) and its bars (nil: every bar). rev: nil for the one worn.
-- The one way to another design's tables: everything else reads the ones worn.
function C.Design(style, rev)
	local base = C.Base(style)
	local list = C.DESIGNS[base]
	local entry = list and list[rev or C.Rev(base)] or nil
	local role, wears = C.ROLE[base], C.WEARS[style]
	if entry and entry.role ~= nil then role = entry.role or nil end
	if entry and entry.wears ~= nil then wears = entry.wears or nil end
	if role and style ~= base then role = design.Low(role) end
	return role, wears
end
-- Puts a design's tables where the plan reads them. False for a design the layout doesn't have.
function design.Put(base, rev)
	local list = C.DESIGNS[base]
	if not (list and list[rev]) then return false end
	local role, wears = C.Design(base, rev)
	local low = C.LOW[base]
	C.ROLE[base], C.WEARS[base] = role, wears
	if low then C.ROLE[low], C.WEARS[low] = role and design.Low(role) or nil, wears end
	-- (A classic layout is laid by role only while its design has a table.)
	if design.classic[base] and (role ~= nil) ~= (C.ROLES[base] == true) then
		C.ROLES[base] = role ~= nil or nil
		for i = #C.BOARD_ORDER, 1, -1 do
			if C.BOARD_ORDER[i] == base then table.remove(C.BOARD_ORDER, i) end
		end
		if role then C.BOARD_ORDER[#C.BOARD_ORDER + 1] = base end
	end
	design.worn[base] = rev
	C.kept.now, C.kept.g = nil, nil   -- (the plan kept was the other design's)
	return true
end
-- Wears a design of a layout (rev: nil for its newest). True when that changed what is worn.
function C.Wear(style, rev)
	local base = C.Base(style)
	rev = rev or C.Latest(base)
	if rev == C.Rev(base) or not design.Put(base, rev) then return false end
	design.stamp = design.stamp + 1
	for _, fn in ipairs(design.told) do fn(base, rev) end
	return true
end
-- Counts the designs worn since load: what is drawn or cached from a layout's tables is made again when it moves.
function C.Designed() return design.stamp end
-- fn(base, rev) runs as a design is worn.
function C.OnDesign(fn) design.told[#design.told + 1] = fn end
function design.Back(base, was, ok, ...)
	design.Put(base, was)
	if not ok then error((...), 0) end
	return ...
end
-- Runs fn(...) with a design of a layout worn for that call alone: a picture or a check of another design.
function C.As(style, rev, fn, ...)
	local base = C.Base(style)
	local was = C.Rev(base)
	if rev == was or not design.Put(base, rev) then return fn(...) end
	return design.Back(base, was, pcall(fn, ...))
end
-- Which of your bars were set by hand on `style`: the ones that stand otherwise than it is drawn with.
--   C.SetByHand(style, rows, left, right) -> { rows =, left =, right = } (true for each set by hand)
function C.SetByHand(style, rows, left, right)
	local was = C.Wears(style)
	return { rows = rows ~= nil and rows ~= was.rows or nil, left = (left and true or false) ~= was.left or nil,
		right = (right and true or false) ~= was.right or nil }
end
-- The bars a layout picked comes with: its own, but for what you set by hand (`set`, as C.SetByHand gives it), which
-- stands through every layout picked after.   C.Carry(to, rows, left, right, set) -> rows, left, right
function C.Carry(to, rows, left, right, set)
	local wears = C.Wears(to)
	set = set or {}
	if set.rows then wears.rows = rows end
	if set.left then wears.left = left and true or false end
	if set.right then wears.right = right and true or false end
	return wears.rows, wears.left, wears.right
end
-- A layout with the map or the cooldown manager in the middle (twin, hearth): the side bars are rows of a deck right
-- of it, as many as the bars' rows left of it (one beside one row, both beside two).
function C.Mid(style)
	local role = C.ROLE[style]
	return role ~= nil and (role.map == "mid" or role.middle ~= nil)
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
-- The side bars follow the rows they stand with, so your bars are always one block in the middle. Both on beside two
-- rows or three: a rack each side, level with the rows, six across and two down or four across and three down (the
-- number row reads across it). One alone, or beside one row: rows of the housing, over the bars. A rack never stands
-- on one side only. Racks with no room beside chat and the meter at their least become rows too.
-- Open Floor's are shelves: six across and two down beside two rows or three, on the floor, at the bars' own size
-- (C.OWN_SIZE: never smaller; with no room for that they become rows).
-- Side Racks' are tall: three across and four down, on the floor, no taller than the bars with your frames on them
-- (C.TALL). Bookends' are taller still and stand past chat and the meter, whatever rows are on (C.OUTER).
--   C.SideShape(rows, sides, style) -> { columns, rows }, or nil for rows under the bars
C.SIDE_SHAPE = { [2] = { 6, 2 }, [3] = { 4, 3 } }
C.SHELVES = { [2] = { 6, 2 }, [3] = { 6, 2 } }
C.TALL = { [2] = { 3, 4 }, [3] = { 3, 4 } }
C.SIDE_SHAPES = { open = C.SHELVES, flanks = C.TALL }
C.OUTER = { bookends = { 2, 6 } }
C.OWN_SIZE = { open = true }
-- Where a layout's two side bars stand when that isn't beside the rows (its role.side): the shape each has there, across
-- and down. With one bar on they are rows as anywhere, and with no room there (Stands.Fit) racks beside the rows.
--   roofs   one along the top of chat and one along the meter's, the window's width. Each follows its window (Rack.lua)
--   hung    one under your frame and one under your target's, docked there (Bars.lua)
--   right   two columns side by side at the screen's right, left of the map's column
--   edges   a column inside each side of the screen, mirrors: past chat at the left, as far in at the right
--   past    past your frames at the bars' two ends, level with the rows and in the shape racks beside them have
--           (C.SideShape): one long line. Always at the bars' own size
C.STANDS = { roofs = { 12, 1 }, hung = { 4, 3 }, right = { 1, 12 }, edges = { 1, 12 } }
C.ROOF_LEAST = 60    -- the least size of a bar's buttons on a window's roof: the window is as wide as that at Compact
C.LONE = { right = true, edges = true, past = true }   -- beside nothing they could slide to: no drawer
C.AURAS = 120        -- the buffs' room under the screen's top, for a plan made without the map's size
C.THREAT_ROOM = 150  -- the room the threat meter takes on the meter's roof, under the columns at the right
function C.SideShape(rows, sides, style)
	if sides < 2 then return nil end
	return (C.SIDE_SHAPES[style] or C.SIDE_SHAPE)[rows]
end
C.BUTTONS = 12               -- across a bar
-- Bottom bars from the floor up: the main bar is the top row (the reverse of Blizzard's default stack).
C.ORDER = { "bar3", "bar2", "main" }
-- The side bars as rows (C.SideShape gives them no racks): over the bottom bars, as the game stacks its bars over
-- the main one. The left on top: your keys' number row stands over Shift's, and both over the hand's bars.
C.STACK_ORDER = { "bar3", "bar2", "main", "right", "left" }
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
-- Where a look dresses the drawer's header (UI.PieceDress "drawer"), both are as tall as its dress says. Read again
-- as the column is planned (C.Heads): the look may have changed.
C.HEAD = Shy.UI.HEAD_STRIP + Shy.UI.LINE
C.PULL = Shy.UI.FOLDED
function C.Heads()
	local UI = Shy.UI
	local dress = UI.Dressed("drawer")
	local tall = dress and dress.head and dress.head.tall
	C.HEAD = tall or (UI.HEAD_STRIP + UI.LINE)
	C.PULL = tall or UI.FOLDED
end
C.GRIP = 2 * C.PAD + C.SEAM

-- The housing's reach (the sides one width, so the console stays symmetric): the look's pads (Shy.Housings.Pads:
-- where its art ends and the margin past it). Returns the three as words: whoever plans keeps them, so a new look
-- plans again.
function C.Refit()
	if not Shy.Housings then return C.PAD .. ":" .. C.LIP .. ":" .. C.RIM end
	local l, t, r, b = Shy.Housings.Pads()
	C.PAD, C.LIP, C.RIM = max(l, r), t, b
	C.GRIP = 2 * C.PAD + C.SEAM
	return C.PAD .. ":" .. C.LIP .. ":" .. C.RIM
end
C.Refit()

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
	C.Heads()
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
	if g.rack.kind == "rack" then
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
	if not r or C.LONE[g.stand] then return nil end
	local host = C.Host(g, side)
	-- (On a window's roof, or under your frame: the seam lies along it.)
	if g.stand then
		local line = g.stand == "roofs" and r[2] - C.SEAM / 2 or r[4]
		return { r[1], line - C.GRIP / 2, r[3], line + C.GRIP / 2 }, g.stand == "roofs" and "bottom" or "top"
	end
	local centre = (side > 0 and r[1] or r[3]) - side * C.SEAM / 2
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
	return UI.ScreenRect(frame)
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

-- The shape of a rack for `room` of height: of `shapes`, one that fits
-- before any that overflows; of those, the one whose rows fill the most of it
-- (a wing's worth of tiny buttons with bands of housing above and below is no
-- rack), fills within a twentieth counting as equal; then the bigger buttons,
-- then the earlier shape. Returns percent, columns, rows, block height, housing width, whether it fits.
-- least: the buttons' size they never go under; a shape too tall for the room at it stands taller than
-- the room, the flattest that does.
local NEAR = 0.05
local function Shape(room, limits, cap, least, shapes)
	local best
	for _, shape in ipairs(shapes) do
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

-- The room a rack fills beside the housing: the rows' own height, so it stands level with them. A tall one (C.TALL)
-- has the height of your frames on the bars too.
function C.RackRoom(g)
	return g.block + (C.SIDE_SHAPES[g.style] == C.TALL and g.plates or 0) + C.EPS
end
-- The side bars' racks: their shape (g.rackShape, C.SideShape's) at the buttons' size that fills their room, no bigger
-- than a narrow screen leaves room for (g.rackPercent).
-- -> percent, columns, rows, block height, housing width, whether it fits their room
function C.Racks(g, limits)
	if g.outer or g.stand then   -- (not beside the rows: the size was fitted already, OuterFit and Stands.Fit)
		local percent, columns, rows = g.rackPercent, g.rackShape[1], g.rackShape[2]
		local block, width = Upright(percent, columns, rows)
		return percent, columns, rows, block, width, true
	end
	return Shape(C.RackRoom(g), limits, g.rackPercent or C.ICON, nil, { g.rackShape })
end

-- How wide the side bars beside the housing are (a rack's housing, without the seam to it); 0 with none.
local function Beside(want, g)
	if not g.rackShape or g.stand then return 0 end
	local _, _, _, _, width = C.Racks(g, want.limits)
	return width
end

-- The buttons' size racks of `shape` take beside the housing on this screen, with chat and the meter at their least
-- past them (and a low map's width in its corner): the bars' own, or a step smaller at a time on a narrow screen, so
-- the shape and your keys on it stay. nil: none fits. core: the housing's half width with the gryphons' room.
-- How far past the bars and their racks your frames reach in a layout that stands them at the bars' ends
-- (role.frames = "ends"): the wider of your frame and your target's, a gap off. 0 in any other.
C.ENDS_GAP = 8
function C.EndsReach(want, role)
	if not (role and role.frames == "ends") then return 0 end
	local units = want.units or (ns.Parts and ns.Parts.UNITS) or {}
	local p, t = units.player or { 0 }, units.target or { 0 }
	return C.ENDS_GAP + max(p[1], t[1])
end

-- The least width chat and the meter take, with their art.
local function LeastWing(want)
	local limits = want.limits
	local cl, _, cr = Reach(want.chat)
	local ml, _, mr = Reach(want.meter)
	return max(limits.chatWidth[1] + cl + cr, want.meter and limits.meterWidth[1] + ml + mr or 0)
end

-- own: only at the bars' own size (C.OWN_SIZE), never a step smaller. shouldered: your frames aren't at the bars' ends.
local function RacksFit(want, role, shape, core, corners, own, shouldered)
	local limits = want.limits
	local least = LeastWing(want)
	if role and role.map == "low" and want.low then least = max(least, want.low.width) end
	if not shouldered then core = core + C.EndsReach(want, role) end
	local room = floor(want.screen / 2 - (corners and C.CORNER or 0) - core - 2 * C.SEAM) - least + C.EPS
	local step = limits.iconSize[3] or 1
	for percent = C.ICON, own and C.ICON or limits.iconSize[1], -step do
		local _, across = Upright(percent, shape[1], shape[2])
		if across <= room then return percent end
	end
	return nil
end

-- A wing `tall` high as the windows can stand: never under their smallest; a whole number, rounded up so the
-- housing never drops onto its top row; the meter's a slider step, rounded up to one so both wings share the roof.
local function Stand(want, tall)
	local limits = want.limits
	local _, ct, _, cb = Reach(want.chat)
	local _, mt, _, mb = Reach(want.meter)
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

-- The housing's top with every row of bars on (C.ORDER's), and the roof over it: level with your frames' top, or a
-- step under the housing's.
local function EveryRow(g)
	local rows = #C.ORDER
	return g.floor + C.RIM + g.under + rows * g.button + (rows - 1) * g.between + C.LIP
end
local function Roof(g) return g.plates > 0 and g.plates or -C.STEP end

-- The racks past chat and the meter (C.OUTER), sized to the height the wings stand with every row of bars on, so rows
-- coming and going never move them. -> the buttons' size; nil where no least wing fits between them and the bars.
-- core: the housing's half width with the gryphons' room.
local function OuterFit(want, g, size, core)
	local shape = C.OUTER[g.style]
	local tall = Stand(want, EveryRow(g) + Roof(g) + size.rise - g.floor)
	local percent, _, _, _, across = Shape(tall - C.RIM - C.LIP + C.EPS, want.limits, C.ICON, nil, { shape })
	if core + C.SEAM + LeastWing(want) + C.SEAM + across > want.screen / 2 + C.EPS then return nil end
	return percent
end

-- A rack of three rows (four across) at the bars' own size: its housing's width. The line your frames stand on in a
-- layout that centres them over the racks (role.unitX = "rack"), racks or not.
function C.RackWidth()
	local _, width = Upright(C.ICON, C.SIDE_SHAPE[3][1], C.SIDE_SHAPE[3][2])
	return width
end

-- How wide a layout by role plans chat and the meter at a size: its share of the size's, or the minimap column's.
function C.WingWide(role, size)
	if role and role.column then return C.DECK end
	return Round(size.wing * (role and role.wing or 1))
end

-- The side bars away from the rows (C.STANDS).
local Stands = {}

-- The top of chat and the meter in a layout by role: the role's own height at Roomy, risen or lowered by the size
-- picked as the classic layouts are.
function Stands.WingTop(want, role, size)
	local base = C.SIZES[C.DEFAULT].rise
	local k = C.RoleScale(want.height)
	return C.CORNER + (want.footStack or 0) + Stand(want, Round((role.chat + size.rise - base) * k))
end

-- The room a column at the screen's side has, its foot and its top. At the right it stands over the meter and the
-- threat meter on its roof; both sides end under the buffs.
function Stands.Span(want, role, size, kind)
	local low = C.CORNER + (want.footStack or 0)
	if kind == "right" then low = Stands.WingTop(want, role, size) + 2 * C.SEAM + C.THREAT_ROOM end
	local P, auras = ns.Parts, C.AURAS
	if want.map and P and P.AuraRows then auras = select(3, P.AuraRows(want)) * P.CELL end
	return low, (want.height or C.ROLE_BASE) - C.CORNER - (want.topStack or 0) - auras - C.SEAM
end

-- Your frames' line in a layout that centres them over the racks' line, and half the wider one's width.
function Stands.Frames(want, core)
	local units, plain = want.units or {}, ns.Parts and ns.Parts.UNITS or {}
	local p, t = units.player or plain.player or { 178, 60 }, units.target or plain.target or { 175, 56 }
	return core + C.SEAM + C.RackWidth() / 2, max(p[1], t[1]) / 2, p[2]
end

-- The buttons' size the side bars take at their stand: the largest step there is room for, nil with none.
-- shape: the side bars' there. core: the housing's half width with the gryphons' room.
function Stands.Fit(want, role, size, core, shape)
	local kind, limits = role.side, want.limits
	local half = want.screen / 2
	local Fits
	if kind == "roofs" then
		local _, narrow = Upright(C.ROOF_LEAST, shape[1], shape[2])
		local wing = min(max(C.WingWide(role, size), math.ceil(narrow)), floor(half - C.CORNER - core - C.SEAM))
		local least = LeastWing(want)
		Fits = function(_, width) return width <= wing and width >= least end
	elseif kind == "hung" then
		-- (Only clear of the column under the map: there your frames come down for the quests' room.)
		local x, wide = Stands.Frames(want, core)
		if x + max(wide, C.RackWidth() / 2) > half - C.CORNER - C.DECK - C.SEAM then return nil end
		return C.ICON
	elseif kind == "past" then
		-- (Chat and the meter give way first, to their least, or to the low map's width.)
		local least = max(LeastWing(want), role.map == "low" and want.low and want.low.width or 0)
		local room = half - C.CORNER - least - C.SEAM - core - C.EndsReach(want, role) - C.ENDS_GAP
		return select(2, Upright(C.ICON, shape[1], shape[2])) <= room + C.EPS and C.ICON or nil
	else
		local low, high = Stands.Span(want, role, size, kind)
		local x, wide = Stands.Frames(want, core)
		local inner = half - C.CORNER - C.DECK - C.SEAM
		if kind == "edges" then
			inner = half - C.CORNER - max(C.WingWide(role, size), C.DECK, want.low and want.low.width or 0) - C.SEAM
		end
		-- (Your frames at the bars' ends reach further out than over the racks' line: clear of them too.)
		local reach = max(x + wide, core + C.EndsReach(want, role))
		Fits = function(block, width)
			local across = kind == "right" and 2 * width + C.SEAM or width
			local clear = kind == "edges" and reach + C.SEAM or core + C.SEAM
			return inner - across >= clear and C.RIM + block + C.LIP <= high - low
		end
	end
	for percent = C.ICON, limits.iconSize[1], -(limits.iconSize[3] or 1) do
		if Fits(Upright(percent, shape[1], shape[2])) then return percent end
	end
	return nil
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
	local bars = g.x and 0 or Beside(want, g)
	-- (Your frames over the racks' line (role.unitX = "rack"): with no racks the wings still keep clear of it, so your
	-- frames stand where they would with racks. A narrow screen gives it to the wings, as below.)
	if bars == 0 and not g.x and g.role and g.role.unitX == "rack" then bars = C.RackWidth() end
	-- (Your frames at the bars' ends stand past them: the wings keep clear of them too, and of a side bar past them.)
	local ends = g.shouldered and 0 or C.EndsReach(want, g.role)
	if g.stand == "past" then ends = ends + C.ENDS_GAP + select(5, C.Racks(g, limits)) end
	local racks = (bars > 0 and core + C.SEAM + bars or core) + ends
	local small = g.plates > 0 and want.beside and max(want.beside.left or 0, want.beside.right or 0) or 0
	local room = Room(max(racks, small > 0 and core + C.SEAM + small or core))
	if small > 0 and room < least then
		g.roofed = true
		room = Room(racks)
	end
	if room < least then room = Room(core + ends) end
	-- (A layout's own share of the size's width: role.wing.)
	local wing = min(C.WingWide(g.role, size), room)
	-- (A side bar along each roof: the window is as wide as the bar, whose buttons move in steps.)
	if g.stand == "roofs" then wing = floor(select(5, C.Racks(g, limits))) end
	-- The map away from the top right (want.low, the layout's map). "low": the bottom right corner is the map's, and
	-- the meter stands on its roof at its width, as tall as it would stand in the corner. "mid": on the floor in
	-- the middle, between the bars' two blocks. "west": the top left corner, under the bars stacked on the screen's
	-- top edge (want.topStack). In a group (want.grouped) the raid manager's tab is at the screen's edge there: the
	-- map stands past it, in line with the group's column.
	local low, where = want.low, g.role and g.role.map
	if low and where == "mid" then
		g.low = { -low.width / 2, g.housing.bottom, low.width / 2, g.housing.bottom + low.height }
	elseif low and where == "west" then
		local l, top = -half + C.CORNER + (want.grouped and C.RAID_TAB + C.SEAM or 0), (want.height or C.ROLE_BASE) - C.CORNER - (want.topStack or 0)
		g.low = { l, top - low.height, l + low.width, top }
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
	-- A second chat window's home (role.meter = "second"): chat's mirror in the bottom right corner, the window's own
	-- rect { left, bottom, width, height } from the screen's middle and its art's.
	g.second = nil
	if g.role and g.role.meter == "second" then
		local l = half - C.CORNER - (g.chat.art[3] - g.chat.art[1])
		g.second = { left = l + cl, bottom = g.chat.bottom, width = width, height = g.chat.height,
			art = { l, g.chat.art[2], half - C.CORNER, g.chat.art[4] } }
	end
	-- The meter: the bottom right corner's (on the low map's roof), or on chat's roof at its width (role.meter), or on
	-- the second chat's.
	local stacked = g.role and g.role.meter == "chat"
	local on = stacked and g.chat.art or g.second and g.second.art
	-- (On a window's roof, only the bars docked under the meter itself ask for room there: want.roofFacts.)
	local fm = on and (want.roofFacts or 0) or fa
	if want.meter then
		local step = limits.meterHeight[3] or 1
		local height = math.ceil((line - C.CORNER - lift - mt - mb - (on and fa or 0) - fm) / step - C.EPS) * step
		local across = on and on[3] - on[1] or (low and low.width or wing)
		local meterWidth = Clamp(across - ml - mr, limits.meterWidth)
		g.meter = {
			width = meterWidth,
			height = min(max(height, limits.meterHeight[1]), limits.meterHeight[2]),
			left = on and on[1] + ml or half - C.CORNER - mr - meterWidth,
			bottom = (on and on[4] + C.SEAM or low and g.low[4] + C.SEAM or C.CORNER + lift) + mb + fm,
		}
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		-- (The top of what stands in the bottom left corner, where chat isn't the last of it.)
		if stacked then g.leftTop = g.meter.art[4] end
	end
	-- What stands in the bottom right corner, highest: the meter, the low map, or nothing (nil). (The second chat
	-- with the meter on it: the two as one.)
	g.corner = g.second and { g.second.art[1], g.second.art[2], g.second.art[3], g.meter and g.meter.art[4] or g.second.art[4] }
		or g.meter and not stacked and g.meter.art or (low and g.low) or nil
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
	local upper = both and lower + g.lane or lower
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

-- Stack: the side bars are rows of the housing (Build gave them rows), with no housing of their own.
local function Stacked(want, g)
	local h = g.housing
	g.rack = {
		kind = "row", flat = true, columns = C.BUTTONS, rows = 1,
		percent = C.ICON, width = h.right - h.left, bottom = g.floor + C.RIM,
		lines = 1, icons = C.BUTTONS,
		foot = h.bottom, top = h.top,
		left = want.rackLeft and true or false, right = want.rackRight and true or false,
		-- (A side bar with no row has no slot: it isn't on, and nothing keeps a row for it.)
		slots = { [1] = g.rows.right and { -g.width / 2, g.rows.right } or nil,
			[-1] = g.rows.left and { g.width / 2, g.rows.left } or nil },
		rects = {},
	}
	g.left, g.right = h.left - g.cap, h.right + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- Flanks (and the racks of every layout but the map in the middle's): racks a seam
-- off the housing's sides, in the shape the screen has room for (g.rackShape), standing on the
-- floor like it (by role, the bars' raised floor), no taller than the bars and the plates on them, at most the
-- bars' size. A flank needs room between the housing and what stands in the corner on its side. Open Floor's shelves
-- are racks too (C.SHELVES), on the floor at the bars' own size.
local function Flanks(want, g)
	local half = want.screen / 2
	local h = Capped(g)
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	-- (Level with the rows: the housing's foot and top, the buttons in its middle when a narrow screen made them smaller.)
	local foot, top = g.floor, g.housing.top
	local inner = foot + C.RIM + max(0, (top - foot - C.RIM - C.LIP - block) / 2)
	-- (Open Floor's shelves and Side Racks' tall racks stand on the floor's row, as tall as their own rows: lower or
	-- higher than the bars. B.Docked docks them beside the floor's row.)
	if C.SIDE_SHAPES[g.style] then
		inner = foot + C.RIM
		top = inner + block + C.LIP
	end
	local leftOuter = h.left - C.SEAM - width
	local rightOuter = h.right + C.SEAM + width
	local rightLimit = g.cornerLeft
	local left = want.rackLeft and leftOuter - C.SEAM >= g.chat.art[3] - C.EPS or false
	local right = want.rackRight and rightOuter + C.SEAM <= rightLimit + C.EPS or false
	g.rack = {
		kind = "flank", flat = rows < columns, columns = columns, rows = rows,
		percent = percent, width = width, bottom = inner,
		lines = rows < columns and rows or columns, icons = columns * rows,
		foot = foot, top = top,
		left = left and true or false, right = right and true or false,
		slots = { [1] = { h.right + C.SEAM + C.PAD, inner }, [-1] = { h.left - C.SEAM - C.PAD, inner } },
	}
	g.rack.rects = {
		[1] = right and { h.right + C.SEAM, foot, rightOuter, top } or nil,
		[-1] = left and { leftOuter, foot, h.left - C.SEAM, top } or nil,
	}
	g.left = left and leftOuter or h.left
	g.right = right and rightOuter or h.right
	g.deck = { left = g.chat.art[1], beside = false }
end

-- Bookends: a tall rack a seam past chat's outer end and one past the meter's (past the housing with no meter), as
-- tall as the wings, its buttons in the middle of that height. (Rack.lua keeps each by its wing as the wing stands.)
local function Outer(want, g, tall)
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	local l, r = g.wings.left - C.SEAM, g.wings.right + C.SEAM
	local inner = g.floor + C.RIM + max(0, (tall - C.RIM - C.LIP - block) / 2)
	g.rack = {
		kind = "rack", flat = false, columns = columns, rows = rows,
		percent = percent, width = width, bottom = inner, block = block,   -- block: the buttons' height
		lines = columns, icons = columns * rows,   -- upright: Edit Mode's "rows" are its columns
		foot = g.floor, top = g.wingTop,
		left = true, right = true,
		slots = { [1] = { r + C.PAD, inner }, [-1] = { l - C.PAD, inner } },
		rects = { [1] = { r, g.floor, r + width, g.wingTop }, [-1] = { l - width, g.floor, l, g.wingTop } },
	}
	g.left, g.right = l - width, r + width
end

-- The side bars at their stand (C.STANDS): a housing each, mirrors but for the two columns at the right.
--   rack.by     the stand. rack.kind is "rack" on the roofs, where each follows its window as Bookends' do, else "stand"
function Stands.Lay(want, g, size)
	local kind, half, h = g.stand, want.screen / 2, g.housing
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	local tall = C.RIM + block + C.LIP
	local left, right
	if kind == "roofs" then
		local function On(art)
			local x, foot = (art[1] + art[3]) / 2, art[4] + C.SEAM
			return { x - width / 2, foot, x + width / 2, foot + tall }
		end
		left = On(g.chat.art)
		right = g.meter and On(g.meter.art) or { -left[3], C.CORNER + g.lift, -left[1], C.CORNER + g.lift + tall }
		-- (What stands on the roofs stands on the bars now.)
		g.leftTop = left[4]
		local under = g.meter and g.meter.art or right
		g.corner = { under[1], under[2], under[3], right[4] }
	elseif kind == "hung" then
		local x, _, high = Stands.Frames(want, h.right + g.cap)
		local top = (want.height or C.ROLE_BASE) / 2 + g.role.unitY * g.k - high / 2 - C.SEAM
		-- (Docked as the core docks any bar under a frame: the buttons a seam under it, the housing cut at the seam's
		-- middle.)
		local foot, head = top - block - C.RIM, top + C.SEAM / 2
		left, right = { -x - width / 2, foot, -x + width / 2, head }, { x - width / 2, foot, x + width / 2, head }
	elseif kind == "past" then
		-- (Level with the rows: the block in the middle of their height.)
		local x = h.right + g.cap + C.EndsReach(want, g.role) + C.ENDS_GAP
		local foot = h.bottom + max(0, (h.top - h.bottom - tall) / 2)
		left, right = { -x - width, foot, -x, foot + tall }, { x, foot, x + width, foot + tall }
	else
		-- (A column: its middle at the screen's, moved only as its room asks.)
		local low, high = Stands.Span(want, g.role, size, kind)
		local foot = max(low, min((want.height or C.ROLE_BASE) / 2 - tall / 2, high - tall))
		-- (On the floor: beside chat and the meter, the corners' feet.)
		if g.role.sideFoot == "floor" then foot = low end
		local outer = half - C.CORNER - C.DECK - C.SEAM
		if kind == "edges" then
			outer = half - C.CORNER - max(g.chat.art[3] - g.chat.art[1], C.DECK, g.low and g.low[3] - g.low[1] or 0) - C.SEAM
		end
		right = { outer - width, foot, outer, foot + tall }
		-- (The two columns at the right are docked: they share an edge.)
		left = kind == "edges" and { -outer, foot, -outer + width, foot + tall }
			or { outer - 2 * width, foot, outer - width, foot + tall }
	end
	local flat = rows < columns
	g.rack = {
		kind = kind == "roofs" and "rack" or "stand", by = kind, flat = flat, columns = columns, rows = rows,
		percent = percent, width = width, bottom = right[2] + C.RIM, block = block,
		lines = flat and rows or columns, icons = columns * rows,
		foot = h.bottom, top = h.top,   -- (nothing stands beside the rows: what is over them starts at the housing)
		left = true, right = true,
		slots = { [1] = { right[1] + C.PAD, right[2] + C.RIM }, [-1] = { left[3] - C.PAD, left[2] + C.RIM } },
		rects = { [1] = right, [-1] = left },
	}
	g.left, g.right = h.left - g.cap, h.right + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- The room round the tracked bars inside their housing: the one rule every housing keeps (Shy.Housings.Pads), where
-- the look's art ends and the look's margin past it, as round the action bars. In the plan's measure: pixels while
-- `pixels`, else screen units, at `ppu` pixels a unit, a whole pixel at least. Kept as c.barsPad. Every bars' home is
-- sized by it (Parts.lua) and laid in it (Layout.lua).
function C.BarsPad(c, ppu, pixels)
	-- (Asked of the bars' own housing once it is made: a look's art may reach in by the kind of piece it dresses.)
	local flap = ns.Cockpit and ns.Cockpit.flap
	local look = flap and flap.shyLook or nil
	local l, t, r, b
	if Shy.Housings then
		l, t, r, b = Shy.Housings.Pads(look)
	else
		l, t, r, b = UI.LookReach(look)
		local m = max(UI.LOOK_MARGIN, tonumber(UI.LookDocks(look).margin) or UI.LOOK_MARGIN)
		l, t, r, b = l + m, t + m, r + m, b + m
	end
	local want = max(1, Round(max(l, t, r, b) * ppu))
	c.barsPad = pixels and want or want / ppu
	return c.barsPad
end

-- The whole console from `want`:
--   bar2, bar3        whether those bars are on
--   rackLeft/Right    whether the side bars are on
--   ours              the bars are ours (docked a seam apart), not the game's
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
--   rects[side]       the frame round it, its rack: { left, bottom, right, top }. None for rows of the housing
--   joined            the two bars stand in one block, the first rack's: rects[1] is round both, and there is no rects[-1]
--   sideRows          (on g) the side bars are rows of the housing, over the bars (C.SideShape, C.STACK_ORDER)
--   capsOff           (on g) the gryphons are put away: their room is the racks' on a narrow screen
--   sideRows (want)   every layout's side bars as rows of the housing, never racks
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
	-- (A fight's view of a plan's inputs changes only rows of the cockpit: its console is the plan's.)
	local over = ns.Layout and ns.Layout.ShownOf and ns.Layout.ShownOf(want)
	if over then return C.Build(over) end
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
	-- The gap between two rows: the bars' own spacing, ours too (a row docked on another in one housing stands its
	-- buttons' gap off, Shy.Housings), so the racks' rows beside them stand level.
	g.between = g.gap
	g.lane = g.button + g.between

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
	-- (A layout that stands a row as a column at the screen's right edge (role.edge): out of the stack, there. Bars of
	-- ours alone: the game's bottom bars are rows.)
	g.edge = nil
	if want.ours and role and role.edge and on[role.edge] then
		on[role.edge] = false
		g.edge = role.edge
	end
	local sequence = want.order or (role and role.order) or C.ORDER
	-- The side bars follow the rows (C.SideShape): racks level with them, or rows over them. (The map in the middle
	-- has its own block for them: Decked.)
	local sides = (want.rackLeft and 1 or 0) + (want.rackRight and 1 or 0)
	local mid = role and ((role.map == "mid" and want.low) or role.middle)
	g.rackShape, g.rackPercent, g.stand, g.capsOff = nil, nil, nil, nil
	g.shouldered = nil   -- your frames over the bars' shoulders: no room for them and the side bars at the bars' ends
	if not mid and style ~= "stack" and not want.sideRows then
		local outer = C.OUTER[style]
		local shape = outer and sides == 2 and outer
			or not outer and C.SideShape(1 + (on.bar2 and 1 or 0) + (on.bar3 and 1 or 0), sides, style) or nil
		local plain = g.width / 2 + C.PAD
		local reach = want.gryphons and max(0, C.GryphonReach(g.scale) - C.PAD) or 0
		-- (A layout that stands them away from the rows, role.side: there, where the screen has the room.)
		-- (Past your frames they have the shape racks beside the rows have: with one row of bars none, and they are rows.)
		local stand = role and sides == 2 and role.side or nil
		local there = stand and (C.STANDS[stand] or shape) or nil
		local function Fits(core)
			-- (Only where they fit at every size: a size picked never moves your keys.)
			if stand then
				return Stands.Fit(want, role, C.SIZES.grand, core, there) and Stands.Fit(want, role, size, core, there)
			end
			if outer then return OuterFit(want, g, size, core) end
			return RacksFit(want, role, shape, core, C.CORNERS[style], C.OWN_SIZE[style], g.shouldered)
		end
		local percent
		if there then
			percent = Fits(plain + reach)
			if not percent and reach > 0 then
				percent = Fits(plain)
				g.capsOff = percent and true or nil
			end
			if percent then
				g.rackShape, g.rackPercent, g.stand = there, percent, stand
				shape = nil
			end
		end
		g.shouldered = stand == "past" or nil
		stand = nil
		-- (A narrow screen: the gryphons give their room to the racks, rather than send the side bars under. Then your
		-- frames at the bars' ends go up over the bars' shoulders: the block stays three rows tall, never five.)
		local ends = role ~= nil and role.frames == "ends"
		for _ = 1, shape and 2 or 0 do
			percent = Fits(plain + reach)
			if not percent and reach > 0 then
				percent = Fits(plain)
				g.capsOff = percent and true or nil
			end
			if percent or not ends or g.shouldered then break end
			g.shouldered = true
		end
		if shape and percent then g.rackShape, g.rackPercent, g.outer = shape, percent, outer and true or nil end
		if not g.rackShape or g.stand then g.shouldered = nil end
	end
	-- (The cooldown manager between two decks, role.middle: no gryphons, whose ends would face it.)
	if role and role.middle and want.gryphons then g.capsOff = true end
	g.sideRows = not mid and not g.rackShape and (sides > 0 or style == "stack") or nil
	if g.sideRows then
		on.right, on.left = want.rackRight, want.rackLeft
		if want.order or (role and role.order) then
			-- (Bars that show from the floor up, the main bar lowest: the side bars over the rest.)
			local over = {}
			for i, bar in ipairs(sequence) do over[i] = bar end
			over[#over + 1], over[#over + 2] = "right", "left"
			sequence = over
		else
			sequence = C.STACK_ORDER
		end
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
	g.order = order   -- every row, floor up: the bars that are on, then the rows kept for those that are off
	-- By role the bars hang from their top edge just under your character's feet (role.bars, from the screen's
	-- middle), with the same under them for every class: the experience bar a seam under the housing, the pet
	-- deck a seam under that. The floor is where that leaves the bottom row. Never so low the lowest of them
	-- leaves the screen.
	if role then
		local height = want.height or C.ROLE_BASE
		g.k = C.RoleScale(height)
		local blockTall = g.shown * g.button + max(0, g.shown - 1) * g.between
		local function Foot() return g.floor - C.SEAM - below - deck end
		-- (A layout that keeps its bars on the floor: as low as what lies under them lets them.)
		g.floor = role.bars and height / 2 + role.bars * g.k - C.LIP - blockTall - C.RIM or 0
		if Foot() < C.SHELF + g.lift then g.floor = g.floor + C.SHELF + g.lift - Foot() end
		g.xp = g.floor - C.SEAM - below            -- the experience bar's foot (the second status bar stands on it)
		deckFoot = Foot()
	end
	g.rows = {}
	for i, bar in ipairs(order) do g.rows[bar] = g.floor + C.RIM + g.under + (i - 1) * g.lane end

	local blockTop = g.floor + C.RIM + g.under + g.shown * g.button + (g.shown - 1) * g.between
	g.block = blockTop - (g.floor + C.RIM + g.under)   -- the rows' own height: a rack beside them is as tall
	local left, bottom, right, top = C.Wrap(-g.width / 2, g.floor + C.RIM, g.width / 2, blockTop)
	-- The housing's top with every row of bars on (C.ORDER's): chat and the meter stand as tall as it asks, so fewer
	-- rows never shrink them.
	local topAll = EveryRow(g)
	g.topAll = max(top, topAll)

	local cl, ct, cr, cb = Reach(want.chat)
	local ml, mt, mr, mb = Reach(want.meter)
	-- (As tall as with every row of bars on, however many you keep: the rows never resize chat and the meter. The
	-- side bars as rows under them take the size's rise: the wings stand no higher for them while it lasts.)
	local roof = Roof(g)
	local tall = Stand(want, max(g.topAll + roof, topAll + roof + size.rise) - g.floor)
	-- (Racks past the wings: chat and the meter as tall as the racks, so the rim round the racks' buttons is the one
	-- round the bars. The buttons' size moves in steps.)
	if g.outer then
		local _, _, _, block = C.Racks(g, limits)
		tall = Stand(want, block + C.RIM + C.LIP)
	end
	g.wingTop = g.floor + tall
	-- By role the bars stand off the floor: chat and the meter keep the corners at the role's height.
	if role then g.wingTop = Stands.WingTop(want, role, size) end
	-- The housing is always snug: wings that must stand taller than the bars and plates (the windows'
	-- smallest heights, with their art) leave open world over the plates, never a blank housing under them.
	-- The map in the middle (the layout's map = "mid", the map's size given): the bars stand left of it, a seam off
	-- its side. g.x: their middle, from the screen's.
	-- The gryphons' room past the housing on each side (want.gryphons): what stands beside it keeps clear.
	g.cap = (want.gryphons and not g.capsOff) and max(0, C.GryphonReach(g.scale) - C.PAD) or 0
	-- (The cooldown manager in the middle, role.middle: the same, round the room it keeps.)
	local middle = role and (role.map == "mid" and want.low and want.low.width or role.middle)
	if middle then
		g.x = -(middle / 2 + C.SEAM + g.cap + (right - left) / 2)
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
		elseif g.stand then
			Stands.Lay(want, g, size)
		elseif g.rackShape then
			Flanks(want, g)
		else
			Stacked(want, g)
		end
		-- What lies under the floor is as wide as the main housing: never under the side bars or the corners.
		-- (The map in the middle: under the whole deck, the bars' block and its mirror. The pet deck is under the map.)
		g.span = { left = g.housing.left, right = g.x and -g.housing.left or g.housing.right }
		return g
	end

	-- The side bars (C.SideShape): racks a seam off the housing's sides, level with the rows, chat and the meter a seam
	-- past them; or rows of the housing. Either way the band stays one block, symmetric.
	local half = want.screen / 2
	-- (The housing's sides with the gryphons' room: g.cap.)
	left, right = left - g.cap, right + g.cap
	-- (Bookends' racks stand past the wings: their room comes off the wings' outer ends, not the inner.)
	local across = g.rackShape and C.SEAM + Beside(want, g) or 0
	local past = g.outer and 0 or across
	local wing = min(size.wing, floor(half - right - across - C.SEAM))

	g.chat = {
		width = Clamp(wing - cl - cr, limits.chatWidth),
		height = Clamp(tall - ct - cb, limits.chatHeight),
		right = left - past - C.SEAM - cr,   -- the frame's own corner, art excluded
		bottom = g.floor + cb,
	}
	g.chat.art = Art(g.chat.right - g.chat.width, g.chat.bottom, g.chat.width, g.chat.height, want.chat)
	local outLeft, outRight = g.chat.art[1], right + past
	if want.meter then
		g.meter = {
			width = Clamp(wing - ml - mr, limits.meterWidth),
			height = Clamp(tall - mt - mb, limits.meterHeight),
			left = right + past + C.SEAM + ml,   -- the frame's own corner, art excluded
			bottom = g.floor + mb,
		}
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		outRight = g.meter.art[3]
	end
	g.cornerLeft = g.meter and g.meter.art[1] or half - C.CORNER
	g.wings = { left = outLeft, right = outRight }   -- the band's outer ends, Bookends' racks a seam past them
	if g.outer then
		Outer(want, g, tall)
	else
		if g.rackShape then Flanks(want, g) else Stacked(want, g) end
		g.left, g.right = outLeft, outRight
	end

	-- Deck beside the console's left end when the screen is wide enough; else on the chat roof (Arrange.lua).
	g.deck = { left = g.left - C.SEAM - C.DECK, beside = g.left - C.SEAM - C.DECK >= -want.screen / 2 }
	g.span = { left = g.housing.left, right = g.housing.right }   -- as in the corner layouts
	return g
end
