-- How headers, the quest tracker, chat and the experience bar are drawn in the Classic look (UI.PieceDress in
-- UI/LookParts.lua). The fields are explained in RetailPieces.lua; only the ones it doesn't have are explained here.
local UI = Shy.UI
if not (UI and UI.PieceDress) then return end

local LOOK = "vanilla"   -- the Classic look's key
local INK = { gold = { 1, 0.82, 0 }, head = { 0.75, 0.61, 0 }, line = { 0.8, 0.8, 0.8 }, lit = { 1, 1, 1 },
	done = { 1, 1, 1 }, failed = { 1, 0.1, 0.1 }, failedLit = { 1, 0.3, 0.3 } }
local HEAD_FONT, LINE_FONT = "GameFontNormal", "GameFontHighlight"

-- The plus and minus button of the classic quest log.
local function Fold(size, x)
	return { w = size, h = size, x = x, light = "classic plus lit",
		open = { up = "classic minus", down = "classic minus down" },
		shut = { up = "classic plus", down = "classic plus down" } }
end

-- The classic game has no such headers, so this is a plain one: a name in gold and a fold button.
local HEAD = { tall = 24, x = 7, right = 21, words = { font = HEAD_FONT, color = INK.gold }, fold = Fold(16, -3) }
UI.PieceDress(LOOK, "header", { head = HEAD })
for _, part in ipairs({ "deck", "drawer", "meter" }) do UI.PieceDress(LOOK, part, { head = HEAD }) end

-- The quest tracker, like the classic quest watch list. That list has no zone names; `section` is ours, and its art is
-- empty ("classic air").
UI.PieceDress(LOOK, "tracker", {
	width = 260,
	head = HEAD,
	top = 28, foot = 8,
	section = { tall = 18, x = 7, under = 4, over = 8,
		art = "classic air", artW = 1, artH = 1, wide = 1,
		words = { font = HEAD_FONT, color = INK.gold }, fold = Fold(16, -3) },
	quest = { x = 20, apart = 4, tall = 13,
		words = { font = LINE_FONT, color = INK.head }, lit = INK.gold,
		mark = { size = 16, x = -3, y = 2 } },
	line = { apart = 0, tall = 13, dash = "QUEST_DASH", dashY = 0, ready = "QUEST_WATCH_QUEST_READY",
		words = { font = LINE_FONT, color = INK.line }, lit = INK.lit, done = INK.done,
		failed = INK.failed, failedLit = INK.failedLit, counted = true },
	type = { all = { font = LINE_FONT, own = true },
		head = { font = HEAD_FONT, own = true, inks = { text = INK.gold } },
		stop = { font = LINE_FONT, own = true, inks = { text = INK.gold } },
		quest = { font = LINE_FONT, inks = { dim = INK.head } },
		section = { font = HEAD_FONT, inks = { dim = INK.gold, hot = INK.gold } } },
	inks = { text = INK.line, dim = INK.line, hot = INK.lit, head = INK.gold, alert = INK.gold, bad = INK.failed,
		accent = INK.gold },
	stop = { cap = 15, wrap = 13 },
	check = { art = "classic tick", size = 14 },
	item = { size = 26, gap = 2, frame = "classic item frame", frameSize = 45,
		light = "Interface\\Buttons\\ButtonHilight-Square" },
	words = { font = LINE_FONT, color = INK.line },
})

-- Chat (ShyChat). This client uses the same art files as the classic game, so only the differences are here.
--   scroll   tint this client's scroll bar, which the classic game doesn't have
--   bottom   the button that jumps to the newest line. art: { up, down, highlight, disabled }. flash: shown over it
--            when there are new lines. x, y: its offset from this client's button, at the bottom right
local CHAT, BUTTONS = "Interface\\ChatFrame\\", "Interface\\Buttons\\"
UI.PieceDress(LOOK, "chat", {
	ink = INK.gold, words = { font = "GameFontNormalSmall" },
	tab = { out = 0, sides = 32, gap = 0, start = 2, tell = 26 },
	column = false, focus = false, scroll = true,
	bottom = { w = 24, h = 24, x = 2, y = 0, flash = CHAT .. "UI-ChatIcon-BlinkHilight",
		art = { CHAT .. "UI-ChatIcon-ScrollEnd-Up", CHAT .. "UI-ChatIcon-ScrollEnd-Down",
			BUTTONS .. "UI-Common-MouseHilight", CHAT .. "UI-ChatIcon-ScrollEnd-Disabled" } },
})

-- The experience and reputation bar: a stone frame with 19 pillars as marks and a cap at each end.
--   lap          two stacked bars overlap by this much, so they share a rail
--   frame.caps   art, foot: a cap's top half and its bottom half. x: its middle, in from the end. y: how far it goes
--                over the frame
--   fill.colors  the fill art is grey here: its color for experience, rested, and by reputation standing (1 to 8)
--   coming       in the fill's color, at this alpha
local FILL = "classic xp fill"
local RED, GREEN = { 0.8, 0.302, 0.22 }, { 0, 0.6, 0.102 }
local XP = {
	tall = 13, bare = true, lap = 3,
	frame = { art = "classic xp frame", tall = 13, left = 0, right = 0, top = 0, capL = 6, capR = 6, run = { 10, 46 },
		ticks = 19, tick = { 47, 54 }, least = 34,
		caps = { art = "classic xp cap", foot = "classic xp cap foot", w = 9, h = 9, x = 1, y = 3 } },
	ground = { art = FILL, cap = 4, color = { 0, 0, 0, 0.5 } },
	fill = { capL = 4, capR = 4, xp = FILL, rested = FILL, rest = 1,
		rep = { FILL, FILL, FILL, FILL, FILL, FILL, FILL, FILL },
		colors = { xp = { 0.58, 0, 0.55 }, rested = { 0, 0.39, 0.88 },
			rep = { RED, RED, { 0.749, 0.271, 0 }, { 0.902, 0.702, 0 }, GREEN, GREEN, GREEN, GREEN } } },
	coming = { art = FILL, alpha = 0.15 },
	pip = { art = "classic xp mark", w = 32, h = 32, y = 0, least = 0.01, most = 0.99 },
	words = { font = "TextStatusBarText" },
}
UI.PieceDress(LOOK, "xp", XP)

-- The same bar inside the classic main bar (Slab.lua), thinner.
--   last    the frame's right end, which is in another file
--   bands   also show the experience the quests in your log will give
UI.PieceDress(LOOK, "xp rail", {
	tall = 10, bare = true, bands = true,
	frame = { art = "classic rail", last = "classic rail end", tall = 10, left = 0, right = 0, top = 0, capL = 6, capR = 6,
		run = { 10, 46 }, ticks = 19, tick = { 53, 56 }, least = 34 },
	ground = XP.ground, fill = XP.fill, coming = { art = FILL, alpha = 0.6 }, pip = XP.pip, words = XP.words,
})
