-- Describes every screen layout, and calculates where the bars, chat and the damage meter go in it.
--
-- Pure arithmetic: only C.Rect touches a frame. Coordinates are UI units, x from the middle of the screen and y up from
-- its bottom edge. A rectangle is { left, bottom, right, top }.
--
-- C.Build(want) returns the plan `g`. Parts.lua places everything else around it (P.Role), and Layout.lua turns both
-- into an Edit Mode layout.
--
-- Names used here:
--   style     a layout's key. These are saved, so the oldest layout, Bridge, is still "console" (names: Preview.lua)
--   classic   the five layouts built from chat, bars and meter along the bottom: C.CLASSIC_ORDER
--   by role   every layout with a table in C.ROLE, which says where its pieces go. Most raise the bars off the floor
--   way       the same layout with the minimap in the bottom right corner is a second style: C.LOW, C.BASE
--   design    an older or newer version of a layout: C.DESIGNS
--   housing   the frame behind the bottom bars
--   wings     chat and the damage meter. Their top edge is the roof
--   racks     the frames behind the two side bars (bars 4 and 5)
--   plates    ShyFrames' player and target frames, when they're on top of the housing
--   floor     where the housing's bottom edge is
--   column    the pieces under the minimap, all as wide as it is
--
-- Bridge ("console"):
--
--   roof    ___________ ______ ____plate____|____plate____ ______ ___________
--          |  chat     | rack |  [][][][][][][][][][][]   | rack |  meter    |
--          |___________|______|__[][][][][][][][][][][]___|______|___________|  <- floor
--                      ============ experience bar ============
--
-- Bookends: the racks go outside chat and the meter (C.OUTER).
--
--   roof    ______ ___________ ____plate____|____plate____ ___________ ______
--          | rack |  chat     |  [][][][][][][][][][][]   |  meter    | rack |
--          |______|___________|__[][][][][][][][][][][]___|___________|______|  <- floor
--                             ====== experience bar ======
--
-- Open Floor ("open"): chat and the meter are in the corners. Side Racks ("flanks") is the same with taller racks, and
-- Bar Stack ("stack") has the side bars as extra rows on top of the others.
--
--    ________                    __________________________                    ________
--   |  chat  |                  |  [][][][][][][][][][][]  |                  |  meter |
--   |        |  ______________  |  [][][][][][][][][][][]  |  ______________  |        |
--   |        | | [][][][][][] | |  [][][][][][][][][][][]  | | [][][][][][] | |        |
--   |________| |_[][][][][][]_| |__[][][][][][][][][][][]__| |_[][][][][][]_| |________|
--
-- Most layouts by role:
--
--    ________                ____plate____|____plate____               ________
--   |  chat  |       ______ |  [][][][][][][][][][][]   | ______       |  meter |
--   |        |      |[][][]||  [][][][][][][][][][][]   ||[][][]|      |        |
--   |________|      |______||__[][][][][][][][][][][]___||______|      |________|
--                    ========== experience bar ==========
--
-- Every size has to be one its Edit Mode slider can reach. The meter's height has the coarsest steps, so the roof is
-- set from the meter, and chat matches it.
--
-- When the screen is too narrow, things give way in this order:
--   1. chat and the meter get narrower, down to the smallest Edit Mode allows
--   2. the racks' buttons get smaller
--   3. the gryphons are hidden (g.capsOff)
--   4. the side bars become rows on top of the others

local ADDON, ns = ...
local UI = Shy.UI
local floor, max, min = math.floor, math.max, math.min

local C = {}
ns.Console = C

-- How far the housing reaches past the bars: at each side, above and below. C.Refit sets them from the look.
C.PAD, C.LIP, C.RIM = 8, 8, 8
C.STEP = 16                  -- how far the roof is below the housing's top when there are no plates
C.SEAM = Shy.HUD.SEAM        -- the gap between any two pieces
C.CORNER = C.SEAM            -- the gap to the edge of the screen
-- wing: chat's and the meter's width, border included. rise: how far the roof is above the plates. A layout by role
-- gives its height for Roomy (role.chat), and the other sizes add the difference in rise.
C.SIZES = {
	compact = { wing = 290, rise = 0 },
	roomy = { wing = 380, rise = 40 },
	grand = { wing = 470, rise = 80 },
}
C.SIZE_ORDER = { "compact", "roomy", "grand" }
C.DEFAULT = "roomy"

---------------------------------------------------------------------------
-- The layouts
---------------------------------------------------------------------------

-- Sets of styles, filled in below:
--   STYLES    all of them
--   CORNERS   chat and the meter are in the bottom corners
--   ROLES     laid out by role
-- The _ORDER lists are the groups they're offered in.
C.STYLES = { console = true, bookends = true, flanks = true, open = true, stack = true }
C.CLASSIC_ORDER = { "console", "bookends", "flanks", "open", "stack" }
C.ROLE_ORDER = { "center", "duel", "spine", "healer", "healerside", "tank", "zen", "minimal" }
-- FAMED: like well-known player interfaces. MID: the minimap or the cooldown manager is between two blocks of bars.
-- WILD: the ways with the minimap low.
C.FAMED_ORDER = { "throwback", "horizon", "fineline", "wings", "lifeline", "tavern", "porch", "compass" }
C.MID_ORDER = { "hearth", "twin" }
-- LOW: a layout -> its way with the minimap low. BASE: the reverse.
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
-- The layouts to pick from, one card each.
C.OFFERED = { "console", "bookends", "flanks", "open", "stack", "horizon", "fineline", "porch", "hearth", "throwback",
	"compass", "center", "duel", "spine", "wings", "zen", "minimal", "twin", "tavern", "healer", "healerside", "lifeline",
	"tank" }
function C.Base(style)
	return C.BASE[style] or style
end
-- Which way of `base` to use when switching from the style `now`, so the minimap stays low if it was low.
function C.Matched(base, now)
	if C.Base(now) == base then return now end
	local low = C.LOW[C.Base(now)] == now
	return low and C.LOW[base] or base
end
-- Removed layouts, and what replaces them. Saved characters and shared setups can still have the old keys.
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
-- Where ShyPanel's info bars go: "split" is one under chat and one under the meter, "under" is a single row under the
-- action bars.
C.PANEL = { console = "under", bookends = "under", zen = "under", zenlow = "under", minimal = "under", minimallow = "under",
	horizon = "under", horizonlow = "under", fineline = "under", finelinelow = "under" }
-- set: the places in use (Places.For), if there are any. Where chat is at the bottom edge of the screen, no bar fits under
-- it, and a split layout has its row under the action bars.
C.PANEL_FOOT = 28   -- the least y of the chat frame's bottom with room for a bar under it
function C.Panel(style, set)
	local place = C.PANEL[style] or "split"
	local chat = set and set.chat
	if place == "split" and chat and chat[2] < C.PANEL_FOOT then return "under" end
	return place
end
-- STYLE_ORDER: every style. BOARD_ORDER: every style by role.
C.STYLE_GROUPS = { { "classic", C.CLASSIC_ORDER }, { "role", C.ROLE_ORDER }, { "famed", C.FAMED_ORDER },
	{ "mid", C.MID_ORDER }, { "wild", C.WILD_ORDER } }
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
-- Where the boss frames go: the top right corner of their column of five, in units. Always this place, whatever is shown
-- and however many bosses there are.
--   tall, short   on a screen at least `from` units tall, and on a lower one. Beside the buffs on a tall screen, and
--                 between the raid and your character on a short one.
--     usual       every layout without an entry in `styles`
--     styles      a layout -> its place. A way with the minimap low uses its base layout's when it has none.
--     side        where x is from: 1 the screen's right edge, 0 its middle
--     x, y        y is from the top of the screen
--     k           the frames' scale
C.BOSSES = { from = 1080,
	tall = { usual = { side = 1, x = -400, y = -196, k = 1 },
		styles = { console = { side = 1, x = -580, y = -20, k = 1 }, bookends = { side = 1, x = -580, y = -20, k = 1 },
			duel = { side = 1, x = -580, y = -20, k = 1 } } },
	short = { usual = { side = 0, x = -221, y = -20, k = 0.8 },
		styles = { healerside = { side = 0, x = -153, y = -122, k = 0.7 }, fineline = { side = 0, x = -133, y = -122, k = 0.7 },
			console = { side = 0, x = 290, y = -140, k = 0.8 }, bookends = { side = 0, x = 218, y = -140, k = 0.65 },
			flanks = { side = 0, x = 290, y = -140, k = 0.8 }, open = { side = 0, x = 290, y = -140, k = 0.8 },
			throwback = { side = 0, x = -153, y = -172, k = 0.7 }, duel = { side = 0, x = -221, y = -16, k = 0.7 } } } }
-- Returns x and y from the screen's top right corner, and the scale. width, height: the screen's. topStack: the height of
-- what is docked to the top of the screen, nil for nothing.
function C.BossCorner(style, width, height, topStack)
	local set = height >= C.BOSSES.from and C.BOSSES.tall or C.BOSSES.short
	local at = set.styles[style] or set.styles[C.Base(style)] or set.usual
	return at.x + (at.side - 1) * width / 2, at.y - (topStack or 0), at.k
end
-- The smallest screen a layout is offered on, in UI units. Every layout has written places for a 16:9 screen of any size.
-- narrow: the least height on a screen narrower than C.NARROW. If you already use it on a smaller one, you keep it.
C.NARROW = 1.7   -- width by height
C.FITS = { hearth = { narrow = 1200 }, twin = { narrow = 1200 }, healer = { narrow = 1050 }, console = { narrow = 1000 },
	bookends = { narrow = 1000 }, throwback = { narrow = 1000 }, wings = { narrow = 1000 }, flanks = { narrow = 950 },
	open = { narrow = 950 }, tavern = { narrow = 950 }, duel = { narrow = 850 }, stack = { narrow = 850 }, porch = { narrow = 850 },
	compass = { narrow = 800 } }
-- The same for characters whose places are worked out instead of written (Before.lua). offer: the height it's offered from.
-- Below wide and tall it isn't used at all.
C.RULED = { hearth = { wide = 1800, offer = 1000 }, twin = { wide = 1800, offer = 1000 }, healer = { wide = 1500, tall = 1050 },
	wings = { wide = 1500, offer = 850 }, tavern = { wide = 1300, offer = 950 }, compass = { tall = 800 }, porch = { tall = 800, offer = 900 },
	duel = { offer = 850 }, stack = { offer = 850 }, console = { offer = 1000 }, bookends = { offer = 1000 }, flanks = { offer = 950 }, open = { offer = 950 }, throwback = { offer = 1000 } }
C.SHORT = "center"   -- offered first on a screen too small for C.STYLE
-- nil when any screen will do. ruled: for a layout whose places are worked out.
function C.Needs(style, ruled)
	local list = ruled and C.RULED or C.FITS
	return list[style] or list[C.Base(style)]
end
-- Whether to offer a layout on a screen. Returns true, or false and the reason to show the player. `height` can be nil
-- to check only the width. using: whether a layout you already use still works there. ruled: as for C.Needs.
function C.Fits(style, width, height, using, ruled)
	local least = C.Needs(style, ruled)
	if not least then return true end
	if least.narrow and height and not using and height < least.narrow and width / height < C.NARROW then
		return false, "Needs a wider screen"
	end
	if least.wide and width < least.wide then return false, "Needs a wider screen" end
	local tall = max(least.tall or 0, not using and least.offer or 0)
	if height and height < tall then return false, "Needs a taller screen" end
	return true
end
-- The layouts by role. Offsets are from the middle of the screen, y up, on a screen 1080 units tall. They grow with the
-- screen's height (C.RoleScale).
--
-- The bars, chat and the meter:
--   bars      the housing's top edge. nil: the bars are on the floor
--   order     the bars from the bottom up, instead of C.ORDER
--   reveal    only the main bar shows until you point at the bars. The others fade instead of hiding, so their keys
--             keep working (Drawers.lua)
--   edge      a bar ("bar3") that becomes an upright column at the right edge of the screen
--   side      where the side bars go, if not beside the rows (C.STANDS)
--   sideFoot  "floor": side bars at the screen's edges start at the floor, instead of being centered
--   chat      the height of chat and the meter at Roomy
--   wing      their width, as a share of the size's. nil: 1
--   column    they're as wide as the minimap's column instead, at every size
--   meter     "chat": the meter is on top of chat. "second": a second chat window is in the bottom right corner with
--             the meter on top of it (g.second)
--   combat    the meter only shows in combat
--   plays     "healer" or "tank", for layouts made for one. Sets your role, and healers get ShyFrames' healing grid
--
-- The minimap and the cooldown manager:
--   map       "low": the bottom right corner, under the meter. "mid": the bottom middle, between two blocks of bars.
--             "west": the top left corner. nil: the top right. The menu, bags and quests stay at the top right
--   mapHead   which side of the minimap its header is on, "foot" or "top". nil: "foot" in the lower half of the screen
--   mapScale  the minimap's size, as a share of its usual width
--   middle    the cooldown manager is in the bottom middle, between two blocks of bars. This is how wide a gap it gets
--   cockpit   the bottom edge of the cooldown manager, when it isn't right above the bars
--
-- The unit frames:
--   unitX, unitY   the center of your target's frame. Yours mirrors it. unitX = "rack": above the middle of a rack
--                  (C.RackWidth). unitY = nil: as low as the bars allow. The pet, focus and target of target frames
--                  follow them (P.Role)
--   frames         somewhere else instead:
--                    "low"      just above the ends of the bars
--                    "corner"   the top left corner, your target to the right of you
--                    "ends"     at the two ends of the bars, past the racks (C.EndsReach)
--                    "roofs"    you on top of chat, your target on top of the meter
--
-- threat, the threat meter: w is its width, rows the most rows it shows. One of these says where it is:
--   under = "targettarget" or "target", beside = "target", over = "meter", "chat" or "target"
--
-- group, the party and raid frames: w and h are the size.
--   x, y             the center
--   left, y          against the left edge of the screen
--   under            right under your character, above the cooldown manager
--   over             on top of "chat" or "meter", as wide as it
--   corner           the top left corner, under your frames if they're there
--   party            "row" or "column"
--   raid             how the raid frames are grouped, a key of Enum.RaidGroupDisplayType
--   near             ShyFrames' party is a column this wide beside your frames, and the rest is only for the raid
--   low              ShyFrames' party is one row under your character, and the rest is only for the raid
C.ROLE = {
	-- Heads Up. The threat meter is as wide as the tracked bars on the other side.
	center = { bars = -249, unitX = "rack", unitY = -150, chat = 190,
		threat = { beside = "target", w = 178, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	duel = { bars = -249, unitX = "rack", unitY = 90, chat = 190, side = "hung",
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Your frames are at the two ends of the cooldown manager, at your character's feet.
	spine = { cockpit = -215, unitX = 250, unitY = -180, chat = 170,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { left = true, y = -20, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" },
		order = { "main", "bar2", "bar3" }, reveal = true },
	-- Huddle. Your party or raid is right under your character, with your frames at its two ends.
	healer = { plays = "healer", bars = -345, unitX = 460, unitY = -150, chat = 190,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { under = true, w = 760, h = 200, low = true, near = 165, party = "row", raid = "SeparateGroupsVertical" } },
	-- Sideline. Your party or raid is left of your character.
	healerside = { plays = "healer", bars = -345, unitX = 280, unitY = -190, chat = 190,
		threat = { under = "targettarget", w = 175, rows = 3 },
		group = { x = -440, y = 40, w = 380, h = 340, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Bulwark. The threat meter mirrors the party: beside your target, and just as wide.
	tank = { plays = "tank", bars = -264, unitX = "rack", unitY = -140, chat = 190,
		threat = { beside = "target", w = 165, rows = 8 },
		group = { left = true, y = -60, w = 300, h = 280, near = 165, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- One long line: the main bar, then a unit frame and a side bar at each end.
	zen = { bars = -244, frames = "ends", chat = 120, wing = 0.75, side = "past",
		threat = { over = "meter", w = 220, rows = 2 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" },
		combat = true, order = { "main", "bar2", "bar3" }, reveal = true },
	minimal = { bars = -244, unitX = 230, unitY = -170, chat = 150, wing = 0.85,
		threat = { under = "targettarget", w = 175, rows = 2 },
		group = { x = -520, y = -90, w = 300, h = 260, near = 165, party = "column", raid = "SeparateGroupsHorizontal" },
		combat = true, order = { "main", "bar2", "bar3" }, reveal = true },
	-- Like the original game: your frames at the top left, two side bars at the right.
	throwback = { frames = "corner", chat = 190, side = "right",
		threat = { over = "meter", w = 220, rows = 4 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Everything in one low line along the bottom.
	horizon = { frames = "ends", chat = 120, wing = 0.85,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Your party is between you and your target.
	fineline = { frames = "low", unitX = 260, chat = 130, wing = 0.85,
		threat = { over = "target", w = 175, rows = 3 },
		group = { x = -490, y = 60, w = 400, h = 300, low = true, party = "row", raid = "SeparateGroupsVertical" } },
	-- A column down each side of the screen, both as wide as the minimap, with an upright side bar inside each.
	wings = { bars = -249, frames = "ends", chat = 190, column = true, side = "edges", sideFoot = "floor",
		threat = { beside = "target", w = 180, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- The minimap is between two mirrored blocks of bars, two rows each.
	hearth = { frames = "low", map = "mid", mapHead = "foot", unitX = 300, chat = 190, edge = "bar3", mapScale = 0.75,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Twin Decks. Like Hearth, with the cooldown manager in the middle.
	twin = { frames = "low", middle = 300, unitX = 300, chat = 190, edge = "bar3",
		threat = { over = "meter", w = 220, rows = 4 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Chat windows are narrow here so the meter, on top of the second one, stays clear of your frames.
	tavern = { frames = "low", unitX = 280, meter = "second", combat = true, chat = 170, wing = 0.7,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 280, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- Everything is in the bottom third: a side bar on top of chat and of the meter, and your frames on those.
	porch = { frames = "roofs", chat = 240, wing = 1.1, side = "roofs",
		threat = { over = "target", w = 175, rows = 3 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	-- The minimap and your group at the top left, your quests at the top right.
	compass = { frames = "low", map = "west", mapHead = "top", unitX = 280, chat = 190,
		threat = { over = "meter", w = 220, rows = 4 },
		group = { corner = true, w = 300, h = 240, party = "column", raid = "SeparateGroupsHorizontal" } },
	lifeline = { plays = "healer", frames = "low", unitX = 280, chat = 170,
		threat = { over = "meter", w = 220, rows = 3 },
		group = { over = "chat", h = 300, party = "row", raid = "SeparateGroupsHorizontal" } },
	-- Bar Stack. threat.w also sets how wide the tracked bars are, so it's the target frame's width: they go above it.
	stack = { frames = "ends", chat = 190,
		threat = { over = "meter", w = 175, rows = 4 },
		group = { over = "chat", h = 260, party = "column", raid = "SeparateGroupsHorizontal" } },
}
for _, style in ipairs(C.CLASSIC_ORDER) do
	if C.ROLE[style] then
		C.ROLES[style] = true
		C.BOARD_ORDER[#C.BOARD_ORDER + 1] = style
	end
end
for base, low in pairs(C.LOW) do
	local way = {}
	for key, value in pairs(C.ROLE[base]) do way[key] = value end
	way.map = "low"
	C.ROLE[low] = way
end
-- The bars a layout starts with, for layouts that don't start with all of them. rows: 1 to 3, the main bar included.
C.WEARS = { horizon = { rows = 2, left = false, right = false }, horizonlow = { rows = 2, left = false, right = false },
	fineline = { rows = 2 }, finelinelow = { rows = 2 } }
function C.Wears(style)
	local w = C.WEARS[style]
	return { rows = w and w.rows or #C.ORDER, left = not (w and w.left == false), right = not (w and w.right == false) }
end

---------------------------------------------------------------------------
-- Designs
---------------------------------------------------------------------------

-- An update must not rearrange anyone's screen. So when we redesign a layout, the old version stays here, and a
-- character keeps it until they pick the layout again (Layout.lua, L.Design).
--
-- Each list is oldest first, and its index is the saved design number (`rev` below): only ever add to the end.
--   role    replaces its C.ROLE table. false: not by role
--   wears   replaces its C.WEARS entry. false: starts with all bars
-- If one entry in a list has a field, all of them need it. Layouts without a list have one design.
--
-- C.Wear puts a design in use by writing it into C.ROLE, C.ROLES, C.BOARD_ORDER and C.WEARS, so everything else just
-- reads those.
C.DESIGNS = {
	wings = {
		{ role = { bars = -249, meter = "chat", unitX = "rack", unitY = -150, chat = 160, side = "edges",
			threat = { over = "meter", w = 220, rows = 4 },
			group = { over = "chat", h = 260, party = "row", raid = "SeparateGroupsHorizontal" } } },
		{ role = C.ROLE.wings },
	},
	stack = { { role = false }, { role = C.ROLE.stack } },
	hearth = { { wears = false }, { wears = { rows = 2 } }, { wears = false } },
	twin = { { wears = { rows = 2 } }, { wears = false } },
}
-- worn: layout -> the design in use, if one was ever set
-- stamp: counts design changes
-- told: the C.OnDesign callbacks
-- lows: a role table -> its copy with the minimap low
-- classic: which layouts are classic
local design = { worn = {}, stamp = 0, told = {}, lows = {}, classic = {} }
for _, style in ipairs(C.CLASSIC_ORDER) do design.classic[style] = true end
for base, low in pairs(C.LOW) do design.lows[C.ROLE[base]] = C.ROLE[low] end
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
-- The newest design's number.
function C.Latest(style)
	local list = C.DESIGNS[C.Base(style)]
	return list and #list or 1
end
-- The number of the design in use.
function C.Rev(style)
	local base = C.Base(style)
	return design.worn[base] or C.Latest(base)
end
-- Returns a design's C.ROLE and C.WEARS tables, either can be nil. `rev` nil: the design in use.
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
-- Puts a design in use without telling anyone. Returns false if it doesn't exist.
function design.Put(base, rev)
	local list = C.DESIGNS[base]
	if not (list and list[rev]) then return false end
	local role, wears = C.Design(base, rev)
	local low = C.LOW[base]
	C.ROLE[base], C.WEARS[base] = role, wears
	if low then C.ROLE[low], C.WEARS[low] = role and design.Low(role) or nil, wears end
	-- Whether a classic layout is by role depends on its design.
	if design.classic[base] and (role ~= nil) ~= (C.ROLES[base] == true) then
		C.ROLES[base] = role ~= nil or nil
		for i = #C.BOARD_ORDER, 1, -1 do
			if C.BOARD_ORDER[i] == base then table.remove(C.BOARD_ORDER, i) end
		end
		if role then C.BOARD_ORDER[#C.BOARD_ORDER + 1] = base end
	end
	design.worn[base] = rev
	C.kept.now, C.kept.g = nil, nil   -- that plan was for the other design
	return true
end
-- Puts a design in use. `rev` nil: the newest. Returns true if that changed anything.
function C.Wear(style, rev)
	local base = C.Base(style)
	rev = rev or C.Latest(base)
	if rev == C.Rev(base) or not design.Put(base, rev) then return false end
	design.stamp = design.stamp + 1
	for _, fn in ipairs(design.told) do fn(base, rev) end
	return true
end
-- Changes whenever a design does. Use it in cache keys.
function C.Designed() return design.stamp end
-- Calls fn(base, rev) when a design is put in use.
function C.OnDesign(fn) design.told[#design.told + 1] = fn end
function design.Back(base, was, ok, ...)
	design.Put(base, was)
	if not ok then error((...), 0) end
	return ...
end
-- Calls fn(...) with another design in use just for that call, and returns its results. Callbacks don't run.
function C.As(style, rev, fn, ...)
	local base = C.Base(style)
	local was = C.Rev(base)
	if rev == was or not design.Put(base, rev) then return fn(...) end
	return design.Back(base, was, pcall(fn, ...))
end
-- How many rows a set of bars ({ bar2, bar3, right, left }) needs, the main bar included. Bar 3 is always the third row,
-- even with bar 2 off.
function C.RowsOf(bars)
	return bars.bar3 and 3 or bars.bar2 and 2 or 1
end
-- Which bar choices the player changed from what the layout starts with. Returns { rows, left, right }: true or nil.
-- used: the bars with buttons on them (Layout.Used), or nil. One of those being off isn't counted as a choice, because
-- bars also go off when ShyBars doesn't load or copies the game's switches.
function C.SetByHand(style, rows, left, right, used)
	local was = C.Wears(style)
	local set = { rows = rows ~= nil and rows ~= was.rows or nil, left = (left and true or false) ~= was.left or nil,
		right = (right and true or false) ~= was.right or nil }
	if used then
		if set.rows and rows < C.RowsOf(used) then set.rows = nil end
		if used.left and not left then set.left = nil end
		if used.right and not right then set.right = nil end
	end
	return set
end
-- Which bars to have on after switching to the layout `to`: what it starts with and the bars in `used` (as in
-- C.SetByHand), except for the choices in `set`, which stay as they are. Returns rows, left, right.
function C.Carry(to, rows, left, right, set, used)
	local wears = C.Wears(to)
	set = set or {}
	if used then
		wears.rows = max(wears.rows, C.RowsOf(used))
		wears.left, wears.right = wears.left or used.left == true, wears.right or used.right == true
	end
	if set.rows then wears.rows = rows end
	if set.left then wears.left = left and true or false end
	if set.right then wears.right = right and true or false end
	return wears.rows, wears.left, wears.right
end
-- Whether the bars are in two blocks, with the minimap or the cooldown manager between them (Hearth and Twin Decks).
-- The right block is the two side bars.
function C.Mid(style)
	local role = C.ROLE[style]
	return role ~= nil and (role.map == "mid" or role.middle ~= nil)
end
-- "healer", "tank" or nil.
function C.Plays(style)
	local role = C.ROLE[style]
	return role and role.plays or nil
end
-- The area around your character, which party and raid frames stay out of. All shares of the screen's width or height.
--   wide, foot, top   the area
--   give              how far a party row may reach into its bottom, when a short screen leaves no other place
--   band              the same for the healer's raid frames
C.CHARACTER = { wide = 0.22, foot = 0.30, top = 0.72, give = 0.06, band = 0.11 }
function C.Character(width, height)
	local Z = C.CHARACTER
	return { -width * Z.wide / 2, height * Z.foot, width * Z.wide / 2, height * Z.top }
end
-- Whether a rectangle is outside that area. `give` nil: C.CHARACTER.give.
function C.ClearOfCharacter(rect, width, height, give)
	local z, Z = C.Character(width, height), C.CHARACTER
	if rect[3] <= z[1] + C.HAIR or rect[1] >= z[3] - C.HAIR then return true end
	if rect[2] >= z[4] - C.HAIR then return true end
	return rect[4] <= height * (Z.foot + (give or Z.give)) + C.HAIR
end
C.ROLE_BASE, C.ROLE_LEAST = 1080, 0.85   -- the screen height C.ROLE is written for, and the smallest scale
-- The scale for C.ROLE's offsets on a screen this tall.
function C.RoleScale(height)
	return max(C.ROLE_LEAST, (height or C.ROLE_BASE) / C.ROLE_BASE)
end
---------------------------------------------------------------------------
-- Sizes
---------------------------------------------------------------------------

-- The pet bar, under the main bars with a housing. Every layout keeps its room for every class, so nothing moves when a
-- pet appears, or when you mind control something.
--   base   its buttons' size at 100%
--   row    its size settings, chosen so its buttons and gaps match the bars above (set below)
--   pad    how far its background reaches when it's somewhere else (PetBar.lua)
--   was    the room older layouts kept for it (Layout.lua, L.Drop)
C.PET = { count = 10, base = 30, pad = 4, was = 35 }
C.PARTY = 0.78   -- the height of ShyFrames' party row in classic layouts, as a share of a plate
-- The default height and size of ShyFrames' player and target frames, and the room they need on the housing. Side Racks
-- always keeps that room, so its racks have the same size with or without them.
C.FRAMES = { height = 64, size = 0.94 }
C.PLATES = C.FRAMES.height * C.FRAMES.size + C.SEAM
C.HAIR = 0.5    -- pieces overlapping or apart by less than this count as touching
C.EPS = 0.001   -- floating point error, for checking whether something fits
C.SIDES = 4     -- how many numbers are in a rectangle
C.SAME = 0.01   -- a position read back from a frame counts as unchanged within this
-- The housings' frame level (LOW strata, so below the action buttons and above the chat window), the corner size of
-- their look, and a temporary position for pieces Arrange.lua hasn't placed yet.
C.HOUSING_LEVEL, C.BRACKETS, C.PLACEHOLDER = 30, 10, 300
C.SHELF = C.SEAM             -- the gap between the floor and what's under it
C.DECK = Shy.HUD.COLUMN      -- the width of the minimap's column

-- The side bars' shape in a rack, { across, down } by how many rows the other bars have. There's never a rack on one
-- side only: with one side bar on, or a single row of bars, they become rows on top of the others instead.
--   SIDE_SHAPE   most layouts: as tall as the rows beside them
--   SHELVES      Open Floor: on the floor
--   TALL         Side Racks: on the floor, up to the top of your unit frames
--   OUTER        Bookends: outside chat and the meter, for any number of rows
--   OWN_SIZE     layouts whose racks never use smaller buttons. If they don't fit, they become rows
C.SIDE_SHAPE = { [2] = { 6, 2 }, [3] = { 4, 3 } }
C.SHELVES = { [2] = { 6, 2 }, [3] = { 6, 2 } }
C.TALL = { [2] = { 3, 4 }, [3] = { 3, 4 } }
C.SIDE_SHAPES = { open = C.SHELVES, flanks = C.TALL }
C.OUTER = { bookends = { 2, 6 } }
C.OWN_SIZE = { open = true }
-- Other places for the two side bars (role.side), and their shape there. Only with both on. If they don't fit, they go
-- beside the rows as usual.
--   roofs   one on top of chat, one on top of the meter, as wide as the window
--   hung    one under your unit frame, one under your target's
--   right   two columns at the right, left of the minimap's column
--   edges   one column inside each edge of the screen
--   past    outside your unit frames, when those are at the two ends of the bars. Shaped as beside the rows
C.STANDS = { roofs = { 12, 1 }, hung = { 4, 3 }, right = { 1, 12 }, edges = { 1, 12 } }
C.ROOF_LEAST = 60    -- on a roof, chat gets at least wide enough for buttons this size (percent)
C.LONE = { right = true, edges = true, past = true }   -- these can't slide away as a drawer: nothing is next to them
C.AURAS = 120        -- the room for your buffs at the top, when the minimap's size isn't known
C.THREAT_ROOM = 150  -- the room for the threat meter under the columns at the right
C.QUESTS = 380       -- the height every layout plans for the quest list: its first steps and your errands
C.QUESTS_LEAST = 290 -- the shortest the quest list gets with two steps and your errands in it
C.THREAT = { head = 25, row = 20, rows = 4, scale = 1 }   -- the threat meter's size while it's off. It keeps its place
-- The shape of a rack beside the rows, { across, down }. nil: the side bars become rows. `sides` is how many are on.
function C.SideShape(rows, sides, style)
	if sides < 2 then return nil end
	return (C.SIDE_SHAPES[style] or C.SIDE_SHAPE)[rows]
end
C.BUTTONS = 12               -- in a bar
-- The rows from the bottom up. The main bar is on top, the reverse of the game's order.
C.ORDER = { "bar3", "bar2", "main" }
-- The same with the side bars as rows. The left one (bar 5) is on top.
C.STACK_ORDER = { "bar3", "bar2", "main", "right", "left" }
C.BUTTON = 45                -- an action button at 100% (ActionBarButtonContainerTemplate)
-- The gryphons at the ends of the main bar, at the game's size (MainMenuBarEndCaps). Housing.lua draws ours.
--   toes    how far the game's overlap the bar
--   gap     we keep the toes this far from the buttons
--   size    their scale
--   art     how far the game's bar art reaches below the bar
--   sides   point and to: the corners they're anchored by. x: the direction towards the bar. cap: the game's frame
C.GRYPHON = { w = 154, h = 95, toes = 30, gap = 10, size = 1, art = 5, level = 100, sublevel = 5,
	sides = {
		{ key = "left", atlas = "ui-hud-actionbar-gryphon-left", point = "RIGHT", to = "LEFT", x = 1, cap = "LeftEndCap" },
		{ key = "right", atlas = "ui-hud-actionbar-gryphon-right", point = "LEFT", to = "RIGHT", x = -1, cap = "RightEndCap" },
	} }
function C.GryphonK()
	return C.GRYPHON.size
end
-- How far a gryphon overlaps the end of the bars.
function C.GryphonIn(k)
	return C.GRYPHON.toes * k - C.GRYPHON.gap
end
-- How far it reaches past the end of the bars.
function C.GryphonReach()
	local k = C.GryphonK()
	return C.GRYPHON.w * k - C.GryphonIn(k)
end
-- The Edit Mode settings our layouts give the bars: icon size in percent, and icon padding. The game scales the padding
-- with the icons, so 3 at 80% is 2.4 on screen.
C.ICON = 80
C.SPACING = 3
local function PetMake(icon, spacing)
	local button, gap = C.PET.base * icon / 100, spacing * icon / 100
	return { icon = icon, spacing = spacing, button = button, gap = gap,
		width = C.PET.count * button + (C.PET.count - 1) * gap }
end
C.PET.row = PetMake(C.ICON * C.BUTTON / C.PET.base, C.SPACING * C.PET.base / C.BUTTON)
-- Returns the pet bar's row for an icon size in percent, or the usual one without it. The rows are kept: there are as many
-- as Edit Mode's slider has steps.
local petRows = {}
function C.PetRow(icon)
	if not icon or icon == C.PET.row.icon then return C.PET.row end
	local row = petRows[icon] or PetMake(icon, C.PET.row.spacing)
	petRows[icon] = row
	return row
end
C.RAID_TAB = 22      -- how much of the raid manager shows at the edge of the screen when it's folded away
C.RAID_CELLS = 5     -- raid frames in a row
C.RAID_H = { compact = 40, roomy = 44, grand = 48 }
C.RAID_W = { least = 72, most = 144, step = 2 }        -- the range of Edit Mode's slider

local function Round(v) return floor(v + 0.5) end

---------------------------------------------------------------------------
-- The menu and bags under the minimap
---------------------------------------------------------------------------

-- Sizes the menu or the bag bar to fit `room`, in steps of its Edit Mode slider. It can still be too wide at the
-- slider's minimum. `natural` is its size at 100% { w, h }, and `limits` is { min, max, step } in percent. Returns
-- { w, h, percent }, in `into` if that's given.
function C.RowFit(natural, room, limits, into)
	local step = limits[3] or 1
	local percent = floor(room / natural.w * 100 / step) * step
	percent = max(limits[1], min(limits[2], percent))
	into = into or {}
	into.w, into.h, into.percent = natural.w * percent / 100, natural.h * percent / 100, percent
	return into
end

-- The menu and side bars can be drawers (Drawers.lua), each with a handle to click:
--   C.HEAD   the menu's header, with the line under it
--   C.PULL   the same header without the line, which is all that's left when the drawer is closed
--   C.GRIP   the width of a rack's handle. It fills the gap between the rack's buttons and the bars'
-- C.Heads reads the first two from the look, which can change.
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

-- Reads the housing's margins from the look. Both sides use the wider one, so the layout stays symmetric. Returns them
-- as a string, to compare with the last plan's.
function C.Refit()
	if not Shy.Housings then return C.PAD .. ":" .. C.LIP .. ":" .. C.RIM end
	local l, t, r, b = Shy.Housings.Pads()
	C.PAD, C.LIP, C.RIM = max(l, r), t, b
	C.GRIP = 2 * C.PAD + C.SEAM
	return C.PAD .. ":" .. C.LIP .. ":" .. C.RIM
end
C.Refit()

-- Places the menu and the bag bar in one panel (the tray) under the minimap, or under `under` if that's given.
--
-- `now`:
--   screen, height   the screen's size
--   map              the minimap's size { width, height }
--   column           { menu, bags }: each from C.RowFit, or nil
--   right            the panel's right edge. nil: at the edge of the screen
--   topStack         the height of any bars along the top edge of the screen
--   drawer, tucked   the menu is a drawer, and it's closed. A closed drawer opens over what's below it
-- `fit`: shrink a row that's wider than the minimap. Edit Mode's sliders don't go low enough, but Arrange.lua can scale
--   the frame. Rows are then measured at the size they have now (row.stands, in percent).
-- `into`: a table to reuse for the result. Its old contents are lost.
--
-- Returns rectangles `menu`, `bags`, `tray` and `pull` (the drawer's header), nil for what isn't there, and:
--   scale   how much `fit` shrank each row
--   top     where the panel starts
--   rows    how much height it takes, 0 with nothing in it
--   foot    where that ends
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

-- How wide the minimap's column is: the map, or the quests under it when they're wider.
function C.ColumnWide(now) return max(now.map.width, C.DECK) end

-- The bottom of the minimap's column with the quests at their planned height (C.QUESTS) and the menu open under them.
-- What stands under the column stays below this. The same whether the menu is open or closed, so opening it moves nothing
-- else. tall: another height for the quests.
function C.QuestFoot(now, tall)
	C.Heads()
	local top = (now.height or C.ROLE_BASE) - C.CORNER - (now.topStack or 0) - now.map.height - (now.mapStack or 0) - C.SEAM
	local foot = top - C.HEAD - (tall or C.QUESTS)
	local column = C.Column(now, foot, true)
	return column.tray and column.tray[2] or foot
end

-- How much height the minimap's column is missing: how far what stands under it reaches into it, with the quests at
-- their shortest. 0 when it all fits. L.Fitted makes room by this much.
C.MAP_LEAST = 0.6   -- the smallest it makes the map, as a share of its usual size
function C.ColumnShort(want, g)
	if not (want.map and want.column) then return 0 end
	local r = want.screen / 2 - C.CORNER
	local l = r - C.ColumnWide(want)
	local top = ns.Parts.ColumnClear(g, want, want.threat or C.THREAT, 0, l, r)
	for _, art in ipairs({ g.corner or false, g.meter and g.meter.art or false, g.rack and g.rack.rects and g.rack.rects[1] or false }) do
		if art and art[1] < r and art[3] > l then top = max(top, art[4] + C.SEAM) end
	end
	return max(0, top - C.QuestFoot(want, C.QUESTS_LEAST))
end
-- How much too wide a map between the two blocks of bars is: twice what the left block reaches into chat.
function C.MapWide(g)
	if not (g.low and g.role and g.role.map == "mid" and g.chat and g.span) then return 0 end
	return max(0, 2 * (g.chat.art[3] + C.SEAM - g.span.left))
end

---------------------------------------------------------------------------
-- Racks
---------------------------------------------------------------------------

-- Returns the rectangle of what a rack is next to and slides behind as a drawer: chat or the meter in Bookends, else
-- the housing. `side`: 1 right, -1 left.
function C.Host(g, side)
	-- In Hearth it's the minimap, except for a left bar without the right one: that's next to the meter.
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

-- Returns the table with percent, icons, columns, rows, lines and flat for the side bar on `side`.
function C.RackShape(rack, side)
	return rack.shapes and rack.shapes[side] or rack
end

-- Returns the rectangle of a rack's drawer handle, or nil if it has none. When the handle is above or below the rack,
-- the second result says which side of the rack it's on: "bottom" or "top".
function C.Grip(g, side)
	local r = g.rack and g.rack.rects and g.rack.rects[side]
	if not r or C.LONE[g.stand] or g.rack.lone and g.rack.lone[side] then return nil end
	local host = C.Host(g, side)
	if g.stand then
		local line = g.stand == "roofs" and r[2] - C.SEAM / 2 or r[4]
		return { r[1], line - C.GRIP / 2, r[3], line + C.GRIP / 2 }, g.stand == "roofs" and "bottom" or "top"
	end
	local centre = (side > 0 and r[1] or r[3]) - side * C.SEAM / 2
	return { centre - C.GRIP / 2, host[2], centre + C.GRIP / 2, host[4] }
end

-- The size of a raid frame, so that a row of them is about as wide as chat. Returns { w, h }, in `into` if given.
function C.Raid(size, into)
	local def = C.SIZES[size] or C.SIZES[C.DEFAULT]
	local w = floor(def.wing / C.RAID_CELLS / C.RAID_W.step) * C.RAID_W.step
	into = into or {}
	into.w, into.h = max(C.RAID_W.least, min(C.RAID_W.most, w)), C.RAID_H[size] or C.RAID_H[C.DEFAULT]
	return into
end

-- Returns a frame's left, bottom, right and top in UIParent units. nil when it's off screen, false when its position is
-- secret.
function C.Rect(frame)
	return UI.ScreenRect(frame)
end

-- The housing's rectangle around a block of bars. `head` replaces the reach above it.
function C.Wrap(left, bottom, right, top, head)
	return left - C.PAD, bottom - C.RIM, right + C.PAD, top + (head or C.LIP)
end

-- How far a window's border reaches past it: left, top, right, bottom.
local function Reach(wing)
	if not wing then return 0, 0, 0, 0 end
	return wing[1] or 0, wing[2] or 0, wing[3] or 0, wing[4] or 0
end

local function Clamp(v, range) return max(range[1], min(range[2], Round(v))) end

-- A window's rectangle with its border.
local function Art(left, bottom, width, height, reach)
	local l, t, r, b = Reach(reach)
	return { left - l, bottom - b, left + width + r, bottom + height + t }
end

-- Returns the height of a side bar's buttons at an icon size, and the width of its rack.
local function Upright(percent, columns, rows)
	local k = percent / 100
	local block = (rows * C.BUTTON + (rows - 1) * C.SPACING) * k
	local width = (columns * C.BUTTON + (columns - 1) * C.SPACING) * k + 2 * C.PAD
	return block, width
end

-- The largest icon size whose `rows` fit in the height `room`, at most `cap`.
local function Fit(room, rows, limits, cap)
	local step = limits.iconSize[3] or 1
	local percent = room / (rows * C.BUTTON + (rows - 1) * C.SPACING) * 100
	percent = floor(percent / step) * step
	return max(limits.iconSize[1], min(limits.iconSize[2], cap or limits.iconSize[2], percent))
end

-- Picks the best of `shapes` for a rack with this much height: one that fits, that fills the most of it, and then with
-- the bigger buttons. Fills closer than NEAR count as equal.
-- `cap`, `least`: the largest and smallest icon size. With `least` the result can be too tall.
-- Returns icon size, columns, rows, the buttons' height, the rack's width, and whether it fits.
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

-- The height a rack beside the housing can fill.
function C.RackRoom(g)
	return g.block + (C.SIDE_SHAPES[g.style] == C.TALL and g.plates or 0) + C.EPS
end
-- The side bars' size in their racks, from what Build decided (g.rackShape, g.rackPercent). Returns the same as Shape.
function C.Racks(g, limits)
	if g.outer or g.stand then   -- OuterFit or Stands.Fit found the size
		local percent, columns, rows = g.rackPercent, g.rackShape[1], g.rackShape[2]
		local block, width = Upright(percent, columns, rows)
		return percent, columns, rows, block, width, true
	end
	return Shape(C.RackRoom(g), limits, g.rackPercent or C.ICON, nil, { g.rackShape })
end

-- The width of a rack beside the housing, or 0.
local function Beside(want, g)
	if not g.rackShape or g.stand then return 0 end
	local _, _, _, _, width = C.Racks(g, want.limits)
	return width
end

-- In layouts with your unit frames at the ends of the bars (role.frames = "ends"), how much width they need there.
C.ENDS_GAP = 8
function C.EndsReach(want, role)
	if not (role and role.frames == "ends") then return 0 end
	local units = want.units or (ns.Parts and ns.Parts.UNITS) or {}
	local p, t = units.player or { 0 }, units.target or { 0 }
	return C.ENDS_GAP + max(p[1], t[1])
end

-- The narrowest chat and the meter can be, borders included.
local function LeastWing(want)
	local limits = want.limits
	local cl, _, cr = Reach(want.chat)
	local ml, _, mr = Reach(want.meter)
	return max(limits.chatWidth[1] + cl + cr, want.meter and limits.meterWidth[1] + ml + mr or 0)
end

-- The largest icon size at which two racks fit beside the housing, with chat and the meter at their narrowest, or nil.
--   core         half the housing's width, gryphons included
--   corners      chat and the meter are in the screen's corners
--   own          only try the normal size
--   shouldered   your unit frames aren't at the ends of the bars after all (see Build)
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

-- Rounds a height for chat and the meter up to one that both can have.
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

-- EveryRow: where the housing's top would be with all three rows on. Roof: how far the roof is above the housing.
local function EveryRow(g)
	local rows = #C.ORDER
	return g.floor + C.RIM + g.under + rows * g.button + (rows - 1) * g.between + C.LIP
end
local function Roof(g) return g.plates > 0 and g.plates or -C.STEP end

-- The icon size for Bookends' racks, or nil if they don't fit. Based on the height with all three rows on, so turning a
-- row on or off doesn't move them.
local function OuterFit(want, g, size, core)
	local shape = C.OUTER[g.style]
	local tall = Stand(want, EveryRow(g) + Roof(g) + size.rise - g.floor)
	local percent, _, _, _, across = Shape(tall - C.RIM - C.LIP + C.EPS, want.limits, C.ICON, nil, { shape })
	if core + C.SEAM + LeastWing(want) + C.SEAM + across > want.screen / 2 + C.EPS then return nil end
	return percent
end

-- The width of a rack beside three rows. role.unitX = "rack" uses this even when there is no rack.
function C.RackWidth()
	local _, width = Upright(C.ICON, C.SIDE_SHAPE[3][1], C.SIDE_SHAPE[3][2])
	return width
end

-- The width of chat and the meter before any narrowing.
function C.WingWide(role, size)
	if role and role.column then return C.DECK end
	return Round(size.wing * (role and role.wing or 1))
end

-- The side bars away from the rows (C.STANDS).
local Stands = {}

-- The top edge of chat and the meter in a layout by role.
function Stands.WingTop(want, role, size)
	local base = C.SIZES[C.DEFAULT].rise
	local k = C.RoleScale(want.height)
	return C.CORNER + (want.footStack or 0) + Stand(want, Round((role.chat + size.rise - base) * k))
end

-- Returns the lowest and highest y for a side bar in a column: under your buffs, and for "right" above the meter and
-- threat meter.
function Stands.Span(want, role, size, kind)
	local low = C.CORNER + (want.footStack or 0)
	if kind == "right" then low = Stands.WingTop(want, role, size) + 2 * C.SEAM + C.THREAT_ROOM end
	local P, auras = ns.Parts, C.AURAS
	if want.map and P and P.AuraRows then auras = select(3, P.AuraRows(want)) * P.CELL end
	return low, (want.height or C.ROLE_BASE) - C.CORNER - (want.topStack or 0) - auras - C.SEAM
end

-- With role.unitX = "rack": returns the x of your unit frames' centers, half the width of the wider one, and your
-- frame's height.
function Stands.Frames(want, core)
	local units, plain = want.units or {}, ns.Parts and ns.Parts.UNITS or {}
	local p, t = units.player or plain.player or { 178, 60 }, units.target or plain.target or { 175, 56 }
	return core + C.SEAM + C.RackWidth() / 2, max(p[1], t[1]) / 2, p[2]
end

-- The largest icon size at which the side bars fit at role.side, or nil. `core` is half the housing's width, gryphons
-- included.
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
		-- Not if they would be under the minimap's column. Your unit frames move down there to make room for the quests.
		local x, wide = Stands.Frames(want, core)
		if x + max(wide, C.RackWidth() / 2) > half - C.CORNER - C.DECK - C.SEAM then return nil end
		return C.ICON
	elseif kind == "past" then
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

---------------------------------------------------------------------------
-- The parts of a plan
--
-- Each of these adds to the plan `g` from the inputs `want` (both described above C.Build).
---------------------------------------------------------------------------

-- On a short screen the damage meter shares its height with the threat meter on top of it, so the quests above keep
-- their planned height. The two together are as tall as chat if they fit, or else reach up to the quests' column.
-- With want.meterStands the meter keeps that height and only the threat meter's rows give way.
-- Sets the meter's height, and g.threatRows: the most rows the threat meter may show. No limit when there's room.
local function Share(want, g)
	local meter, role, limits = g.meter, g.role, want.limits
	local least = limits.meterHeight[1]
	if want.meterStands then meter.height = Clamp(want.meterStands, limits.meterHeight) end
	local under = want.map and want.column and g.meter.art[3] > want.screen / 2 - C.CORNER - C.ColumnWide(want)
	-- Small frames or a side bar on the meter's roof hold it up.
	if not under or g.roofed or g.stand == "roofs" then return end
	local piece, scale = want.threat or C.THREAT, want.threat and want.threat.scale or 1
	local over = role == nil or role.threat.over == "meter"
	local rows = over and min(piece.rows, role and role.threat.rows or piece.rows) or 0
	local rowsLeast = over and ns.Parts.THREAT_LEAST or 0
	local bottom, borders = meter.art[2], meter.art[4] - meter.art[2] - meter.height
	local function Top(height, shown)
		local threat = shown > 0 and C.SEAM + (piece.head + shown * piece.row) * scale or 0
		return bottom + height + borders + threat
	end
	local limit = C.QuestFoot(want) - 2 * C.SEAM
	if Top(meter.height, rows) <= limit then return end
	local step = limits.meterHeight[3] or 1
	for _, roof in ipairs({ min(limit, g.chat.art[4]), limit, C.QuestFoot(want, C.QUESTS_LEAST) - 2 * C.SEAM }) do
		for shown = rows, rowsLeast, -1 do
			local height = want.meterStands and meter.height
				or min(meter.height, floor((meter.height - (Top(meter.height, shown) - roof)) / step + C.EPS) * step)
			if height >= least and Top(height, shown) <= roof + C.HAIR then
				meter.height, g.threatRows = height, over and shown or nil
				return
			end
		end
	end
	if not want.meterStands then meter.height = least end
	g.threatRows = over and rowsLeast or nil
end

-- Places chat and the meter in the bottom corners, both the same width, and the minimap if it's low. They get narrower
-- to stay clear of what's in the middle: the housing, the racks and ShyFrames' small frames (want.beside). If even the
-- narrowest doesn't fit beside those small frames, the frames go on top of chat and the meter instead (g.roofed).
local function Corners(want, g, size)
	local limits = want.limits
	local half = want.screen / 2
	local cl, ct, cr, cb = Reach(want.chat)
	local ml, mt, mr, mb = Reach(want.meter)
	local line = g.wingTop
	g.line = line
	local least = max(limits.chatWidth[1] + cl + cr, want.meter and limits.meterWidth[1] + ml + mr or 0)
	-- How far the middle reaches from the center of the screen. With two blocks (g.x), that's the outer edge of the left
	-- one.
	local core = (g.x and -g.housing.left or g.housing.right) + g.cap
	local function Room(inner) return floor(half - C.CORNER - inner - C.SEAM) end
	local bars = g.x and 0 or Beside(want, g)
	-- With unitX = "rack" your unit frames need the racks' room even without racks.
	if bars == 0 and not g.x and g.role and g.role.unitX == "rack" then bars = C.RackWidth() end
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
	local wing = min(C.WingWide(g.role, size), room)
	-- With a side bar on top, the window is exactly as wide as the bar.
	if g.stand == "roofs" then
		local _, _, _, block, across = C.Racks(g, limits)
		wing = floor(across)
		-- The meter has a side bar and your target on top of it. On a short screen it gets shorter until they fit under
		-- the quests, and chat with it.
		if want.map and want.column then
			local units = want.units or ns.Parts and ns.Parts.UNITS or {}
			local on = C.SEAM + C.RIM + block + C.LIP + C.SEAM + (units.target and units.target[2] or 0)
			line = min(line, max(C.QuestFoot(want) - C.SEAM - on, C.CORNER + g.lift + limits.chatHeight[1]))
			g.line = line
		end
	end
	-- The minimap, when it isn't at the top right (role.map). At the top left it makes room for the raid manager's tab
	-- when you're in a group.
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
	-- fa: the height of ShyPanel's bars under chat or the meter, whichever is taller, so both windows move up the same.
	local fa, lift = want.facts or 0, g.lift
	g.chat = {
		width = width,
		height = Clamp(line - C.CORNER - lift - ct - cb - fa, limits.chatHeight),
		right = -half + C.CORNER + cl + width,
		bottom = C.CORNER + lift + cb + fa,
	}
	g.chat.art = Art(g.chat.right - width, g.chat.bottom, width, g.chat.height, want.chat)
	-- The second chat window mirrors chat.
	g.second = nil
	if g.role and g.role.meter == "second" then
		local l = half - C.CORNER - (g.chat.art[3] - g.chat.art[1])
		g.second = { left = l + cl, bottom = g.chat.bottom, width = width, height = g.chat.height,
			art = { l, g.chat.art[2], half - C.CORNER, g.chat.art[4] } }
	end
	-- The meter goes on top of chat, the second chat window or the low minimap, or in the corner. `on` is the chat window
	-- under it. Then only ShyPanel bars docked to the meter itself need room below it (want.roofFacts).
	local stacked = g.role and g.role.meter == "chat"
	local on = stacked and g.chat.art or g.second and g.second.art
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
		Share(want, g)
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		if stacked then g.leftTop = g.meter.art[4] end
	end
	g.corner = g.second and { g.second.art[1], g.second.art[2], g.second.art[3], g.meter and g.meter.art[4] or g.second.art[4] }
		or g.meter and not stacked and g.meter.art or (low and g.low) or nil
	g.wings = { left = g.chat.art[1], right = g.corner and g.corner[3] or g.housing.right + g.cap }
	g.cornerLeft = g.corner and min(g.corner[1], low and g.low[1] or g.corner[1]) or half - C.CORNER
end

-- Hearth and Twin Decks: the side bars are two rows in a block that mirrors the housing. With both on, the right rack
-- holds them both and there's no left one (rack.joined).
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

-- The housing's rectangle with the gryphons included.
local function Capped(g)
	local h = g.housing
	return { left = h.left - g.cap, right = h.right + g.cap, bottom = h.bottom, top = h.top }
end

-- The side bars are rows in the housing, so they have no racks. Also used with no side bars on.
local function Stacked(want, g)
	local h = g.housing
	g.rack = {
		kind = "row", flat = true, columns = C.BUTTONS, rows = 1,
		percent = C.ICON, width = h.right - h.left, bottom = g.floor + C.RIM,
		lines = 1, icons = C.BUTTONS,
		foot = h.bottom, top = h.top,
		left = want.rackLeft and true or false, right = want.rackRight and true or false,
		slots = { [1] = g.rows.right and { -g.width / 2, g.rows.right } or nil,
			[-1] = g.rows.left and { g.width / 2, g.rows.left } or nil },
		rects = {},
	}
	g.left, g.right = h.left - g.cap, h.right + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- The usual racks, at the two sides of the housing. A rack is left out if there's no room between the housing and chat
-- or the corner.
local function Flanks(want, g)
	local half = want.screen / 2
	local h = Capped(g)
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	-- As tall as the housing, with the buttons centered. In Side Racks and Open Floor, only as tall as the buttons.
	local foot, top = g.floor, g.housing.top
	local inner = foot + C.RIM + max(0, (top - foot - C.RIM - C.LIP - block) / 2)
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

-- Bookends' racks, outside chat and the meter and as tall as them. Without a meter, the right one is by the housing.
-- Rack.lua makes them follow their window.
local function Outer(want, g, tall)
	local percent, columns, rows, block, width = C.Racks(g, want.limits)
	local l, r = g.wings.left - C.SEAM, g.wings.right + C.SEAM
	local inner = g.floor + C.RIM + max(0, (tall - C.RIM - C.LIP - block) / 2)
	g.rack = {
		kind = "rack", flat = false, columns = columns, rows = rows,
		percent = percent, width = width, bottom = inner, block = block,
		lines = columns, icons = columns * rows,
		foot = g.floor, top = g.wingTop,
		left = true, right = true,
		slots = { [1] = { r + C.PAD, inner }, [-1] = { l - C.PAD, inner } },
		rects = { [1] = { r, g.floor, r + width, g.wingTop }, [-1] = { l - width, g.floor, l, g.wingTop } },
	}
	g.left, g.right = l - width, r + width
end

-- The side bars' racks somewhere else on the screen (role.side).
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
		-- Whatever goes on top of chat or the meter now goes on top of these bars.
		g.leftTop = left[4]
		local under = g.meter and g.meter.art or right
		g.corner = { under[1], under[2], under[3], right[4] }
	elseif kind == "hung" then
		local x, _, high = Stands.Frames(want, h.right + g.cap)
		local top = (want.height or C.ROLE_BASE) / 2 + g.role.unitY * g.k - high / 2 - C.SEAM
		-- The same position Shy.HUD gives a bar docked under a unit frame: the buttons one seam below it, and the rack's edge
		-- in the middle of that seam.
		local foot, head = top - block - C.RIM, top + C.SEAM / 2
		left, right = { -x - width / 2, foot, -x + width / 2, head }, { x - width / 2, foot, x + width / 2, head }
	elseif kind == "past" then
		local x = h.right + g.cap + C.EndsReach(want, g.role) + C.ENDS_GAP
		local foot = h.bottom + max(0, (h.top - h.bottom - tall) / 2)
		left, right = { -x - width, foot, -x, foot + tall }, { x, foot, x + width, foot + tall }
	else
		-- A column, vertically centered if there's room.
		local low, high = Stands.Span(want, g.role, size, kind)
		local foot = max(low, min((want.height or C.ROLE_BASE) / 2 - tall / 2, high - tall))
		if g.role.sideFoot == "floor" then foot = low end
		local outer = half - C.CORNER - C.DECK - C.SEAM
		if kind == "edges" then
			outer = half - C.CORNER - max(g.chat.art[3] - g.chat.art[1], C.DECK, g.low and g.low[3] - g.low[1] or 0) - C.SEAM
		end
		right = { outer - width, foot, outer, foot + tall }
		left = { -outer, foot, -outer + width, foot + tall }
	end
	local slots = { [1] = { right[1] + C.PAD, right[2] + C.RIM }, [-1] = { left[3] - C.PAD, left[2] + C.RIM } }
	-- "right": both bars are in one rack, as far apart as their buttons.
	local joined = kind == "right"
	if joined then
		slots[-1] = { slots[1][1] - C.SPACING * percent / 100, slots[1][2] }
		right[1] = slots[-1][1] - (width - C.PAD)
		left = nil
	end
	local flat = rows < columns
	g.rack = {
		joined = joined,
		kind = kind == "roofs" and "rack" or "stand", by = kind, flat = flat, columns = columns, rows = rows,
		percent = percent, width = width, bottom = right[2] + C.RIM, block = block,
		lines = flat and rows or columns, icons = columns * rows,
		foot = h.bottom, top = h.top,   -- the housing's: these say how high the block of bars is, and the racks aren't in it
		left = true, right = true,
		slots = slots,
		rects = { [1] = right, [-1] = left },
	}
	g.left, g.right = h.left - g.cap, h.right + g.cap
	g.deck = { left = g.chat.art[1], beside = false }
end

-- The padding around the tracked bars in their panel, the same as around the action bars. Sets c.barsPad and returns
-- it, in pixels with `pixels`, else in units. `ppu` is pixels per unit; the padding is always a whole number of pixels.
function C.BarsPad(c, ppu, pixels)
	-- The padding can depend on the kind of piece, so pass the tracked bars' panel once it exists.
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

---------------------------------------------------------------------------
-- The plan
---------------------------------------------------------------------------

-- While Arrange.lua places everything, C.Pass(now, g) makes C.Build(now) return the plan `g` it already has. Layout.lua
-- keeps its other plans for those inputs in C.pass too. C.Pass(nil) ends it. In between, don't change `now` or `g`.
C.pass = {}
function C.Pass(now, g)
	local pass = C.pass
	pass.now, pass.g, pass.c, pass.fight, pass.checked = now, g, nil, nil, nil
end

-- The last plan L.Plan made: the inputs (now) and the plan (g).
C.kept = {}

-- Makes the plan `g` from the inputs `want` (Layout.lua collects them in Now).
--
-- `want`:
--   style, size             keys of C.STYLES and C.SIZES. nil: the defaults
--   screen, height          the screen's size
--   bar2, bar3              whether those bars are on
--   rackLeft, rackRight     whether the side bars are on
--   ours                    the bars are ShyBars', not the game's
--   order                   the rows from the bottom up, instead of the layout's
--   sideRows                always make the side bars rows
--   gryphons                make room for the gryphons
--   under                   the height of what's under the housing: the experience bar
--   plates                  the height of ShyFrames' player and target frames on the housing, or 0
--   beside                  the widths of ShyFrames' small frames beside those, { left, right }
--   units                   the sizes of ShyFrames' frames, by unit
--   chat, meter             how far each window's border reaches past it, { left, top, right, bottom }.
--                           meter = false: no meter
--   threat                  the threat meter's size (ShyThreat's T:Piece). nil while it's off: C.THREAT
--   meterStands             the height the damage meter was set up with, for the layout in use
--   petGap                  the space between the main housing and the pet bar's: 0 if they're joined. nil: the pet bar goes
--                           in the middle of its deck
--   petBare                 true if they're joined and the look has no panels, so the bars are only a seam apart
--   petFoot                 how much further than C.RIM the main housing reaches under its bars. Some looks size their
--                           border by the housing, and C.RIM is for the look in general. nil: 0
--   low                     the minimap's size, for layouts that move it
--   facts, roofFacts       the height of ShyPanel's bars under chat and the meter, and under a meter on top of another
--                           window
--   topStack, footStack     the height of any bars along the top and bottom edges of the screen
--   grouped                 you're in a group
--   limits                  the ranges of Edit Mode's sliders, { min, max, step }: chatWidth, chatHeight, meterWidth,
--                           meterHeight, iconSize
--
-- `g`:
--   housing                 { left, bottom, right, top }, by name
--   head                    how far the housing reaches above its top row
--   floor                   its bottom edge
--   rows                    bar -> the bottom of its row. order: all of them from the bottom up. stacked: only those on
--   button, gap, lane       a button's size, the gap between two, and the distance from one row to the next
--   x                       the middle of the housing, when it isn't the middle of the screen (C.Mid)
--   edge                    the bar that's a column at the right edge of the screen (role.edge)
--   cap                     the room for a gryphon at each end. capsOff: hide them, there isn't enough
--   sideRows                the side bars are rows in the housing
--   stand                   where the side bars are, if not beside the rows (a key of C.STANDS)
--   shouldered              your unit frames don't fit at the ends of the bars, so they go just above them
--   chat, meter, second     the windows: size, position, and `art`, the rectangle with the border. chat's `right` and
--                           the meter's `left` are the corners Edit Mode anchors them by
--   threatRows              the most rows the threat meter can show on top of the damage meter. nil: no limit
--   wingTop, line           the roof. line: only in the corner layouts
--   roofed                  ShyFrames' small frames go on the roof
--   low                     the minimap's rectangle, in layouts that move it
--   corner                  the rectangle of what's in the bottom right corner, or nil
--   leftTop                 the top of what's in the bottom left corner, when that isn't chat
--   pet, petRow             the pet bar's housing, and the bottom of its buttons
--   xp                      the bottom edge of the experience bar
--   span                    how wide the experience bar can be, { left, right }
--   deck                    where the guide panel goes. beside: there's room for it left of the bars
--   k                       C.RoleScale, only for layouts by role
--   rack                    the side bars. Sides are 1 for right and -1 for left:
--                             kind           "rack": it follows chat or the meter. "flank": beside the housing. "row":
--                                            rows in the housing. "stand": somewhere else (`by` says where)
--                             left, right    whether that bar has a place
--                             rects[side]    its rectangle. None for rows
--                             slots[side]    { the inner edge of its buttons, their bottom }
--                             joined         rects[1] holds both bars, and there's no rects[-1]
--                             percent        icon size
--                             columns, rows  its shape
--                             lines, flat    the shape as Edit Mode has it: how many rows, and whether it's horizontal
--                             shapes[side]   the same fields for one bar, when the two differ (C.RackShape)
--                             lone[side]     true for a bar with nothing beside it to slide into, so it has no drawer
function C.Build(want)
	if C.pass.g and want == C.pass.now then return C.pass.g end
	if C.kept.g and want == C.kept.now then return C.kept.g end
	-- In combat Layout.lua uses a copy of the inputs that only changes the cooldown manager. This plan is the same.
	local over = ns.Layout and ns.Layout.ShownOf and ns.Layout.ShownOf(want)
	if over then return C.Build(over) end
	local limits = want.limits
	local size = C.SIZES[want.size] or C.SIZES[C.DEFAULT]
	local style = C.STYLES[want.style] and want.style or C.STYLE
	local role = C.ROLE[style]
	-- Only classic layouts have your unit frames on the housing.
	local plates = role and 0 or (want.plates or 0)
	if style == "flanks" then plates = max(plates, C.PLATES) end
	local g = { style = style, plates = plates, role = role }
	g.scale = C.ICON / 100
	g.button = C.BUTTON * g.scale
	g.gap = C.SPACING * g.scale
	g.width = (C.BUTTONS * C.BUTTON + (C.BUTTONS - 1) * C.SPACING) * g.scale
	g.pitch = g.button + g.gap
	-- The same gap between rows as between buttons, so the racks' rows line up with them.
	g.between = g.gap
	g.lane = g.button + g.between

	-- Under the housing: the experience bar, then the pet bar (deck).
	local below = want.under or 0
	local deck = g.button + 2 * C.RIM
	g.lift = want.footStack or 0
	local deckFoot = C.SHELF + g.lift
	g.xp = deckFoot + deck
	g.floor = g.xp + below + C.SHELF
	g.under = 0
	local on = { main = true, bar2 = want.bar2, bar3 = want.bar3 }
	-- Only ShyBars' bars can be upright columns here. The game's stay rows.
	g.edge = nil
	if want.ours and role and role.edge and on[role.edge] then
		on[role.edge] = false
		g.edge = role.edge
	end
	local sequence = want.order or (role and role.order) or C.ORDER

	-- Decide where the side bars go: at role.side, else in racks beside the rows, else as rows.
	local sides = (want.rackLeft and 1 or 0) + (want.rackRight and 1 or 0)
	local mid = role and ((role.map == "mid" and want.low) or role.middle)
	g.rackShape, g.rackPercent, g.stand, g.capsOff = nil, nil, nil, nil
	g.shouldered = nil
	if not mid and style ~= "stack" and not want.sideRows then
		local outer = C.OUTER[style]
		local shape = outer and sides == 2 and outer
			or not outer and C.SideShape(1 + (on.bar2 and 1 or 0) + (on.bar3 and 1 or 0), sides, style) or nil
		local plain = g.width / 2 + C.PAD
		local reach = want.gryphons and max(0, C.GryphonReach() - C.PAD) or 0
		-- `there`: their shape at role.side. "past" isn't in C.STANDS, because it uses the shape of racks beside the rows.
		local stand = role and sides == 2 and role.side or nil
		local there = stand and (C.STANDS[stand] or shape) or nil
		local function Fits(core)
			-- They must fit at the largest size too, so changing the size never moves your bars somewhere else.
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
		-- Try with gryphons, then without. With your unit frames at the ends of the bars, then try both again with the
		-- frames moved up out of the way.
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
	-- In Twin Decks a gryphon would be next to the cooldown manager.
	if role and role.middle and want.gryphons then g.capsOff = true end
	g.sideRows = not mid and not g.rackShape and (sides > 0 or style == "stack") or nil
	if g.sideRows then
		on.right, on.left = want.rackRight, want.rackLeft
		if want.order or (role and role.order) then
			local over = {}
			for i, bar in ipairs(sequence) do over[i] = bar end
			over[#over + 1], over[#over + 2] = "right", "left"
			sequence = over
		else
			sequence = C.STACK_ORDER
		end
	end

	-- Bars that are off get the rows above the others, where they'll go if they're turned on later.
	local order = {}
	for _, bar in ipairs(sequence) do
		if on[bar] then order[#order + 1] = bar end
	end
	g.shown = #order
	g.stacked = {}
	for i, bar in ipairs(order) do g.stacked[i] = bar end
	for _, bar in ipairs(sequence) do
		if not on[bar] then order[#order + 1] = bar end
	end
	g.order = order
	-- By role the top edge is given (role.bars), so the floor depends on how many rows there are. It moves up if the pet
	-- bar would end up below the screen.
	if role then
		local height = want.height or C.ROLE_BASE
		g.k = C.RoleScale(height)
		local blockTall = g.shown * g.button + max(0, g.shown - 1) * g.between
		local function Foot() return g.floor - C.SEAM - below - deck end
		g.floor = role.bars and height / 2 + role.bars * g.k - C.LIP - blockTall - C.RIM or 0
		if Foot() < C.SHELF + g.lift then g.floor = g.floor + C.SHELF + g.lift - Foot() end
		g.xp = g.floor - C.SEAM - below
		deckFoot = Foot()
	end
	g.rows = {}
	for i, bar in ipairs(order) do g.rows[bar] = g.floor + C.RIM + g.under + (i - 1) * g.lane end

	local blockTop = g.floor + C.RIM + g.under + g.shown * g.button + (g.shown - 1) * g.between
	g.block = blockTop - (g.floor + C.RIM + g.under)   -- the height of the rows
	local left, bottom, right, top = C.Wrap(-g.width / 2, g.floor + C.RIM, g.width / 2, blockTop)

	-- The roof. Planned for all three rows, so chat and the meter don't resize when you turn a row on or off. Side bars as
	-- extra rows use up the size's rise first.
	local topAll = EveryRow(g)
	g.topAll = max(top, topAll)

	local cl, ct, cr, cb = Reach(want.chat)
	local ml, mt, mr, mb = Reach(want.meter)
	local roof = Roof(g)
	local tall = Stand(want, max(g.topAll + roof, topAll + roof + size.rise) - g.floor)
	-- In Bookends the racks' buttons come in fixed sizes, so chat and the meter match the racks' height.
	if g.outer then
		local _, _, _, block = C.Racks(g, limits)
		tall = Stand(want, block + C.RIM + C.LIP)
	end
	g.wingTop = g.floor + tall
	if role then g.wingTop = Stands.WingTop(want, role, size) end

	g.cap = (want.gryphons and not g.capsOff) and max(0, C.GryphonReach() - C.PAD) or 0
	-- With something in the middle, the housing goes left of it.
	local middle = role and (role.map == "mid" and want.low and want.low.width or role.middle)
	if middle then
		g.x = -(middle / 2 + C.SEAM + g.cap + (right - left) / 2)
		left, right = left + g.x, right + g.x
	end
	g.housing = { left = left, bottom = bottom, right = right, top = top }
	local wide = C.PET.row.width + 2 * C.PAD
	g.pet = { left = -wide / 2, bottom = deckFoot, right = wide / 2, top = deckFoot + deck }
	-- The pet bar is protected and ShyXP's bar isn't, so it can't dock there (HUD.Refused). Joined, it's a tab on the main
	-- housing (Housings.lua, G.tab). There's no border between them, so the buttons start at the main one's edge: the
	-- padding under its bars is then the room above the buttons, as much as under them. Separate, the gap between the two
	-- is added. A look without panels only needs one seam under the bars. All of it depends on the
	-- look, so L.FitPet saves the position again when it changes.
	g.petRow = deckFoot + C.RIM
	if want.petGap and not g.x then
		local apart = want.petBare and C.SEAM - C.RIM or (want.petFoot or 0) + (want.petGap > 0 and want.petGap + C.LIP or 0)
		g.petRow = g.floor - below - apart - C.PET.row.button
	end
	g.head = top - blockTop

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
		-- With two blocks the experience bar runs under both.
		g.span = { left = g.housing.left, right = g.x and -g.housing.left or g.housing.right }
		return g
	end

	-- Bridge and Bookends: chat and the meter are right beside the racks or the housing. Bookends' racks are on their
	-- outer side (g.outer), so there they only make the windows narrower.
	local half = want.screen / 2
	left, right = left - g.cap, right + g.cap
	local across = g.rackShape and C.SEAM + Beside(want, g) or 0
	local past = g.outer and 0 or across
	local wing = min(size.wing, floor(half - right - across - C.SEAM))

	g.chat = {
		width = Clamp(wing - cl - cr, limits.chatWidth),
		height = Clamp(tall - ct - cb, limits.chatHeight),
		right = left - past - C.SEAM - cr,
		bottom = g.floor + cb,
	}
	g.chat.art = Art(g.chat.right - g.chat.width, g.chat.bottom, g.chat.width, g.chat.height, want.chat)
	local outLeft, outRight = g.chat.art[1], right + past
	if want.meter then
		g.meter = {
			width = Clamp(wing - ml - mr, limits.meterWidth),
			height = Clamp(tall - mt - mb, limits.meterHeight),
			left = right + past + C.SEAM + ml,
			bottom = g.floor + mb,
		}
		g.meter.art = Art(g.meter.left, g.meter.bottom, g.meter.width, g.meter.height, want.meter)
		outRight = g.meter.art[3]
	end
	g.cornerLeft = g.meter and g.meter.art[1] or half - C.CORNER
	g.wings = { left = outLeft, right = outRight }
	if g.outer then
		Outer(want, g, tall)
	else
		if g.rackShape then Flanks(want, g) else Stacked(want, g) end
		g.left, g.right = outLeft, outRight
	end

	-- The guide panel goes left of everything if the screen is wide enough, else on top of chat (Arrange.lua).
	g.deck = { left = g.left - C.SEAM - C.DECK, beside = g.left - C.SEAM - C.DECK >= -want.screen / 2 }
	g.span = { left = g.housing.left, right = g.housing.right }
	return g
end
