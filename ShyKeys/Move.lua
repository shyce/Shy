-- ShyKeys: How you move: the hand's place on the keyboard
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local HOT = ns.HOT

---------------------------------------------------------------------------
-- How you move: the hand's place on the keyboard
---------------------------------------------------------------------------

-- Two ways to move, and so two places the hand rests. WASD is the game's own: W forward, S back, the ring finger
-- on A, the middle on W and S, the index on D. ASDF: S forward, F back, the hand a key further right, pinky on A,
-- ring on S (forward), middle on D, index on F (back). Each names its four moving keys (no job stands on one)
-- and the keys under the hand with nothing held, easiest first (while one's own job isn't learned yet, a job you
-- can press that stands behind Shift or a reach comes up to it). With ASDF the ring finger holds S to run, so W
-- over it comes after the keys the middle, index and pinky reach while running. The second side button of the
-- mouse is none of them: a short hand can't reach it in a hurry, so nothing stands in there, and only what is
-- never hurried has it for a key. Nor is the number row: it stands apart from the hand, for what is slow.
Keys.SCHEMES = {
	wasd = { name = "WASD", forward = "W", back = "S", left = "A", right = "D", move = { W = true, A = true, S = true, D = true },
		prime = { "E", "Q", "R", "F", "BUTTON4", "T", "G", "C", "V", "X", "Z", "B" } },
	asdf = { name = "ASDF", forward = "S", back = "F", left = "A", right = "D", move = { A = true, S = true, D = true, F = true },
		prime = { "E", "R", "Q", "G", "BUTTON4", "T", "W", "V", "C", "X", "Z", "B" } },
}

-- The keyboard as the bars draw it: each key's own button, the bars a picture of the board (the main bar Q W E R
-- T, Mouse 4 and 5, then Shift + Q W E R T; the bottom left A S D F G, Shift + Mouse 4 and 5, Shift + A S D F G;
-- the bottom right Z X C V B, two with no key, Shift + Z X C V B). Those three bars are the hand's; the number
-- row stands apart, on the two side bars (the flyouts): 1 2 3 4 5 6 7 8 9 0 - = on the left one, and the same
-- with Shift on the right one, each read as a keyboard is whatever shape its bar has: the first key at the top
-- left, then across, then down (Button; here as on a bar of one line). A key that presses nothing is bound to
-- its own button there when a job needs it (and let go again when it is put back); a moving key never is.
local GRID, ROW = {}, {}     -- (ROW: a key of the number row -> its flyout's bar and its place in reading order)
do
	local n = 0
	for key in HOT.rows[1]:gmatch(".") do
		n = n + 1
		GRID[key], GRID["SHIFT-" .. key] = HOT.plain .. n, HOT.bar .. n
		ROW[key], ROW["SHIFT-" .. key] = { HOT.plain, n }, { HOT.bar, n }
	end
end

-- A flyout's buttons in the order they are read: the top left first, then across, then down. A bar says how it is
-- laid (Shy.Bars' Grid: across or upright, its lines, the buttons it shows, and which way it fills). Across, it
-- fills a row at a time; upright, a column at a time (its lines are then columns). `right`: a line fills to the
-- right, else to the left; `up`: lines stack upward (a column fills upward), else downward. Left out, they are the
-- game's own way: across fills right and stacks up, upright fills down with columns to the right. Buttons the
-- bar doesn't show come after, in their own order.  -> { id = the shape, [n] = the bar's nth button as read };
-- one table a shape
--   Keys.Laid(across, lines, shown, right, up)   a shape by how a bar is laid
--   Keys.Shape(bar)                              a flyout's shape now ("MULTIACTIONBAR4BUTTON": the left one's)
HOT.shapes = {}
local function Laid(across, lines, shown, right, up)
	if right == nil then right = true end
	if up == nil then up = across end
	local id = (across and "a" or "u") .. (right and "r" or "l") .. (up and "u" or "d") .. lines .. "/" .. shown
	local at = HOT.shapes[id]
	if at then return at end
	local stride = math.floor((shown + lines - 1) / lines)
	local columns, rows = across and stride or lines, across and lines or stride
	at = { id = id }
	local taken, n = {}, 0
	for row = 1, rows do
		for column = 1, columns do
			-- (Which line it is in the order the bar fills, and its place along that line.)
			local line, place
			if across then
				line = up and rows - row or row - 1
				place = right and column - 1 or columns - column
			else
				line = right and column - 1 or columns - column
				place = up and rows - row or row - 1
			end
			local button = line * stride + place + 1
			if button <= shown then
				n = n + 1
				at[n], taken[button] = button, true
			end
		end
	end
	for button = 1, NUM_ACTIONBAR_BUTTONS do
		if not taken[button] then
			n = n + 1
			at[n] = button
		end
	end
	HOT.shapes[id] = at
	return at
end
local function Shape(command)
	local bar = Shy.Bars.ByCommand(command .. 1)
	if not (bar and bar.frame) then return Laid(false, 1, NUM_ACTIONBAR_BUTTONS) end
	local across, lines, shown, right, up = bar:Grid()
	return Laid(across, lines, shown and math.min(NUM_ACTIONBAR_BUTTONS, shown) or NUM_ACTIONBAR_BUTTONS, right, up)
end
Keys.Shape, Keys.Laid = Shape, Laid

-- Whether a flyout's bar is switched on ("MULTIACTIONBAR3BUTTON": the right one's).
function Keys.FlyoutOn(command)
	local bar = Shy.Bars.ByCommand(command .. 1)
	return bar == nil or Shy.Bars.On(bar.id)
end

-- A key's own button: the grid's; a key of the number row's by its flyout's shape.
local function Button(key)
	local row = ROW[key]
	if not row then return GRID[key] end
	return row[1] .. Shape(row[1])[row[2]]
end
for i, key in ipairs({ "Q", "W", "E", "R", "T", "BUTTON4", "BUTTON5", "SHIFT-Q", "SHIFT-W", "SHIFT-E", "SHIFT-R", "SHIFT-T" }) do
	GRID[key] = "ACTIONBUTTON" .. i
end
for i, key in ipairs({ "A", "S", "D", "F", "G", "SHIFT-BUTTON4", "SHIFT-BUTTON5", "SHIFT-A", "SHIFT-S", "SHIFT-D", "SHIFT-F", "SHIFT-G" }) do
	GRID[key] = "MULTIACTIONBAR1BUTTON" .. i
end
for i, key in ipairs({ "Z", "X", "C", "V", "B", "", "", "SHIFT-Z", "SHIFT-X", "SHIFT-C", "SHIFT-V", "SHIFT-B" }) do
	if key ~= "" then GRID[key] = "MULTIACTIONBAR2BUTTON" .. i end
end
Keys.GRID = GRID

-- How you move: as picked (the core's keysMove), else as your keys say (S moving you forward is ASDF). Always a
-- keyboard's way: the gamepad is a surface of its own beside the keyboard, never how you move on it.
-- (Asked often: the keys are walked as they are handed over, with nothing made for them.)
local function HasS(...)
	for i = 1, select("#", ...) do
		if select(i, ...) == "S" then return true end
	end
	return false
end
function Keys.Scheme()
	local picked = DB() and DB().keysMove
	if Keys.SCHEMES[picked] and not Keys.SCHEMES[picked].pad then return picked end
	if HasS(GetBindingKey("MOVEFORWARD")) then return "asdf" end
	return "wasd"
end

---------------------------------------------------------------------------
-- The gamepad: its buttons as spots
---------------------------------------------------------------------------

-- A spot names a gamepad bar's button by where it is, not by its letter (one word for every pad):
-- "[page:][LT+|RT+|LTRT+]button", button one of DLEFT DUP DRIGHT DDOWN FLEFT FTOP FRIGHT FBOTTOM. Page 1 is left
-- out ("RT+FBOTTOM", "DDOWN", "2:LT+DUP"). The plain face four are the game's own (Interact, Inspect, Back, Jump):
-- no job stands there. Page 3 is never laid: it is yours.
--   Keys.PAD.Parse(spot) -> page, layer, button (UI.PadStorage's numbers), or nil
--   Keys.PAD.Spot(page, layer, button) -> the spot, or nil for one no job may have
--   Keys.PAD.Sibling(spot) -> a trigger's d-pad spot: the same trigger's face button that points the same way
--   Keys.PAD.spots: every spot a job may have, on the three pages -> true
--   Keys.IsPad(key)  whether a key is one of those spots
--   Keys.PadOf(key, from)  a keyboard key's spot (below)
local PAD = {
	LAYERS = { "", "LT+", "RT+", "LTRT+" },
	BUTTONS = { "DLEFT", "DUP", "DRIGHT", "DDOWN", "FLEFT", "FTOP", "FRIGHT", "FBOTTOM" },
	PAGES = 3, LAID = 2,     -- the pages there are; the last a layout writes (page 3 is the player's)
	FACE = 5,                -- the first face button
	spots = {}, parsed = {},
}
local LAYER, BUTTON = {}, {}
for i, word in ipairs(PAD.LAYERS) do LAYER[word] = i end
for i, word in ipairs(PAD.BUTTONS) do BUTTON[word] = i end
function PAD.Spot(page, layer, button)
	if not (PAD.LAYERS[layer] and PAD.BUTTONS[button]) or page < 1 or page > PAD.PAGES then return nil end
	if layer == 1 and button >= PAD.FACE then return nil end
	return (page == 1 and "" or (page .. ":")) .. PAD.LAYERS[layer] .. PAD.BUTTONS[button]
end
for page = 1, PAD.PAGES do
	for layer = 1, #PAD.LAYERS do
		for button = 1, #PAD.BUTTONS do
			local spot = PAD.Spot(page, layer, button)
			if spot then
				PAD.spots[spot] = true
				PAD.parsed[spot] = { page, layer, button }
			end
		end
	end
end
function PAD.Parse(spot)
	local at = PAD.parsed[spot]
	if at then return at[1], at[2], at[3] end
end
-- (d-pad left, up, right, down -> face left, top, right, bottom)
function PAD.Sibling(spot)
	local page, layer, button = PAD.Parse(spot)
	if not page or layer == 1 or button >= PAD.FACE then return nil end
	return PAD.Spot(page, layer, button + PAD.FACE - 1)
end
function PAD.Paged(spot, page)
	local _, layer, button = PAD.Parse(spot)
	return layer and PAD.Spot(page, layer, button)
end
Keys.PAD = PAD

function Keys.IsPad(key)
	return key ~= nil and PAD.spots[key] == true
end

-- The gamepad as a way to press the keys: the four the game keeps are none of a job's; the easy spots are the three
-- face layers, a trigger held (your left thumb stays on the stick while the right presses), bottom, left, right, top.
Keys.SCHEMES.pad = { name = "Gamepad", pad = true,
	move = { FLEFT = true, FTOP = true, FRIGHT = true, FBOTTOM = true },
	prime = { "RT+FBOTTOM", "RT+FLEFT", "RT+FRIGHT", "RT+FTOP", "LT+FBOTTOM", "LT+FLEFT", "LT+FRIGHT", "LT+FTOP",
		"LTRT+FBOTTOM", "LTRT+FLEFT", "LTRT+FRIGHT", "LTRT+FTOP" } }

-- A job with no spot of its own takes its keyboard key's (the WASD key; from = "asdf": a job with only an ASDF key).
-- A plain key is a face button, the easy keys in order; Shift is the d-pad beside it, the same trigger, the same way.
-- What is never hurried has the plain d-pad. The number row is page 2, in the same order, Shift its d-pad. The
-- mount's Shift + 3 has page 1's d-pad left (a page flip on every mount costs most); Shift + W takes its place on
-- page 2. Every key of the grid and the number row has a spot of its own, none shared.
local FROM = { wasd = {}, asdf = {} }
do
	local prime = Keys.SCHEMES.pad.prime
	for from, map in pairs(FROM) do
		for i, key in ipairs(Keys.SCHEMES[from].prime) do
			map[key] = prime[i]
			-- (Shift + a key of the grid: its spot's d-pad beside it; the face button with the same way)
			local face = prime[i]
			local page, layer, button = PAD.Parse(face)
			map["SHIFT-" .. key] = PAD.Spot(page, layer, button - PAD.FACE + 1)
		end
	end
	local map = FROM.wasd
	map.BUTTON5, map["SHIFT-BUTTON5"], map["SHIFT-D"] = "DDOWN", "DUP", "DRIGHT"
	for i, key in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }) do
		map[key] = PAD.Paged(prime[i], 2)
		map["SHIFT-" .. key] = PAD.Paged(map["SHIFT-" .. Keys.SCHEMES.wasd.prime[i]], 2)
	end
	map["SHIFT-W"], map["SHIFT-3"] = map["SHIFT-3"], "DLEFT"
	map["SHIFT-A"], map["SHIFT-S"] = "2:DLEFT", "2:DDOWN"
	-- (ASDF's own keys first; the rest as WASD has them)
	setmetatable(FROM.asdf, { __index = map })
end
PAD.FROM = FROM
function Keys.PadOf(key, from)
	if not key then return nil end
	return FROM[from or "wasd"][key]
end

local function Scheme() return Keys.SCHEMES[Keys.Scheme()] end

-- Whether a key is one you move with.
function Keys.Moving(key)
	return Scheme().move[key] == true
end

-- What the files after this one use.
ns.Button, ns.GRID, ns.Scheme, ns.Shape = Button, GRID, Scheme, Shape
ns.Laid, ns.ROW = Laid, ROW
