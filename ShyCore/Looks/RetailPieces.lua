-- The retail look's pieces on screen: what each kind of piece wears inside its housing, as the modern game draws
-- that piece (UI.PieceDress). One dress a kind, told on its own, so one can be worn without the others.
-- Every measure is the modern game's own, in its units. Its art is drawn from its files by name (UI.DressArt).
local UI = Shy.UI
if not (UI and UI.PieceDress) then return end

local LOOK = "retail"
-- The modern game's inks: its gold, a quest's name, a line of it, one done, one failed, and each lit under the mouse.
local INK = { gold = { 1, 0.82, 0 }, head = { 191 / 255, 156 / 255, 0 }, line = { 0.8, 0.8, 0.8 }, lit = { 1, 1, 1 },
	done = { 0.6, 0.6, 0.6 }, failed = { 204 / 255, 25 / 255, 25 / 255 }, failedLit = { 1, 32 / 255, 32 / 255 } }
-- Its lettering: a header's and a line's.
local HEAD_FONT, LINE_FONT = "ObjectiveTrackerFont14", "ObjectiveTrackerFont12"

-- A piece's header, as its objective tracker's: 32 tall, the words 7 in, in gold, the fold button 18 by 19 one in
-- from the right. `right`: what a piece's own tools keep clear of while the button shows. One header for every piece
-- that has one: each dress below points at it, and it is told on its own as "header".
local Q = "ui-questtrackerbutton-"
local HEAD = { tall = 32, x = 7, right = 21,
	words = { font = HEAD_FONT, color = INK.gold },
	fold = { w = 18, h = 19, x = -1, light = Q .. "red-highlight",
		open = { up = Q .. "collapse-all", down = Q .. "collapse-all-pressed" },
		shut = { up = Q .. "expand-all", down = Q .. "expand-all-pressed" } } }
UI.PieceDress(LOOK, "header", { head = HEAD })
-- What stands in a column with your quests wears their header: the deck, the menu's drawer, the damage and threat
-- meters. Each keeps its own name on it.
for _, part in ipairs({ "deck", "drawer", "meter" }) do UI.PieceDress(LOOK, part, { head = HEAD }) end

-- Your quests, as its objective tracker lays them. The tracker is 260 wide.
--   head     its header, the one above. `title`: the game's words for it, said where the piece keeps no name of its own
--   top      the first section starts 38 under the tracker's top
--   section  a section's header: 26 tall, its art 300 by 30 on its middle, the words 7 in, the fold button 16 a side
--            one past the right. `under`: the first quest under it. `over`: what a section keeps over it
--   quest    a quest: 20 in, 10 under the one before. Its name in a line's lettering, in the header ink. `mark`: its
--            marker 20 a side, its top right 7 before the name and 5 over it
--   line     a line of it: 4 under the one before, a dash one unit high of its top and the words after it. One done
--            wears no dash and keeps its room. `tall`: a line of words
--   item     its item's button: 26 a side at the quest's top right, its frame 42 a side on its middle. The name ends
--            2 short of it
--   words    what the tracker says besides: a line's lettering
-- A tracker of ours that leads you stop by stop wears the same, and of its own parts:
--   type     its lettering by role: all of it in a line's face at each string's own size. The stop that leads in
--            the header's size, a stop's name in gold, a quest's name over its lines as a quest's
--   inks     its inks for the theme's: words a line's grey, quiet ones a done line's, lit ones white, gold for
--            what the theme draws in its own color
--   stop     a quest's name over its lines: its row 15 tall, 13 more a line it wraps to
--   check    a line done: its tick, 12 a side
--   line.counted   a count is said before its words ("3/15 Lost Book"), with no bar
UI.PieceDress(LOOK, "tracker", {
	width = 260,
	head = HEAD, title = "TRACKER_ALL_OBJECTIVES",
	top = 38, foot = 10,
	section = { tall = 26, x = 7, under = 10, over = 9,
		art = "ui-questtracker-secondary-objective-header", artW = 300, artH = 30, wide = 260,
		words = { font = HEAD_FONT, color = INK.gold },
		fold = { w = 16, h = 16, x = 1, light = Q .. "yellow-highlight",
			open = { up = Q .. "secondary-collapse", down = Q .. "secondary-collapse-pressed" },
			shut = { up = Q .. "secondary-expand", down = Q .. "secondary-expand-pressed" } } },
	quest = { x = 20, apart = 10, tall = 12,
		words = { font = LINE_FONT, color = INK.head }, lit = INK.gold,
		mark = { size = 20, x = -7, y = 5 } },
	line = { apart = 4, tall = 12, dash = "QUEST_DASH", dashY = 1, ready = "QUEST_WATCH_QUEST_READY",
		words = { font = LINE_FONT, color = INK.line }, lit = INK.lit, done = INK.done,
		failed = INK.failed, failedLit = INK.failedLit, counted = true },
	type = { all = { font = LINE_FONT, own = true },
		head = { font = HEAD_FONT, own = true, inks = { text = INK.gold } },
		stop = { font = LINE_FONT, own = true, inks = { text = INK.gold } },
		quest = { font = LINE_FONT, inks = { dim = INK.head } },
		section = { font = HEAD_FONT, inks = { dim = INK.gold, hot = INK.gold } } },
	inks = { text = INK.line, dim = INK.done, hot = INK.lit, head = INK.gold, alert = INK.gold, bad = INK.failed,
		accent = INK.gold },
	stop = { cap = 15, wrap = 13 },
	check = { art = "ui-questtracker-tracker-check", size = 12 },
	item = { size = 26, gap = 2, frame = Q .. "questitem-frame", frameSize = 42,
		light = "Interface\\Buttons\\ButtonHilight-Square" },
	words = { font = LINE_FONT, color = INK.line },
})

-- Your experience and the reputation you watch, as its status bars draw them. A bar is 11 tall, and every measure
-- here is for a bar that tall.
--   frame    its frame, drawn 571 by 17 round a bar 565 by 11: one past the bar's left and top, 5 past its right and
--            foot (its shadow). Its ends 12 and 16 wide keep their shape. The run between them is cut from 20 to 50
--            of it, clear of its marks. `ticks`: its nine marks, each cut from `tick` of it, a tenth of the bar apart
--   ground   the bar's ground, its ends 5 wide
--   fill     the fill: experience, experience while rested (`rest`: the rest state that says so), and a
--            reputation's by standing (hated to exalted). Its start 358 wide and its tip 18 keep their shape
--   coming   what rest will add: from the bar's start to the rested mark, under the ground, as much of its art as
--            the bar is full
--   pip      the rested mark: 10 by 14, 2 over the bar's middle, away within a hundredth of either end
--   words    its lettering
--   bare     no housing of ours round it
local X = "ui-hud-experiencebar-"
local REP = X .. "fill-reputation-faction-"
UI.PieceDress(LOOK, "xp", {
	tall = 11, bare = true,
	frame = { art = X .. "frame", tall = 17, left = 1, right = 5, top = 1, capL = 12, capR = 16, run = { 20, 50 },
		ticks = 9, tick = { 55, 59 } },
	ground = { art = X .. "background", cap = 5 },
	fill = { capL = 358, capR = 18, xp = X .. "fill-experience", rested = X .. "fill-rested", rest = 1,
		rep = { REP .. "red", REP .. "red", REP .. "orange", REP .. "yellow", REP .. "green", REP .. "green",
			REP .. "green", REP .. "green" } },
	coming = { art = X .. "fill-prediction" },
	pip = { art = X .. "frame-pip", w = 10, h = 14, y = 2, least = 0.01, most = 0.99 },
	words = { font = "TextStatusBarText" },
})
