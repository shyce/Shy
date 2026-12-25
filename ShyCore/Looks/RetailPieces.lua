-- How headers, the quest tracker, chat and the experience bar are drawn in the Retail look (UI.PieceDress in
-- UI/LookParts.lua). The sizes are the modern game's, in units. Art is named as in the game's atlases.
local UI = Shy.UI
if not (UI and UI.PieceDress) then return end

local LOOK = "retail"
-- Text colors. head: a quest's name. line: an objective. lit, failedLit: under the mouse.
local INK = { gold = { 1, 0.82, 0 }, head = { 191 / 255, 156 / 255, 0 }, line = { 0.8, 0.8, 0.8 }, lit = { 1, 1, 1 },
	done = { 0.6, 0.6, 0.6 }, failed = { 204 / 255, 25 / 255, 25 / 255 }, failedLit = { 1, 32 / 255, 32 / 255 } }
local HEAD_FONT, LINE_FONT = "ObjectiveTrackerFont14", "ObjectiveTrackerFont12"

-- The header of the game's objective tracker, for every piece with a header.
-- x: where its words start. right: the room its fold button takes.
local Q = "ui-questtrackerbutton-"
local HEAD = { tall = 32, x = 7, right = 21,
	words = { font = HEAD_FONT, color = INK.gold },
	fold = { w = 18, h = 19, x = -1, light = Q .. "red-highlight",
		open = { up = Q .. "collapse-all", down = Q .. "collapse-all-pressed" },
		shut = { up = Q .. "expand-all", down = Q .. "expand-all-pressed" } } }
UI.PieceDress(LOOK, "header", { head = HEAD })
for _, part in ipairs({ "deck", "drawer", "meter" }) do UI.PieceDress(LOOK, part, { head = HEAD }) end

-- The quest tracker. The classic look has the same fields.
--   title         a global string for the header, where the tracker has no title
--   top, foot     from the tracker's top to the first section, and the room under the last one
--   section       a section's header. artW, artH: its art, centered on it. under: the gap to the first quest.
--                 over: the gap above the section
--   quest         x: indent. apart: the gap above a quest. words: its name. mark: its icon, placed by its top right
--                 from the name's top left
--   line          an objective. apart: the gap above it. dash, ready: global strings. dashY: how far the dash is
--                 raised. counted: "3/15 Lost Book" in text, with no progress bar
--   item          the quest item's button at the quest's right. gap: between it and the name. frameSize: its frame
--   words         all other text
-- Optional, and not in Retail:
--   quiet         hide the tracker while it has no quests
--   section.rule  the color and alpha of a line from the zone's name to its count
--   quest.asGame  write names as this client does: "[31] Songblade Search (Dungeon)", in difficulty colors if you have
--                 them on
--   line.tick     show `check` on finished lines, centered this far in from the quest's name
--   line.readyInk the color of the line that says who takes a finished quest. Otherwise it's `done`
--   item.under    lines this far below the quest's top use the whole width, because they pass under the item button
-- Used only by the guided tracker, which lists stops:
--   type, inks    fonts by role, and colors that replace the theme's (UI.PieceDress)
--   stop          a quest name's row: its height, and what each wrapped line adds
--   check         the tick on a finished objective
local TRACKER = UI.PieceDress(LOOK, "tracker", {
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

-- Chat (ShyChat). This client's chat art is already the modern game's, so only the tabs we make need sizes.
--   ink, words   a tab's name. Whispers keep the whisper color
--   tab          out: how far its art goes past its ends. sides: its width without the name. gap: between tabs.
--                start: where the first docked tab starts. tell: where a whisper's name starts, after its icon
--   column       the button column keeps its background
--   focus        a glow around the edit box while you type
--   idle         the edit box stays visible while you don't type, where there's room for it (chat style "im")
local CHAT = {
	ink = INK.gold, words = { font = "GameFontNormalSmall" },
	tab = { out = 2, sides = 20, gap = 1, start = 0, tell = 24 },
	column = true, focus = true,
}
UI.PieceDress(LOOK, "chat", CHAT)
-- The Forever look has these too.
UI.GAME_DRESS = { HEAD = HEAD, CHAT = CHAT, TRACKER = TRACKER }

-- The experience and reputation bar. Sizes are for a bar `tall` units high and scale with it.
--   bare     no housing around it
--   frame    left, right, top: how far its art goes past the bar. capL, capR: its ends, which aren't stretched. run:
--            the part of the art (from, to) stretched between them. ticks: the number of marks, evenly spaced, each
--            cut from `tick` of the art. least: the smallest gap between marks; a shorter bar has half as many
--   ground   the background. cap: its ends
--   fill     xp; rested, used when GetRestState() is `rest`; rep: by reputation standing, 1 (hated) to 8 (exalted)
--   coming   the experience rest will add, up to the rested mark
--   pip      the rested mark. y: above the bar's middle. Hidden when rest reaches less than `least` or more than `most`
--            of the bar
local X = "ui-hud-experiencebar-"
local REP = X .. "fill-reputation-faction-"
UI.PieceDress(LOOK, "xp", {
	tall = 11, bare = true,
	frame = { art = X .. "frame", tall = 17, left = 1, right = 5, top = 1, capL = 12, capR = 16, run = { 20, 50 },
		ticks = 9, tick = { 55, 59 }, least = 30 },
	ground = { art = X .. "background", cap = 5 },
	fill = { capL = 358, capR = 18, xp = X .. "fill-experience", rested = X .. "fill-rested", rest = 1,
		rep = { REP .. "red", REP .. "red", REP .. "orange", REP .. "yellow", REP .. "green", REP .. "green",
			REP .. "green", REP .. "green" } },
	coming = { art = X .. "fill-prediction" },
	pip = { art = X .. "frame-pip", w = 10, h = 14, y = 2, least = 0.01, most = 0.99 },
	words = { font = "TextStatusBarText" },
})
