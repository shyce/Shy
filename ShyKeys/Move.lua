-- The two ways to move (WASD and ASDF), which action button belongs to which key, and the gamepad's buttons.

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local DB = ns.DB
local HOT = ns.HOT

---------------------------------------------------------------------------
-- WASD and ASDF
---------------------------------------------------------------------------

-- ASDF moves forward with S and back with F, one key to the right of WASD.
--   move    the moving keys, which never get an ability
--   prime   the keys you can reach without moving your hand, easiest first. While a prime key's ability isn't
--           learned yet, an ability from a harder key uses it.
-- With ASDF your ring finger holds S, so W comes late in its list. Mouse 5 and the number row aren't in either
-- list because they're slow to reach.
Keys.SCHEMES = {
	wasd = { name = "WASD", forward = "W", back = "S", left = "A", right = "D", move = { W = true, A = true, S = true, D = true },
		prime = { "E", "Q", "R", "F", "BUTTON4", "T", "G", "C", "V", "X", "Z", "B" } },
	asdf = { name = "ASDF", forward = "S", back = "F", left = "A", right = "D", move = { A = true, S = true, D = true, F = true },
		prime = { "E", "R", "Q", "G", "BUTTON4", "T", "W", "V", "C", "X", "Z", "B" } },
}

---------------------------------------------------------------------------
-- Each key's action button
---------------------------------------------------------------------------

-- The bars are arranged like the keyboard:
--   main bar       Q W E R T, Mouse 4 and 5, Shift + Q W E R T
--   bottom left    A S D F G, Shift + Mouse 4 and 5, Shift + A S D F G
--   bottom right   Z X C V B, two buttons with no key, Shift + Z X C V B
--   flyouts        the number row on the left side bar, Shift + the number row on the right one
-- GRID: key -> its button's binding command. For the number row this assumes a bar in one line. Use Button(key),
-- which handles any shape.
-- ROW: number row key -> { its flyout's bar, its place on it }
local GRID, ROW = {}, {}
do
	local n = 0
	for key in HOT.rows[1]:gmatch(".") do
		n = n + 1
		GRID[key], GRID["SHIFT-" .. key] = HOT.plain .. n, HOT.bar .. n
		ROW[key], ROW["SHIFT-" .. key] = { HOT.plain, n }, { HOT.bar, n }
	end
end

-- The order you'd read a bar's buttons in: left to right, then top to bottom. Buttons the bar hides come last.
-- Returns { id = the shape, [place] = button number }, the same table each time for one shape.
--   across   true: the bar fills a row at a time. false: a column at a time.
--   lines    how many rows, or columns if it isn't across
--   shown    how many buttons the bar shows
--   right    it fills to the right (the default)
--   up       it fills upward (the default if across)
HOT.shapes = {}   -- by id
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
			-- Both count from 0 in the order the bar fills.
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

-- The shape a flyout has now. command: its binding command with no number, such as "MULTIACTIONBAR4BUTTON".
local function Shape(command)
	local bar = Shy.Bars.ByCommand(command .. 1)
	if not (bar and bar.frame) then return Laid(false, 1, NUM_ACTIONBAR_BUTTONS) end
	local across, lines, shown, right, up = bar:Grid()
	return Laid(across, lines, shown and math.min(NUM_ACTIONBAR_BUTTONS, shown) or NUM_ACTIONBAR_BUTTONS, right, up)
end
Keys.Shape, Keys.Laid = Shape, Laid

function Keys.FlyoutOn(command)
	local bar = Shy.Bars.ByCommand(command .. 1)
	return bar == nil or Shy.Bars.On(bar.id)
end

-- The binding command of a key's button. nil for a key with none.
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

-- Takes the keys as arguments because Keys.Scheme runs often and mustn't build a table.
local function HasS(...)
	for i = 1, select("#", ...) do
		if select(i, ...) == "S" then return true end
	end
	return false
end

-- "wasd" or "asdf": the way you picked, or else what your forward key says. Never "pad".
function Keys.Scheme()
	local picked = DB() and DB().keysMove
	if Keys.SCHEMES[picked] and not Keys.SCHEMES[picked].pad then return picked end
	if HasS(GetBindingKey("MOVEFORWARD")) then return "asdf" end
	return "wasd"
end

---------------------------------------------------------------------------
-- The gamepad's buttons
---------------------------------------------------------------------------

-- A spot names a gamepad button by its position, so it fits any gamepad: "[page:][LT+|RT+|LTRT+]button", such as
-- "RT+FBOTTOM" or "2:LT+DUP". D is the d-pad and F the face buttons. Page 1 isn't written.
-- With no trigger held the game uses the four face buttons itself, so they have no spot.
-- Page 3 belongs to the player. Nothing is ever put there.
--   Keys.PAD.Parse(spot)                 page, layer, button (the numbers UI.PadStorage uses), or nil
--   Keys.PAD.Spot(page, layer, button)   the spot, or nil if there's none
--   Keys.PAD.Sibling(spot)               for a trigger and d-pad spot, the face button in the same direction
--   Keys.PAD.Paged(spot, page)           the same button on another page
--   Keys.PAD.spots                       every spot -> true
--   Keys.IsPad(key)                      whether a key is a spot
--   Keys.PadOf(key, from)                the spot for a keyboard key
local PAD = {
	LAYERS = { "", "LT+", "RT+", "LTRT+" },
	BUTTONS = { "DLEFT", "DUP", "DRIGHT", "DDOWN", "FLEFT", "FTOP", "FRIGHT", "FBOTTOM" },
	PAGES = 3, LAID = 2,     -- how many pages there are, and the last one that gets abilities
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
-- The face buttons follow the d-pad in BUTTONS, in the same order of directions.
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

-- The easiest spots are a trigger and a face button, because your left thumb can stay on the stick.
Keys.SCHEMES.pad = { name = "Gamepad", pad = true,
	move = { FLEFT = true, FTOP = true, FRIGHT = true, FBOTTOM = true },
	prime = { "RT+FBOTTOM", "RT+FLEFT", "RT+FRIGHT", "RT+FTOP", "LT+FBOTTOM", "LT+FLEFT", "LT+FRIGHT", "LT+FTOP",
		"LTRT+FBOTTOM", "LTRT+FLEFT", "LTRT+FRIGHT", "LTRT+FTOP" } }

-- The spot for each keyboard key, used by abilities that don't name one. No two keys share a spot.
--   prime keys           a trigger and a face button, in the same order
--   Shift + a prime key  the same trigger and the d-pad, in the same direction
--   number row           page 2, in the same order, with Shift on its d-pad
--   d-pad, no trigger    what you do between fights: Mount left, Eat up, Drink right, the same for every class. No key
--                        has d-pad down: the class says what goes there (Keys.Pages).
-- The mount's Shift + 3 trades places with Shift + W, and food and water (Shift + Z and X) with Shift + Mouse 5 and
-- Shift + D, so none of them takes a page change. Mouse 5 has the rarest abilities, so it's on page 2.
-- Keys.Pages then brings what a class can't do without from page 2 to page 1.
local FROM = { wasd = {}, asdf = {} }
do
	local prime = Keys.SCHEMES.pad.prime
	for from, map in pairs(FROM) do
		for i, key in ipairs(Keys.SCHEMES[from].prime) do
			map[key] = prime[i]
			local face = prime[i]
			local page, layer, button = PAD.Parse(face)
			map["SHIFT-" .. key] = PAD.Spot(page, layer, button - PAD.FACE + 1)
		end
	end
	local map = FROM.wasd
	map.BUTTON5, map["SHIFT-BUTTON5"], map["SHIFT-D"] = "2:DUP", map["SHIFT-Z"], map["SHIFT-X"]
	for i, key in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }) do
		map[key] = PAD.Paged(prime[i], 2)
		map["SHIFT-" .. key] = PAD.Paged(map["SHIFT-" .. Keys.SCHEMES.wasd.prime[i]], 2)
	end
	-- After the number row, which reads where Shift + Z and X were.
	for _, each in pairs(FROM) do each["SHIFT-Z"], each["SHIFT-X"] = "DUP", "DRIGHT" end
	map["SHIFT-W"], map["SHIFT-3"] = map["SHIFT-3"], "DLEFT"
	map["SHIFT-A"], map["SHIFT-S"] = "2:DLEFT", "2:DDOWN"
	-- Keys that aren't in ASDF's prime list use the same spots as WASD.
	setmetatable(FROM.asdf, { __index = map })
end
PAD.FROM = FROM

-- from: "asdf" for an ability that only has an ASDF key.
function Keys.PadOf(key, from)
	if not key then return nil end
	return FROM[from or "wasd"][key]
end

local function Scheme() return Keys.SCHEMES[Keys.Scheme()] end

function Keys.Moving(key)
	return Scheme().move[key] == true
end

-- For the files after this one.
ns.Button, ns.GRID, ns.Scheme, ns.Shape = Button, GRID, Scheme, Shape
ns.Laid, ns.ROW = Laid, ROW
