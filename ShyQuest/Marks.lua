-- Quest marks: the icons on the card, the maps, nameplates and hovers. ns.CreateMark makes one.
--
--   kind      what the mark is for: "pickup", "turnin", "goal" (an objective), an errand's sign (SIGN), "guide",
--             "step" or "zone" (both a pin with a number), "fly", "found"
--   tone      for a "goal", what you do there: kill, loot, gather... (KIND). It picks the picture and the color
--   lit       the stop you're on, or the one you hover or clicked. It gets a glow
--   painted   nearly every mark is a painted picture (PAINT). The older look, a white emblem from Marks.blp on a
--             dark plate, is only left for the fold arrows
--
-- The colors are fixed and don't follow the accent. A yellow accent would look like a quest giver, and a brown one
-- would be hard to see on the map. Only plain white marks use the accent, when lit.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors
local D, L = ns.Data, ns.Log

local MARK = {
	gold = C.alert, onGold = C.onAlert,
	gem = Shy.Theme.SIGN.sky,          -- an objective we don't know the kind of
	route = Shy.Theme.MARK.white,      -- a place on the route with nothing special about it
	slate = Shy.Theme.MARK.slate,      -- a route place's pin
	steel = Shy.Theme.MARK.steel,      -- a dark plate's rim
	graphite = Shy.Theme.MARK.graphite,   -- a number or an emblem on a light plate
	-- For the tracker's buttons (Look.lua): the selected quest, and the one under the mouse.
	focus = { 0.52, 0.34, 0.96 },
	hover = { 0.80, 0.72, 1.00 },
}
ns.MARK = MARK
local EMPTY = {}
-- Tints are kept by color table, so repainting a mark creates nothing.
local lighterCache = setmetatable({}, { __mode = "k" })
local pressCache = setmetatable({}, { __mode = "k" })
local function Lighter(color, by)
	local row = lighterCache[color]
	if not row then
		row = {}
		lighterCache[color] = row
	end
	local tint = row[by]
	if not tint then
		tint = { color[1] + (1 - color[1]) * by, color[2] + (1 - color[2]) * by, color[3] + (1 - color[3]) * by }
		row[by] = tint
	end
	return tint
end
local function Pressed(color)
	local tint = pressCache[color]
	if not tint then
		tint = { color[1] * UI.PRESS, color[2] * UI.PRESS, color[3] * UI.PRESS }
		pressCache[color] = tint
	end
	return tint
end

-- What you do for an objective, and its color on marks and on the map's areas (Ground.lua). `word` is for the area's
-- hover. "find" is a search result, not an objective.
local KIND = {
	kill = { color = { 0.96, 0.28, 0.30 }, word = "Kill" },
	loot = { color = { 0.86, 0.46, 0.98 }, word = "Loot" },
	gather = { color = { 0.30, 0.90, 0.58 }, word = "Gather" },
	talk = { color = MARK.gold, word = "Talk" },
	buy = { color = { 1.00, 0.62, 0.30 }, word = "Buy" },
	go ={ color = MARK.gem, word = "Explore" },
	find = { color = MARK.route, word = "Find" },
	-- Your corpse (Death.lua), in the red the game uses for the word "Corpse".
	body = { color = { 1.00, 0.20, 0.20 }, word = "Body" },
	-- Its area on the map is where the escort ends (Escort.lua).
	escort = { color = { 0.74, 0.94, 0.32 }, word = "Escort" },
	-- ShyFarm's farm. It has a color no other kind uses, and loot's picture (BORROWS).
	farm = { color = { 0.12, 0.88, 0.80 }, word = "Farm" },
}
ns.KIND = KIND
Shy.Kinds = KIND      -- for the other addons
-- What you do at a place, from its `how` (GoalPlaces in Route.lua, and Ground.lua for "start", "go" and "find").
local HOW = { kill = "kill", drops = "loot", holds = "gather", use = "gather", gives = "talk", sells = "buy", auction = "buy",
	start = "talk", go = "go", find = "find", escort = "escort", farm = "farm" }
ns.HOW = HOW
-- The same, from the kind of a tie (Index.lua).
local TIED = { kill = "kill", drop = "loot", use = "gather", holds = "gather", sells = "buy" }

function ns.ToneColor(tone)
	return tone and KIND[tone] and KIND[tone].color or MARK.gem
end

-- Returns the name of a kind's picture.
local BORROWS = { farm = "loot" }   -- kinds that use another's picture
function ns.ToneSign(tone)
	return BORROWS[tone] or (KIND[tone] and tone) or "go"
end

-- What you do for one goal token (Data.lua). An item can come from several places, and the highest RANK wins. This
-- has to agree with GoalPlaces in Route.lua.
local RANK = { loot = 3, gather = 2, buy = 1, talk = 1 }
local function TokenKindBy(tokenKind, id)
	if tokenKind == "c" or tokenKind == "k" then return "kill" end
	if tokenKind == "o" then return "gather" end
	if tokenKind ~= "i" then return nil end
	local item = D.Item(id)
	if not item then return nil end
	if item.hands and ns.Route and ns.Route.Bought and ns.Route.Bought(item.id) then return "buy" end
	local kind = item.more and item.more[1] and "loot" or nil
	for _, source in ipairs(item.sources) do
		local each = source.kind == "v" and "buy" or "talk"
		if source.kind == "o" then
			each = "gather"
		elseif source.kind == "n" then
			local npc = D.Npc(source.id)
			if source.chance or not (npc and (npc.gives or npc.takes)) then each = "loot" end
		end
		if not kind or RANK[each] > RANK[kind] then kind = each end
	end
	return kind
end
local function TokenKind(token)
	return TokenKindBy(token.kind, token.id)
end

-- What you do for a quest. `objective` picks one, otherwise it's the first unfinished one. Nil if we don't know.
function ns.QuestKind(id, objective)
	local quest = D.Quest(id)
	local tokens
	if L.Has(id) then
		local goals = L.Goals(id) or EMPTY
		local goal = objective and goals[objective]
		if not goal then
			for _, each in ipairs(goals) do
				if not each.finished then
					goal = each
					break
				end
			end
		end
		tokens = goal and goal.tokens
	end
	for _, token in ipairs(tokens or (quest and quest.goals) or EMPTY) do
		local kind = TokenKind(token)
		if kind then return kind end
	end
	if D.Escort(id) then return "escort" end
	if quest and #quest.trigger > 0 then return "go" end
end

function ns.ItemKind(id)
	return TokenKindBy("i", id)
end

-- "aside" if you skipped every quest at a stop, "trivial" if they're all low level, or nil. MOOD has the colors.
function ns.StopMood(stop)
	if not stop or (stop.kind ~= "pickup" and stop.kind ~= "turnin") then return nil end
	local actions = stop.actions or EMPTY
	if #actions == 0 then return nil end
	local aside, low = true, true
	for _, action in ipairs(actions) do
		if not (ns.Route and ns.Route.Aside and ns.Route.Aside(action.id)) then aside = false end
		if not ((action.level or 0) > 0 and L.Trivial(action.level)) then low = false end
	end
	return aside and "aside" or low and "trivial" or nil
end

function ns.StopTone(stop)
	if stop.tone then return stop.tone end
	if stop.kind ~= "goal" then return nil end
	if stop.source then return HOW[stop.source.how] end
	local action = stop.actions and stop.actions[1]
	return action and action.id and ns.QuestKind(action.id, stop.objective) or nil
end

function ns.TieTone(tie)
	return TIED[tie.kind] or (tie.item and TokenKindBy("i", tie.item.id)) or ns.QuestKind(tie.id, tie.index)
end

-- For a guide line. In "complete 22,1" the 1 is the objective.
function ns.LineTone(line)
	if not line.id then return nil end
	if line.command == "collect" then return ns.ItemKind(line.id) end
	return ns.QuestKind(line.id, line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")))
end

-- Quests with several objectives give each a letter and a shade, so you can match the card's rows to the map. The
-- letters follow the quest log's order. Each kind's first shade is the kind's color. The others are picked to be
-- distinct from each other and from every other mark color.
local SHADES = {
	kill = { KIND.kill.color, { 0.78, 0.03, 0.25 }, { 0.82, 0.13, 0.01 }, { 0.87, 0.18, 0.32 } },
	loot = { KIND.loot.color, { 0.64, 0.18, 0.66 }, { 0.88, 0.71, 1.00 }, { 0.75, 0.32, 0.82 } },
	gather = { KIND.gather.color, { 0.00, 0.60, 0.35 }, { 0.59, 1.00, 0.82 }, { 0.25, 0.73, 0.36 } },
	talk = { KIND.talk.color, { 0.75, 0.52, 0.00 }, { 0.80, 0.68, 0.21 }, { 1.00, 0.91, 0.71 } },
	buy = { KIND.buy.color, { 0.66, 0.30, 0.04 }, { 1.00, 0.86, 0.72 }, { 0.80, 0.44, 0.10 } },
	go = { KIND.go.color, { 0.00, 0.54, 0.69 }, { 0.74, 0.91, 1.00 }, { 0.31, 0.64, 0.85 } },
	escort = { KIND.escort.color, { 0.38, 0.67, 0.01 }, { 0.91, 1.00, 0.78 }, { 0.67, 0.76, 0.06 } },
}
ns.SHADES = SHADES
local LETTERS = "ABCDEFGH"
local DONE_SHADE = { 0.45, 0.45, 0.47 }   -- a finished objective
ns.DONE_SHADE = DONE_SHADE

-- Returns { index, letter, kind, shade } for each objective, by its index. Nil if the quest has fewer than two. Callers
-- compare these tables with ==, so an unchanged quest gets the same ones back.
local identities = {}
-- Whether the same objectives still have a letter and the same kind.
local function SameIdentities(kept, id, goals)
	local letter = 0
	for index = 1, math.max(#goals, kept.count) do
		local goal, one = goals[index], kept[index]
		local lettered = goal ~= nil and goal.text ~= nil and goal.text ~= "" and letter < #LETTERS
		if lettered ~= (one ~= nil) then return false end
		if one then
			letter = letter + 1
			if one.kind ~= ns.QuestKind(id, index) then return false end
		end
	end
	return true
end
function ns.Objectives(id)
	local goals = id and L.Has(id) and L.Goals(id)
	if not goals then return nil end
	local shown = 0
	for _, goal in ipairs(goals) do
		if goal.text and goal.text ~= "" then shown = shown + 1 end
	end
	if shown < 2 then return nil end
	-- Buying an item at the auction house instead changes its kind. R.buys goes up then.
	local buys = ns.Route and ns.Route.buys
	local kept = identities[id]
	if kept and kept.stamp == L.stamp and kept.buys == buys then return kept end
	-- L.Goals refills the same table, so look at what's in it. The texts can arrive late after you log in.
	if kept and SameIdentities(kept, id, goals) then
		kept.stamp, kept.buys = L.stamp, buys
		return kept
	end
	kept = { stamp = L.stamp, buys = buys, count = #goals }
	local letter, rank = 0, {}
	for index, goal in ipairs(goals) do
		if goal.text and goal.text ~= "" and letter < #LETTERS then
			letter = letter + 1
			local kind = ns.QuestKind(id, index)
			local ladder = SHADES[kind] or SHADES.go
			rank[ladder] = (rank[ladder] or 0) + 1
			kept[index] = { index = index, letter = LETTERS:sub(letter, letter), kind = kind,
				shade = ladder[(rank[ladder] - 1) % #ladder + 1] }
		end
	end
	identities[id] = kept
	return kept
end

function ns.Objective(id, index)
	local all = index and ns.Objectives(id)
	return all and all[index] or nil
end

-- The same for a stop's mark. `kind` is what ns.StopMark returned for it.
function ns.StopLetter(stop, kind)
	if kind ~= "goal" or not stop.objective or stop.members then return nil end
	local action = stop.actions and stop.actions[1]
	return action and action.kind == "goal" and ns.Objective(action.id, stop.objective) or nil
end

-- The letter's disc. The letter is a hole in the disc, and a darker, larger disc behind it (the "case") shows
-- through. Letters.blp has 32 px cells, eight across: A to H on the first row, the case first on the second. Each
-- picture is 28 px wide, meant to be shown 14 units wide.
local LETTER_ART = ns.MEDIA .. "Letters"
local function LetterCell(texture, column, row)
	texture:SetTexCoord((column * 32 + 2) / 256, (column * 32 + 30) / 256, (row * 32 + 2) / 64, (row * 32 + 30) / 64)
end
local LETTER_DEEP = 0.24     -- brightness of the case, as a share of the disc's color
-- On a mark: the letter's size, and how far right and down of the middle. Both are shares of the mark's size.
local LETTER_ON_MARK, LETTER_AT = 0.5, 0.36
-- The badge on a numbered pin that shows what the pin is for (SetBadge). Shares of the pin's size: how wide it is,
-- and how far right and down of the middle.
local TAG = { size = 14 / 24, x = 9 / 24, y = 5 / 24 }
ns.TAG = TAG
-- The arrow for a place underground, like a camp in a cave. It goes at the lower left, opposite the letter. A
-- numbered pin's head is UNDER_HEAD of the mark's size above the middle.
local UNDER_ART = ns.MEDIA .. "Under"
ns.UNDER_ART = UNDER_ART
local UNDER_HEAD = 0.63

local function LetterSet(self, one, done)
	self:SetShown(one ~= nil)
	if not one then return end
	local at = (LETTERS:find(one.letter, 1, true) or 1) - 1
	if self.at ~= at then
		self.at = at
		LetterCell(self.face, at, 0)
	end
	local shade = done and DONE_SHADE or one.shade
	self.face:SetVertexColor(shade[1], shade[2], shade[3], 1)
	self.case:SetVertexColor(shade[1] * LETTER_DEEP, shade[2] * LETTER_DEEP, shade[3] * LETTER_DEEP, 1)
	self:SetAlpha(done and 0.6 or 1)
end

function ns.CreateLetter(parent, size)
	local disc = CreateFrame("Frame", nil, parent)
	disc:SetSize(size, size)
	disc.case = disc:CreateTexture(nil, "ARTWORK", nil, 1)
	disc.case:SetAllPoints()
	UI.Mipped(disc.case, LETTER_ART)
	LetterCell(disc.case, 0, 1)
	disc.face = disc:CreateTexture(nil, "ARTWORK", nil, 2)
	disc.face:SetAllPoints()
	UI.Mipped(disc.face, LETTER_ART)
	disc.Set = LetterSet
	disc:Hide()
	return disc
end

local SHEET = ns.MEDIA .. "Marks"
local COLS, ROWS = 8, 8
-- Where each picture is on the sheet, counted from 0 along the rows. "badge" is the dark plate, "lit" the face over
-- it when lit, "ring" its rim and "bloom" the glow. The names also stand for the painted pictures. From "food" on, the
-- sheet's cells are empty and only the painted picture exists.
local CELL = { badge = 0, lit = 1, kill = 2, loot = 3, ring = 4, pin = 5, gather = 6, ["!"] = 8, ["?"] = 9, sell = 20, train = 21,
	buy = 22, weapon = 23, aid = 24, flight = 25, home = 26, potion = 27, herb = 28, talk = 29, go = 30, bloom = 31, body = 32,
	talent = 33, reset = 34, escort = 35, sail = 36, escortLate = 37, escortDone = 38, tram = 39, pet = 40,
	zeppelin = 41, skill = 42, dungeon = 43, find = 44, shut = 45, open = 46, bank = 47, mail = 48,
	food = 49, water = 50, arrows = 51, bullets = 52, quiver = 53, reagents = 54 }
local BLOOM_SCALE = 1.6      -- the glow's size, in marks. The art is drawn for this.
local FLAT_SHARE = 1.25      -- a flat mark's emblem is larger, because it was drawn to fit inside the ring
-- Your corpse on a map is a skull (Shy.Maps.Body), the same one ShyMaps shows. This is its size, in marks.
local BODY_SIZE = 0.82
ns.BODY_SIDE = BODY_SIZE
local LIT_BEZEL, LIT_BLOOM = 0.45, 0.25   -- how much white is mixed into a lit mark's rim and glow
-- White marks use the accent when lit. These are functions, so the color follows the theme.
local Theme = Shy.Theme
local function AccentLighter(by)
	return function()
		local r, g, b = Theme.Accent()
		return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
	end
end
local ACCENT_BEZEL, ACCENT_BLOOM = AccentLighter(LIT_BEZEL), AccentLighter(LIT_BLOOM)
-- Signs are the marks for errands (a stop's `mark`, Route.lua). The name is both the kind and the picture. The less
-- obvious ones:
--   sell     a vendor, when your bags are full        weapon   a weapon master
--   buy      a vendor with something you need         aid      a first aid trainer
--   train    your class trainer                       skill    a skill or profession to learn
--   talent   a point to spend                         reset    talents to unlearn at a trainer
--   home     an inn or your hearthstone               pet      a pet trainer or pet quest (Pets.lua)
--   bank     a quest item to take out or put away     mail     a letter with a quest item (Stash.lua)
-- Restocking (Supplies.lua) shows what to buy: food, water, arrows, bullets, quiver, reagents or potion.
-- The color shows what the errand is about: money, learning or travel. An airboat uses the flight sign, not "sail".
local ERRAND = {
	coin = KIND.buy.color,
	learn = { 0.62, 0.70, 1.00 },
	travel = Shy.Theme.TRAVEL.flight,
	sea = Shy.Theme.TRAVEL.boat,
	pet = { 0.90, 0.74, 0.56 },
	zeppelin = Shy.Theme.TRAVEL.zeppelin,
	stone = { 0.84, 0.78, 0.66 },
}
local SIGN = { sell = ERRAND.coin, buy = ERRAND.coin, potion = ERRAND.coin, herb = ERRAND.coin, bank = ERRAND.coin, mail = ERRAND.coin,
	train = ERRAND.learn, weapon = ERRAND.learn, aid = ERRAND.learn, talent = ERRAND.learn, reset = ERRAND.learn,
	flight = ERRAND.travel, home = ERRAND.travel, sail = ERRAND.sea, tram = ERRAND.travel, pet = ERRAND.pet,
	zeppelin = ERRAND.zeppelin, skill = ERRAND.learn, dungeon = ERRAND.stone,
	food = ERRAND.coin, water = ERRAND.coin, arrows = ERRAND.coin, bullets = ERRAND.coin, quiver = ERRAND.coin,
	reagents = ERRAND.coin }
ns.ERRAND = ERRAND

-- Nil if it isn't a sign.
function ns.SignColor(sign)
	return SIGN[sign]
end
-- The picture for stops with no sign. They're white. "found" is a search result (Find.lua).
local PLAIN = { guide = "go", errand = "go", fly = "flight", found = "find", way = "go", shut = "shut", open = "open" }
-- The numbered pin's shape, as shares of its size, measured from the middle of the art: how far down the tip is, how
-- far up the head's middle is, and the empty space on each side.
local PIN_TIP, PIN_HEAD = 0.46, 0.14
local PIN_SIDE = 0.12
local WHITE = { 1, 1, 1 }
-- The painted pictures (Shy.Art), by cell.
--   fill       how much of the file's square the drawing takes up, the same for every picture
--   glowSize   the drawing's size inside its glow file, which is a white copy of its shape to tint
--   under      size of the underground arrow, as a share of the picture. underAt is how far down and left it goes
--   class      each kind's size on a map (Shy.Maps.MARKER). The rest are "glyph"
local PAINT = { fill = 28 / 32, glowSize = 0.75, under = 0.45, underAt = 0.36,
	class = { pickup = "quest", turnin = "quest", goal = "quest", flight = "flight", fly = "flight" } }
ns.PAINT = PAINT
do
	-- The fold arrows ("shut", "open") have no picture.
	local Art = Shy.Art
	PAINT.file, PAINT.lit = {}, {}
	for _, name in ipairs({ "!", "?", "kill", "loot", "gather", "talk", "go", "escort", "escortLate", "escortDone", "find",
		"sell", "buy", "potion", "herb", "bank", "mail", "train", "weapon", "aid", "talent", "reset", "skill", "pet",
		"flight", "home", "sail", "tram", "zeppelin", "dungeon", "body", "food", "water", "arrows", "bullets", "quiver",
		"reagents" }) do
		local file = Art.File(name)
		PAINT.file[CELL[name]] = file
		PAINT.lit[file] = Art.Glow(name)
	end
	-- A flight to take has a different picture from a flight master, but the same cell.
	PAINT.fly = Art.File("fly")
	PAINT.lit[PAINT.fly] = Art.Glow("fly")
	PAINT.underFile = Art.File("under")
	-- Outside the maps, every picture's drawing is as big as the mark.
	PAINT.rows = setmetatable({}, { __index = function() return 1 / PAINT.fill end })
end

-- Returns a mark's color and cell. Nil for a turn-in, which MarkApply handles, and for numbered pins.
local function Look(kind, tone)
	if kind == "pickup" then return MARK.gold, CELL["!"] end
	if SIGN[kind] then return SIGN[kind], CELL[kind] end
	if PLAIN[kind] then return MARK.route, CELL[PLAIN[kind]] end
	if kind ~= "turnin" and kind ~= "step" and kind ~= "zone" then return ns.ToneColor(tone), CELL[ns.ToneSign(tone)] end
end

-- Returns the colors of the plate's face, rim, glow and emblem. A nil face or glow isn't drawn. The glow's color is
-- also used for painted pictures. A color can be a function, for UI.Tint.
local function Layers(kind, color, lit)
	if kind == "turnin" then
		local gold = MARK.gold
		return gold, lit and Lighter(gold, LIT_BEZEL) or Pressed(gold),
			lit and Lighter(gold, LIT_BLOOM) or nil, MARK.onGold
	elseif lit and color == MARK.route then
		return Theme.Accent, ACCENT_BEZEL, ACCENT_BLOOM, C.onAccent
	elseif lit then
		return color, Lighter(color, LIT_BEZEL), Lighter(color, LIT_BLOOM), kind == "pickup" and MARK.onGold or MARK.graphite
	end
	return nil, color == MARK.route and MARK.steel or color, nil, color
end

-- Colors for quests that are low level ("trivial") or that you skipped ("aside"). See ns.StopMood.
local MOOD = {
	trivial = { color = { 0.58, 0.58, 0.60 }, alpha = 0.8 },
	aside = { color = { 0.70, 0.47, 0.25 }, alpha = 0.9 },
}
ns.MOOD = MOOD
local function MoodLayers(kind, mood, lit)
	local c = mood.color
	if kind == "turnin" then
		return c, lit and Lighter(c, LIT_BEZEL) or Pressed(c), lit and Lighter(c, LIT_BLOOM) or nil, MARK.graphite
	end
	if lit then return c, Lighter(c, LIT_BEZEL), Lighter(c, LIT_BLOOM), MARK.graphite end
	return nil, c, nil, c
end

local function CellCoords(cell)
	local col, row = cell % COLS, math.floor(cell / COLS)
	return { col / COLS, (col + 1) / COLS, row / ROWS, (row + 1) / ROWS }
end

-- A mark as a nameplate tag (Plates.lua). `flat` is the picture ShyPlates uses on a full plate.
local WHOLE = { 0, 1, 0, 1 }
local markTags = {}
function ns.MarkTag(kind, tone)
	local _, glyph = Look(kind, tone)
	local file = PAINT.file[kind == "turnin" and CELL["?"] or glyph]
	local key = file or false
	local tag = markTags[key]
	if not tag then
		tag = { texture = file, coords = WHOLE, color = WHITE, flat = { texture = file, coords = WHOLE, color = WHITE } }
		markTags[key] = tag
	end
	return tag
end

-- texture -> the cell it shows, to skip setting it again.
local cellOf = setmetatable({}, { __mode = "k" })
local function Show(texture, cell)
	if cellOf[texture] ~= cell then
		cellOf[texture] = cell
		local col, row = cell % COLS, math.floor(cell / COLS)
		texture:SetTexCoord(col / COLS, (col + 1) / COLS, row / ROWS, (row + 1) / ROWS)
	end
	texture:Show()
end

-- A cell's SetTexCoord values, for files that draw from the sheet themselves.
function ns.MarkPicture(name)
	return CellCoords(CELL[name])
end
ns.MARK_SHEET = SHEET

-- Returns the painted picture and its glow for a sign or a kind (from ns.ToneSign), or nil.
function ns.EmblemFile(name)
	local file = PAINT.file[CELL[name]]
	return file, file and PAINT.lit[file]
end

-- Puts the painted picture on a texture of yours.
local emblemOf = setmetatable({}, { __mode = "k" })
function ns.SetEmblem(texture, name)
	local file = ns.EmblemFile(name)
	if emblemOf[texture] ~= file then
		emblemOf[texture] = file
		UI.Mipped(texture, file)
		texture:SetTexCoord(0, 1, 0, 1)
		UI.Tint(texture, WHITE)
	end
end

-- The same, centered on region `at` inside a ring `ring` units wide.
function ns.SeatEmblem(texture, name, ring, at)
	if emblemOf[texture] == ns.EmblemFile(name) then return end
	ns.SetEmblem(texture, name)
	Shy.Art.Seat(texture, emblemOf[texture], ring, at)
end

-- The same, as the `art` of a Shy.Hover row.
local emblemArts = {}
function ns.EmblemArt(name)
	local art = emblemArts[name]
	if not art then
		art = { (ns.EmblemFile(name)) }
		emblemArts[name] = art
	end
	return art
end

-- The same, as a sign for ShyCore's marks (Shy.Maps.Mark). `subject` names the painted picture, if there is one.
local foreign = {}
function ns.MarkSign(name)
	local sign = foreign[name]
	if not sign and CELL[name] then
		sign = { sheet = SHEET, cell = CELL[name], cols = COLS, rows = ROWS, subject = Shy.Art.File(name) and name or nil }
		foreign[name] = sign
	end
	return sign
end

-- The kind of mark a stop gets. A stop with a `tone`, like your corpse, is drawn as an objective.
function ns.StopMark(stop)
	if stop.tone then return "goal" end
	-- ClassQuests.lua has errands that are really quests to pick up. A set route (Staged.lua) can end at either.
	if stop.mark == "pickup" or stop.mark == "turnin" then return stop.mark end
	return SIGN[stop.mark] and stop.mark or stop.kind
end

-- ns.StopSign returns the kind and tone of what a stop is for. For a guide step that's its first open line with
-- something to do. Nil if you're only going somewhere.
--
-- Guide commands with a sign, and ones that count as an objective.
local COMMAND_SIGN = { train = "train", fp = "flight", hs = "home", home = "home", fly = "fly", vendor = "buy", skill = "skill",
	dungeon = "dungeon" }
local COMMAND_TONE = { use = "gather", mob = "kill", target = "kill", unitscan = "kill" }
local function ViewSign(view)
	for _, line in ipairs(view.lines) do
		if not line.done and not line.soft then
			if line.mark then return line.mark, line.mark == "goal" and ns.LineTone(line) or nil end
			if line.command == "collect" and line.id then return "goal", ns.LineTone(line) end
			if COMMAND_SIGN[line.command] then return COMMAND_SIGN[line.command] end
			if COMMAND_TONE[line.command] then return "goal", COMMAND_TONE[line.command] end
		end
	end
end
function ns.StopSign(stop)
	if stop.view then
		local views = stop.views
		if views then
			for _, view in ipairs(views) do
				local sign, tone = ViewSign(view)
				if sign then return sign, tone end
			end
		else
			return ViewSign(stop.view)
		end
		return nil
	end
	local kind = ns.StopMark(stop)
	if kind == "zone" or kind == "guide" or kind == "errand" then return nil end
	return kind, ns.StopTone(stop)
end

-- The color for what ns.StopSign returns. Nil if you're only going somewhere.
function ns.StopColor(stop)
	local sign, tone = ns.StopSign(stop)
	if sign == "goal" then return ns.ToneColor(tone) end
	if sign == "pickup" or sign == "turnin" then return MARK.gold end
	if sign == "fly" then return ERRAND.travel end
	return sign and SIGN[sign] or nil
end

-- A mark as a |T...|t icon for text. The strings are kept by file and size.
local INLINE = { pickup = "!", turnin = "?" }
local written = {}
function ns.MarkText(kind, size, tone)
	local file = ns.EmblemFile(INLINE[kind] or ns.ToneSign(tone))
	local sizes = written[file]
	if not sizes then
		sizes = {}
		written[file] = sizes
	end
	local text = sizes[size]
	if not text then
		text = ("|T%s:%d:%d|t"):format(file, size, size)
		sizes[size] = text
	end
	return text
end

-- A mark as a Shy.Hover `seat`. Seats are reused, so the mark is made once and set on each show. `lead` is the space
-- it takes in the row. `inner` is the mark's size, if smaller.
function ns.MarkSeat(kind, lead, inner, tone)
	return { key = "shyquest-mark" .. (inner or ""), sig = "shyquest-mark:" .. kind .. (tone or ""), lead = lead, set = function(seat)
		if not seat.mark then
			seat.mark = ns.CreateMark(seat, inner or seat:GetWidth())
			seat.mark:SetPoint("CENTER")
		end
		seat.mark:Set(kind, nil, nil, tone)
	end }
end

-- Turns off pixel snapping for a frame and everything in it, so marks on a moving map glide instead of jumping. The
-- varargs avoid creating tables.
local function UnsnapRegions(...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region.SetSnapToPixelGrid then
			region:SetSnapToPixelGrid(false)
			region:SetTexelSnappingBias(0)
		end
	end
end
local function UnsnapChildren(...)
	for i = 1, select("#", ...) do
		ns.Unsnap(select(i, ...))
	end
end
function ns.Unsnap(frame)
	UnsnapRegions(frame:GetRegions())
	UnsnapChildren(frame:GetChildren())
end

local function BadgeWear(self, sign, tone, subject)
	local level = self:GetFrameLevel()
	if self.mark:GetFrameLevel() ~= level then self.mark:SetFrameLevel(level) end
	if subject then
		if self.subject ~= subject then
			self.subject = subject
			Shy.Art.Set(self.art, subject)
		end
		self.mark:Hide()
		self.art:Show()
	else
		self.mark:Set(sign, false, nil, tone)
		self.art:Hide()
		self.mark:Show()
	end
end

-- The small badge on a numbered pin (TAG). It shows a mark, or a picture from Shy.Art if `subject` is set. `loose`
-- turns off pixel snapping.
function ns.CreateBadge(parent, side, loose)
	local badge = CreateFrame("Frame", nil, parent)
	badge:SetSize(side, side)
	badge.mark = ns.CreateMark(badge, side)
	badge.mark:SetPoint("CENTER")
	badge.art = badge:CreateTexture(nil, "ARTWORK")
	badge.art:SetPoint("CENTER")
	badge.art:SetSize(side, side)
	if loose then
		badge.mark:Loosen()
		ns.Unsnap(badge)
	end
	badge.Wear = BadgeWear
	return badge
end

-- Marks

local MarkProto = {}

-- A numbered pin on a map has its tip at the frame's center, so the art moves up.
local function MarkShape(self, isPin)
	if self._shaped == isPin then return end
	self._shaped = isPin
	local size, tipped = self._size, self._tipped
	local lift = (isPin and tipped) and PIN_TIP or 0
	self._lift = lift
	self._head = isPin and PIN_HEAD or 0
	self.pointed = lift > 0
	local plate, bloom = self._plate, self._bloom
	plate:ClearAllPoints()
	plate:SetPoint("CENTER", self, "CENTER", 0, lift * size)
	plate:SetSize(size, size)
	bloom:ClearAllPoints()
	bloom:SetPoint("CENTER", plate, "CENTER", 0, 0)
	bloom:SetSize(size * BLOOM_SCALE, size * BLOOM_SCALE)
	if tipped then
		local up = lift * size
		self:SetHitRectInsets(isPin and PIN_SIDE * size or 0, isPin and PIN_SIDE * size or 0, -up, up)
	end
end

local function MarkPainted(self, texture, file, side, layer, sub)
	if not texture then
		texture = self:CreateTexture(nil, layer, nil, sub)
		if self._loose then
			texture:SetSnapToPixelGrid(false)
			texture:SetTexelSnappingBias(0)
		end
	end
	if texture.file ~= file then
		texture.file = file
		UI.Mipped(texture, file)
	end
	texture:ClearAllPoints()
	texture:SetPoint("CENTER", self, "CENTER", 0, (self._lift + self._head) * self._size)
	texture:SetSize(side, side)
	texture:Show()
	return texture
end

local function MarkPaint(self, file, share, fade, pale, glow)
	local size = self._size
	local pic = MarkPainted(self, self._pic, file, size * share, "ARTWORK", 0)
	self._pic = pic
	self.painting = pic
	pic:SetDesaturated(pale)
	pic:SetAlpha(fade)
	local lit = glow and PAINT.lit[file]
	if lit then
		local halo = MarkPainted(self, self._halo, lit, size * share / PAINT.glowSize, "ARTWORK", -2)
		self._halo = halo
		self.glow = halo
		UI.Tint(halo, glow, fade)
	elseif self._halo then
		self._halo:Hide()
	end
end

local function MarkGlyph(self, cell, color, share, fade)
	local glyph, size = self._glyph, self._size
	glyph:ClearAllPoints()
	glyph:SetPoint("CENTER", self, "CENTER", 0, (self._lift + self._head) * size)
	glyph:SetSize(size * share, size * share)
	UI.Tint(glyph, color, fade)
	Show(glyph, cell)
end

local function MarkPlate(self, faceColor, bezelColor, bloomColor, fade)
	local plate, face, bezel, bloom = self._plate, self._face, self._bezel, self._bloom
	UI.Tint(plate, WHITE, fade)
	Show(plate, CELL.badge)
	if faceColor then
		UI.Tint(face, faceColor, fade)
		Show(face, CELL.lit)
	else
		face:Hide()
	end
	UI.Tint(bezel, bezelColor, fade)
	Show(bezel, CELL.ring)
	if bloomColor then
		UI.Tint(bloom, bloomColor, fade)
		Show(bloom, CELL.bloom)
	else
		bloom:Hide()
	end
end

local TIPPED_OPT, FLAT_OPT = { tipped = true }, { tipped = false }
-- Draws the mark from its fields. Every method that changes one calls this.
local function MarkApply(self)
	local lit = self._picked or self._hovered or self._chosen
	local kind, color = self._lookKind, self._lookColor
	local size, tipped = self._size, self._tipped
	self._glyph:Hide()
	if self._bodyArt then self._bodyArt:Hide() end
	if self._pic then self._pic:Hide() end
	if self._halo then self._halo:Hide() end
	if kind == "step" or kind == "zone" then
		self._plate:Hide()
		self._face:Hide()
		self._bezel:Hide()
		self._bloom:Hide()
		local numbered = self._numbered
		if not numbered then
			numbered = UI.NumberMark(self, size, tipped and TIPPED_OPT or FLAT_OPT)
			numbered:SetPoint("CENTER")
			if self._loose then ns.Unsnap(numbered) end
			self._numbered = numbered
		end
		numbered:Show()
		numbered:Set(self._lookCount, lit, MARK.route, MARK.graphite)
	else
		if self._numbered then self._numbered:Hide() end
		local faceColor, bezelColor, bloomColor, ink = Layers(kind, color, lit)
		local mood = (kind == "pickup" or kind == "turnin") and MOOD[self._lookMood] or nil
		if mood then faceColor, bezelColor, bloomColor, ink = MoodLayers(kind, mood, lit) end
		local fade = mood and not lit and mood.alpha or 1
		local cell = kind == "turnin" and CELL["?"] or self._lookGlyph
		local skull = tipped and kind == "goal" and self._lookTone == "body"
		local painted = self._painted
		local file = painted and not skull and (kind == "fly" and PAINT.fly or PAINT.file[cell])
		if file then
			self._plate:Hide()
			self._face:Hide()
			self._bezel:Hide()
			self._bloom:Hide()
			MarkPaint(self, file, painted[PAINT.class[kind] or "glyph"], fade, self._lookMood == "trivial", lit and bloomColor or nil)
		elseif skull then
			self._plate:Hide()
			self._face:Hide()
			self._bezel:Hide()
			self._bloom:Hide()
			local art = self._bodyArt
			if not art then
				art = Shy.Maps.Body(self, size * BODY_SIZE)
				if self._loose then ns.Unsnap(art) end
				self._bodyArt = art
			end
			art:ClearAllPoints()
			art:SetPoint("CENTER", self, "CENTER", 0, (self._lift + self._head) * size)
			art:SetAlpha(fade)
			art:Show()
		elseif self._flat then
			self._plate:Hide()
			self._face:Hide()
			self._bezel:Hide()
			self._bloom:Hide()
			MarkGlyph(self, cell, lit and Lighter(color, LIT_BEZEL) or color, FLAT_SHARE, fade)
		else
			MarkPlate(self, faceColor, bezelColor, bloomColor, fade)
			MarkGlyph(self, cell, ink, 1, fade)
		end
	end
end

-- `singled` lights the mark. `count` is the number on a pin. A "guide" mark with a count becomes a numbered pin.
function MarkProto:Set(kind, singled, count, tone)
	singled = singled and true or false
	if self._wasSet and self._wasKind == kind and self._wasSingled == singled and self._wasCount == count
		and self._wasTone == tone then
		return
	end
	self._wasSet, self._wasKind, self._wasSingled, self._wasCount, self._wasTone = true, kind, singled, count, tone
	self._chosen = singled
	self.singled = singled
	if kind == "guide" and count then kind = "step" end
	MarkShape(self, kind == "step" or kind == "zone")
	self._lookKind, self._lookCount = kind, count
	local color, glyph = Look(kind, tone)
	self._lookColor, self._lookGlyph = color, glyph
	self._lookTone = (color and not SIGN[kind] and not PLAIN[kind] and kind ~= "pickup") and tone or nil
	MarkApply(self)
end

-- Shows another picture until the next Set. Nil goes back to the objective's picture.
function MarkProto:SetEmblem(name)
	local cell = CELL[name] or (self._lookTone and CELL[ns.ToneSign(self._lookTone)]) or self._lookGlyph
	if cell == self._lookGlyph then return end
	self._lookGlyph = cell
	self._wasSet = nil
	MarkApply(self)
end

-- Without the plate, for marks that have no painted picture.
function MarkProto:SetFlat(on)
	on = on and true or false
	if on == self._flat then return end
	self._flat = on
	if self._lookKind then MarkApply(self) end
end

-- `shares` is the picture's size for each class in PAINT.class, as a share of the mark's size.
function MarkProto:SetPainted(shares)
	if shares == self._painted then return end
	self._painted = shares
	if self._lookKind then MarkApply(self) end
end

function MarkProto:SetMood(mood)
	mood = MOOD[mood] and mood or nil
	if mood == self._lookMood then return end
	self._lookMood = mood
	MarkApply(self)
end

function MarkProto:SetHovered(on)
	on = on and true or false
	if on == self._hovered then return end
	self._hovered = on
	MarkApply(self)
end

function MarkProto:SetPicked(on)
	on = on and true or false
	if on == self._picked then return end
	self._picked = on
	MarkApply(self)
end

-- `one` is from ns.Objectives, or nil for no letter.
function MarkProto:SetLetter(one)
	if not one and not self.letter then return end
	if not self.letter then
		local size = self._size
		self.letter = ns.CreateLetter(self, LETTER_ON_MARK * size)
		self.letter:SetPoint("CENTER", self._plate, "CENTER", LETTER_AT * size, -LETTER_AT * size)
		self.letter:SetFrameLevel(self:GetFrameLevel() + 2)
		if self._loose then ns.Unsnap(self.letter) end
	end
	self.letter:Set(one)
end

-- `least` is the smallest the badge may be, in units. Call with nothing to hide it.
function MarkProto:SetBadge(sign, tone, subject, least)
	local badge = self.badge
	if not (sign or subject) then
		if badge and badge:IsShown() then badge:Hide() end
		self.badged = nil
		return
	end
	local size = self._size
	local side = TAG.size * size
	if not badge then
		badge = ns.CreateBadge(self, side, self._loose)
		self.badge = badge
	end
	local grow = least and least > side and least / side or 1
	if badge.grow ~= grow then
		badge.grow = grow
		badge:SetScale(grow)
		badge:ClearAllPoints()
		badge:SetPoint("CENTER", self._plate, "CENTER", TAG.x * size / grow, -TAG.y * size / grow)
	end
	local level = self:GetFrameLevel() + 2
	if badge:GetFrameLevel() ~= level then badge:SetFrameLevel(level) end
	badge:Wear(sign, tone, subject)
	self.badged = subject or sign
	if not badge:IsShown() then badge:Show() end
end

-- Shows the underground arrow. Call it after Set, because its place depends on what the mark shows.
function MarkProto:SetUnder(on)
	on = on and true or false
	local numbered = self._numbered
	local headed = numbered ~= nil and numbered:IsShown()
	local pic = self._pic
	local by = self._painted and pic and pic:IsShown() and pic or nil
	local side = by and by:GetWidth() or nil
	if on == (self.underOn or false) and (not on or headed == self.underHeaded and side == self.underSide) then return end
	self.underOn = on
	if not self.under then
		if not on then return end
		local holder = CreateFrame("Frame", nil, self)
		holder:SetFrameLevel(self:GetFrameLevel() + 4)
		local art = holder:CreateTexture(nil, "ARTWORK")
		art:SetAllPoints()
		holder.art = art
		if self._loose then ns.Unsnap(holder) end
		self.under = holder
	end
	if on and (headed ~= self.underHeaded or side ~= self.underSide) then
		self.underHeaded, self.underSide = headed, side
		local under = self.under
		under:ClearAllPoints()
		if by then
			under:SetSize(side * PAINT.under, side * PAINT.under)
			under:SetPoint("CENTER", by, "CENTER", -PAINT.underAt * side, -PAINT.underAt * side)
			UI.Mipped(under.art, PAINT.underFile)
		else
			local size = self._size
			under:SetSize(LETTER_ON_MARK * size, LETTER_ON_MARK * size)
			under:SetPoint("CENTER", self._plate, "CENTER", -LETTER_AT * size, ((headed and UNDER_HEAD or 0) - LETTER_AT) * size)
			UI.Mipped(under.art, UNDER_ART)
		end
	end
	self.under:SetShown(on)
end

-- Turns off pixel snapping, for marks on a map that moves.
function MarkProto:Loosen()
	self._loose = true
	ns.Unsnap(self)
end

-- `tipped` is for marks on a map. Numbered pins then have their tip at the frame's center.
function ns.CreateMark(parent, size, tipped)
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(size, size)
	local bloom = mark:CreateTexture(nil, "BACKGROUND")
	local plate = mark:CreateTexture(nil, "BORDER")
	plate:SetAllPoints()
	local face = mark:CreateTexture(nil, "BORDER", nil, 1)
	face:SetAllPoints(plate)
	local bezel = mark:CreateTexture(nil, "BORDER", nil, 2)
	bezel:SetAllPoints(plate)
	local glyph = mark:CreateTexture(nil, "ARTWORK")
	UI.Mipped(bloom, SHEET)
	UI.Mipped(plate, SHEET)
	UI.Mipped(face, SHEET)
	UI.Mipped(bezel, SHEET)
	UI.Mipped(glyph, SHEET)
	mark._size, mark._tipped = size, tipped
	mark._bloom, mark._plate, mark._face, mark._bezel, mark._glyph = bloom, plate, face, bezel, glyph
	mark._lift, mark._head = 0, 0
	mark._hovered, mark._chosen, mark._picked = false, false, false
	mark._painted = PAINT.rows
	mark.Set = MarkProto.Set
	mark.SetEmblem = MarkProto.SetEmblem
	mark.SetFlat = MarkProto.SetFlat
	mark.SetPainted = MarkProto.SetPainted
	mark.SetMood = MarkProto.SetMood
	mark.SetHovered = MarkProto.SetHovered
	mark.SetPicked = MarkProto.SetPicked
	mark.SetLetter = MarkProto.SetLetter
	mark.SetBadge = MarkProto.SetBadge
	mark.SetUnder = MarkProto.SetUnder
	mark.Loosen = MarkProto.Loosen
	return mark
end
