-- How headers and chat are drawn in the Forever look (UI.PieceDress in UI/LookParts.lua). This client's objective
-- tracker header and chat tabs have the sizes of Retail's (Looks/RetailPieces.lua), but other art under the same names.
local UI = Shy.UI
local GAME = UI and UI.GAME_DRESS
if not GAME then return end

local LOOK = "forever"
local HEAD, CHAT = GAME.HEAD, GAME.CHAT
for _, part in ipairs({ "header", "deck", "drawer" }) do UI.PieceDress(LOOK, part, { head = HEAD }) end

-- The damage meter's header: its words, and its button 3 in from the right (DamageMeterSessionWindow.xml).
local fold = setmetatable({ x = -3 }, { __index = HEAD.fold })
UI.PieceDress(LOOK, "meter", { head = { tall = HEAD.tall, x = HEAD.x, right = HEAD.right + 2,
	words = { font = "GameFontNormalMed1", color = HEAD.words.color }, fold = fold } })

-- The quest tracker. The game has an "All Objectives" header with a "Quests" header under it. Ours has only "Quests",
-- and a line for each zone, which the game doesn't show. Everything else has the game's sizes, fonts and colors.
do
	local T = GAME.TRACKER
	local function From(base, own) return setmetatable(own, { __index = base }) end
	local HEADER, FOLD = T.section, T.section.fold
	UI.PieceDress(LOOK, "tracker", From(T, {
		head = { tall = HEADER.tall, x = HEADER.x, right = 21, words = HEADER.words, fold = FOLD },
		title = "TRACKER_HEADER_QUESTS",
		top = 32, quiet = true,
		section = { tall = 16, x = HEADER.x, under = 7, over = 10,
			words = { font = T.line.words.font, color = { 1, 0.82, 0 } }, rule = { 0.72, 0.52, 0.27, 0.6 },
			fold = From(FOLD, { w = 12, h = 12, x = -1 }) },
		quest = From(T.quest, { asGame = true, apart = 9 }),
		line = From(T.line, { tick = -2, ready = false, readyInk = { 0.6, 0.92, 0.5 } }),
		item = From(T.item, { under = 34 }),
	}))
end

UI.PieceDress(LOOK, "chat", { ink = CHAT.ink, words = CHAT.words, tab = CHAT.tab, column = CHAT.column, focus = CHAT.focus,
	idle = true })
