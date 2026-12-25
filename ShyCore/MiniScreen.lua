-- A small picture of a screen, for the cards that show one: the layouts, the gamepad's screens.
--
--   local mini = UI.MiniScreen(host, look)   draws in `host`, a frame that clips. look: function returning the look
--                                            it's drawn in, nil for the theme's
--   mini:Begin(w, h)                         starts a picture w by h, the host's size
--   mini:Put(kind, l, b, r, t, opts)         adds a piece, from the host's bottom left corner. Kinds: MINI.DRAW.
--                                            Any other kind is drawn as a plain window
--   mini:Done()                              hides what the last picture had more of
--
-- opts, all optional:
--   faint     a piece that isn't always there
--   outline   a piece you only see in combat or under the mouse
--   small     a smaller unit frame, drawn a little fainter
--   added     a bar your keys add, with a gold edge
--   share     how full an experience bar is, 0 to 1
--   side      which end of the bar a cap is for, "left" or "right"
--   game      in the game's style: a round map, a quest list with no panel, bronze metal
--
-- Put rounds a piece to whole screen pixels, and everything after that counts in pixels. ScreenArt has each button size
-- drawn separately, to be shown without scaling. Stretching a row to fit would make its buttons uneven.
-- A picture is drawn once and does nothing after. Its textures are pooled. All but the scene and the map's land use
-- ScreenArt, so the game draws a card in few calls.

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

-- Areas of ScreenArt are { left, top, width, height } in texels, from its top left corner.
--   SHEET            its width and height
--   WIDE             a picture up to one and a half times this wide, in pixels, has lines one pixel thick. All cards do,
--                    a 4K monitor's too. Past that the text is doubled, and a little soft
--   CELLS            button size with its gap -> { left, top, texels a cell }. The sizes a card can use
--   COLS, ROWS       cells across, and rows of buttons in a block. The row after those has the faces
--   FACE             face -> its column there. RING: the column of the rim around a face
--   LARGE            faces for bigger pictures, in the order of FACE, then the rim. LARGE_SIDE: texels each
--   PITCH, STEP      pixels from one line of text to the next, and from one of a meter's bars to the next. STEP is also
--                    the distance between the rows of WORDS on the sheet
--   GEM, AURA        a cooldown's and a buff's size, as a part of the screen's height
--   LONG             a window this many times longer than it's tall is a row of buttons
--   LONGER           a bar gets more buttons once it's this many times longer than its usual count needs
--   SHADED           the fewest pixels a bar needs to be shaded
--   HEAD             a title bar's height, as a part of the screen's
--   OVER, OVER_CELL  how many pixels a row of buttons may be longer than its place, and one button bigger. Always
--                    rounding down would leave a row of twelve up to a tenth too short
--   MENU, BAGS       buttons on the game's menu and bag bar
--   GRYPHONS         the bar's gryphon at two sizes. NEAR: within this many pixels of a size, it's shown at that size
--   BRONZE, TAN      for the `game` opt: the metal, and the tint of the menu and bag buttons
--   SCENE            the land behind every picture, SCENE_WIDE by SCENE_TALL texels. SCENE_LEAST: the narrowest cut of it
--   FAINT, OUTLINE, SMALL   alphas for those opts
--   SHADOW, RIM, GROUND_A   alphas of a piece's shadow, its rim, and a panel's ground
local MINI = { SCENE = Shy.MEDIA .. "ScreenScene", SCENE_WIDE = 512, SCENE_TALL = 256, SCENE_LEAST = 340,
	ART = Shy.MEDIA .. "ScreenArt", ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
	SHEET = 256, WIDE = 400, COLS = 12, ROWS = 3, LEAST = 3, MOST = 16,
	CELLS = { [3] = { 0, 120, 12 }, [4] = { 0, 0, 16 }, [5] = { 0, 168, 10 }, [6] = { 0, 120, 12 }, [7] = { 0, 64, 14 },
		[8] = { 0, 0, 16 }, [9] = { 148, 120, 9 }, [10] = { 0, 168, 10 }, [11] = { 124, 168, 11 }, [12] = { 0, 120, 12 },
		[14] = { 0, 64, 14 }, [16] = { 0, 0, 16 } },
	FACE = { you = 0, target = 1, focus = 2, group = 3 }, MATES = 5, RING = 9,
	LARGE = { 0, 212 }, LARGE_RING = 4, LARGE_SIDE = 28,
	MAPRIM = { 192, 0, 64, 64 }, TABS = { 168, 64, 88, 5 }, CHAT = { 168, 69, 88, 24 },
	GRYPHONS = { { 209, 95, 26, 16 }, { 168, 94, 39, 24 } }, NEAR = 4,
	FILL = { 238, 94, 4, 24 }, WHITE = { 248, 96, 4, 4 }, QUESTS = { 144, 212, 44, 42 }, METER = { 188, 212, 40, 28 },
	THREAT = { 206, 240, 40, 16 }, NAMES = { 228, 212, 28, 28 }, NUMBERS = { 188, 240, 18, 16 },
	WORDS = { 0, 240, 88, 1 }, WORD_ROWS = 4,
	PITCH = 3, STEP = 4, AURA = 1 / 32, GEM = 1 / 26, LONG = 3, LONGER = 1.6, SHADED = 3, HEAD = 1 / 42, OVER = 2, OVER_CELL = 0.2, MENU = 11, BAGS = 7,
	FAINT = 0.55, OUTLINE = 0.4, SMALL = 0.85, SHADOW = 0.35, RIM = 0.55, GROUND_A = 0.84,
	GROUND = { 0.03, 0.035, 0.045 }, LIGHT = { 1, 1, 1 }, BRONZE = { 0.62, 0.46, 0.28 }, TAN = { 1, 0.84, 0.6 } }
UI.MINI = MINI

local M = {}
M.__index = M

-- A texture from a pool, on whole pixels. themed: it will get a theme color. Those use separate pools, because the theme
-- keeps recoloring every texture it has colored.
function M:Region(sub, themed, l, b, r, t)
	local pools = themed and self.themed or self.plain
	local pool = pools[sub]
	if not pool then
		pool = { n = 0 }
		pools[sub] = pool
	end
	local n = pool.n + 1
	pool.n = n
	local tex = pool[n]
	if not tex then
		tex = self.frame:CreateTexture(nil, "ARTWORK", nil, sub)
		UI.Mipped(tex, MINI.ART)
		pool[n] = tex
	end
	self:Lay(tex, l, b, r, t)
	tex:Show()
	return tex
end
function M:Lay(tex, l, b, r, t)
	local px = self.px
	tex:SetPoint("BOTTOMLEFT", l * px, b * px)
	tex:SetSize(max(1, r - l) * px, max(1, t - b) * px)
end
function M:Paint(tex, color, alpha, themed)
	if themed then return Theme.Tint(tex, color, alpha * self.alpha) end
	tex:SetVertexColor(color[1], color[2], color[3], alpha * self.alpha)
end
-- Draws a whole area of ScreenArt in a color.
function M:Fill(area, color, alpha, sub, themed, l, b, r, t)
	if r <= l or t <= b then return end
	local tex = self:Region(sub, themed, l, b, r, t)
	local s = MINI.SHEET
	tex:SetTexCoord(area[1] / s, (area[1] + area[3]) / s, area[2] / s, (area[2] + area[4]) / s)
	self:Paint(tex, color, alpha, themed)
	return tex
end
function M:Flat(color, alpha, sub, themed, l, b, r, t) return self:Fill(MINI.WHITE, color, alpha, sub, themed, l, b, r, t) end
-- A health or power bar, bright on top and darker below. A very thin one is plain, or it would only look dim.
function M:Bar(color, sub, themed, l, b, r, t)
	return self:Fill(t - b < MINI.SHADED and MINI.WHITE or MINI.FILL, color, 1, sub, themed, l, b, r, t)
end
-- Text from ScreenArt, as much of the area as fits. It's cut at the end, never squeezed. row: how many texels down the
-- area it starts. tall: its height in texels. right: it ends at `r`.
function M:Text(area, row, color, alpha, sub, themed, l, r, t, tall, right)
	local e, s = self.e, MINI.SHEET
	local wide = min(area[3], floor((r - l) / e))
	tall = min(area[4], tall)
	if wide < 1 or tall < 1 then return end
	if right then l = r - wide * e else r = l + wide * e end
	local tex = self:Region(sub, themed, l, t - tall * e, r, t)
	local u = area[1] + (right and area[3] - wide or 0)
	tex:SetTexCoord(u / s, (u + wide) / s, (area[2] + row) / s, (area[2] + row + tall) / s)
	self:Paint(tex, color, alpha, themed)
end
-- One line of words, one texel tall. Each call takes the next line on the sheet, so the pieces differ.
function M:Words(color, alpha, sub, themed, l, r, t)
	self.said = (self.said + 1) % MINI.WORD_ROWS
	self:Text(MINI.WORDS, 1 + self.said * MINI.STEP, color, alpha, sub, themed, l, r, t, 1)
end
function M:Edge(color, l, b, r, t)
	local e = self.e
	self:Flat(color, 1, 7, true, l, t - e, r, t)
	self:Flat(color, 1, 7, true, l, b, r, b + e)
	self:Flat(color, 1, 7, true, l, b + e, l + e, t - e)
	self:Flat(color, 1, 7, true, r - e, b + e, r, t - e)
end

-- The largest cell size on ScreenArt that isn't over `p`.
local function Cell(p)
	p = min(MINI.MOST, floor(p + 0.001))
	while p > MINI.LEAST and not MINI.CELLS[p] do p = p - 1 end
	return p
end
-- How far into `room` a centered row `used` long starts. at: where the room starts. An odd pixel goes to the side nearer
-- the edge of the screen, so the left and right halves of a screen mirror each other.
function M:Lead(room, used, at)
	local left = (room - used) / 2
	return at + room / 2 > self.middle and floor(left) or ceil(left)
end

-- A block of buttons with its top left corner at x, y. p: a button's size with its gap. grey: icons without color.
-- Returns the gap.
function M:Cells(x, y, cols, rows, p, sub, grey)
	local cell, s = MINI.CELLS[p], MINI.SHEET
	local gap = p < 10 and 1 or 2
	self.seed = self.seed + 1
	for row = 0, rows - 1, MINI.ROWS do
		for col = 0, cols - 1, MINI.COLS do
			local across, down = min(MINI.COLS, cols - col), min(MINI.ROWS, rows - row)
			-- Each block starts somewhere else on the sheet, so no two have the same icons.
			local u = (self.seed * 5 + row) % (MINI.COLS - across + 1)
			local v = (self.seed + row / MINI.ROWS) % (MINI.ROWS - down + 1)
			local l, t = x + col * p, y - row * p
			-- The last gap is left out, so nothing reaches past the last button.
			local tex = self:Region(sub, false, l, t - down * p + gap, l + across * p - gap, t)
			local over = gap / p
			tex:SetTexCoord((cell[1] + u * cell[3]) / s, (cell[1] + (u + across - over) * cell[3]) / s,
				(cell[2] + v * cell[3]) / s, (cell[2] + (v + down - over) * cell[3]) / s)
			tex:SetDesaturated(grey == true)
			self:Paint(tex, grey and self.game and MINI.TAN or MINI.LIGHT, grey and not self.game and 0.75 or 1)
		end
	end
	return gap
end
-- `count` buttons in the rows and columns that keep them closest to square. More fit if the bar is longer than that.
-- The size is worked out from the piece's real size, not its size in whole pixels, so bars of one size get buttons of
-- one size wherever they are.
function M:Slots(l, b, r, t, count, grey)
	local w, h = self.w, self.h
	local cols, rows, best = 1, count, math.huge
	for c = 1, count do
		local n = ceil(count / c)
		local off = math.abs(math.log((w / c) / (h / n)))
		if off < best then cols, rows, best = c, n, off end
	end
	if w / h > count * MINI.LONGER then cols, rows = floor(w / h + 0.5), 1 end
	if h / w > count * MINI.LONGER then cols, rows = 1, floor(h / w + 0.5) end
	local over = min(MINI.OVER_CELL, MINI.OVER / max(cols, rows))
	local p = Cell(min((w + 1) / cols, (h + 1) / rows) + over)
	if p <= MINI.LEAST then
		p = MINI.LEAST
		cols, rows = min(cols, floor((r - l + 1) / p)), min(rows, floor((t - b + 1) / p))
	end
	if cols < 1 or rows < 1 then return self:Flat(MINI.GROUND, 0.75, 0, false, l, b, r, t) end
	local gap = p < 10 and 1 or 2
	local x = l + self:Lead(r - l, cols * p - gap, l)
	local y = t - floor((t - b - rows * p + gap) / 2)
	-- Stacked bars of one width keep an even distance: each is placed from the last one, not rounded separately.
	-- They share one background too.
	local top, bar = self.top, self.bar
	local stacked = bar.l == l and bar.r == r and bar.p == p and bar.rows == rows and math.abs(top - bar.top) < 2 * rows * p
	if stacked then
		local apart = top - bar.top
		y = bar.y + (apart < 0 and -1 or 1) * max(rows * p, floor(math.abs(apart) + 0.5))
	end
	local gl, gb, gr, gt = min(l, x - 1), min(b, y - rows * p + gap - 1), max(r, x + cols * p - gap + 1), max(t, y + 1)
	if stacked and bar.alpha == self.alpha then
		gb, gt = min(gb, bar.gb), max(gt, bar.gt)
		self:Lay(bar.ground, gl, gb, gr, gt)
	else
		bar.ground = self:Flat(MINI.GROUND, 0.62, 0, false, gl, gb, gr, gt)
	end
	bar.l, bar.r, bar.p, bar.rows, bar.top, bar.y, bar.gb, bar.gt, bar.alpha = l, r, p, rows, top, y, gb, gt, self.alpha
	self:Cells(x, y, cols, rows, p, 1, grey)
end

-- A shadow, a rim in the theme's metal, and a dark ground.
function M:Panel(l, b, r, t)
	local e = self.e
	if min(r - l, t - b) < 4 * e then return self:Flat(MINI.GROUND, 0.75, 0, false, l, b, r, t) end
	self:Flat(MINI.GROUND, MINI.SHADOW, 0, false, l - e, b - e, r + e, t + e)
	self:Flat(Theme.skin.metal, MINI.RIM, 1, true, l, b, r, t)
	self:Flat(MINI.GROUND, MINI.GROUND_A, 2, false, l + e, b + e, r - e, t - e)
end
-- A panel with a title bar. Returns the top of the room under it. A panel with no room for more is all title bar.
-- bare: only the title bar and a line under it, as the game's quest list has.
function M:Titled(l, b, r, t, color, bare)
	local e = self.e
	if not bare then self:Panel(l, b, r, t) end
	local bar = max(5 * e, floor(self.tall * MINI.HEAD + 0.5))
	if t - b < bar + 4 * e then bar = t - b end
	if bar < 3 * e then return b end
	if bare then
		self:Flat(MINI.GROUND, 0.6, 2, false, l, t - bar, r, t)
		self:Flat(self.metal, 1, 3, true, l, t - bar, r, t - bar + e)
	else
		self:Flat(MINI.LIGHT, 0.12, 3, false, l + e, max(b + e, t - bar), r - e, t - e)
	end
	self:Words(color or C.head, 1, 4, true, l + 3 * e, l + 3 * e + floor((r - l) * 0.4), t - floor(bar / (2 * e)) * e)
	return max(b, t - bar - e)
end
-- Quests from `t` down to `b`, as many as fit.
function M:Quests(l, b, r, t)
	local step = MINI.PITCH * self.e
	local n, most = floor((t - b) / step), MINI.QUESTS[4] / MINI.PITCH
	while n > 0 do
		-- The last line on ScreenArt is a title, and so is the first. With more to come, it's left out.
		local rows = n > most and most - 1 or n
		self:Text(MINI.QUESTS, 0, MINI.LIGHT, 1, 4, false, l, r, t, rows * MINI.PITCH)
		t, n = t - rows * step, n - rows
	end
end
-- How many buttons fill a row `long` pixels long that has `count` in the game. Close to it, but with no room left over.
local function Filling(long, count)
	return max(1, min(MINI.COLS, floor((long + 1) / Cell(max(MINI.LEAST, floor(long / count + 0.5))))))
end
-- One of the gryphons at the ends of the game's bars. right: the one on the right, mirrored. It keeps the edge that
-- touches the bar.
function M:Gryphon(l, b, r, t, right)
	local w, h = max(1, floor(self.w + 0.5)), t - b   -- from its real size, so both get the same
	local art
	for _, size in ipairs(MINI.GRYPHONS) do
		art = size
		if w <= size[3] + MINI.NEAR then break end
	end
	if math.abs(w - art[3]) <= MINI.NEAR then
		w = art[3]
		b = b + floor((h - art[4]) / 2 + 0.5)
		h = art[4]
	end
	if right then r = l + w else l = r - w end
	local tex = self:Fill(art, MINI.LIGHT, 1, 5, false, l, b, r, b + h)
	if tex and right then
		local s = MINI.SHEET
		tex:SetTexCoord((art[1] + art[3]) / s, art[1] / s, art[2] / s, (art[2] + art[4]) / s)
	end
end

local function Mana() return Theme.POWER[0] end
local function Yours()
	local kind = UnitPowerType("player")
	return not issecretvalue(kind) and Theme.POWER[kind] or Mana()
end
-- A face or a rim, `side` pixels across. col: its column (FACE, RING), for a size in CELLS. large: its index in LARGE,
-- for any other size.
function M:Round(col, large, color, sub, themed, l, b, side)
	local s, cell = MINI.SHEET, MINI.CELLS[side]
	local x, y, wide
	if cell then
		wide = cell[3]
		x, y = cell[1] + col * wide, cell[2] + MINI.ROWS * wide
	else
		wide = MINI.LARGE_SIDE
		x, y = MINI.LARGE[1] + large * wide, MINI.LARGE[2]
	end
	local tex = self:Region(sub, themed, l, b, l + side, b + side)
	tex:SetTexCoord(x / s, (x + wide) / s, y / s, (y + wide) / s)
	self:Paint(tex, color, 1, themed)
end
function M:Ring(color, l, b, side) self:Round(MINI.RING, MINI.LARGE_RING, color, 6, true, l, b, side) end
-- A unit frame: a face, a health bar and a thinner power bar. who: MINI.FACE. mate: which of the group, from 0.
-- themed: the health color is the theme's.
function M:Unit(l, b, r, t, who, health, themed, power, share, mate)
	local e, w, h = self.e, r - l, t - b
	local side = 0
	if h >= 7 * e then
		-- The large faces are too few to tell a group apart.
		side = min(h, floor(w * 0.42), mate and MINI.MOST or h)
		side = side > MINI.MOST and min(side, 2 * MINI.LARGE_SIDE) or side >= 6 and Cell(side) or 0
	end
	local inset = h >= 12 * e and e or 0
	local bl, br, bb, bt = l, r, b + inset, t - inset
	-- The bars go halfway under the face. A target's face is on the right.
	local right = who == "target"
	local cl, cr = l, r
	if side > 0 then
		if right then br, cr = r - floor(side / 2), r - side else bl, cl = l + floor(side / 2), l + side end
	end
	-- A group is many frames, so each has no shadow or rim.
	local rimmed = h >= 9 * e and not mate
	if rimmed then
		self:Flat(MINI.GROUND, MINI.SHADOW, 0, false, bl - e, bb - e, br + e, bt + e)
		self:Flat(Theme.skin.metal, MINI.RIM, 1, true, bl, bb, br, bt)
		self:Flat(MINI.GROUND, 0.94, 2, false, bl + e, bb + e, br - e, bt - e)
	else
		self:Flat(MINI.GROUND, 0.9, 2, false, bl, bb, br, bt)
	end
	cl, cr = max(cl, bl + e), min(cr, br - e)
	local room = bt - bb - 2 * e
	local foot = bb + e
	if room >= 4 * e then
		local thin = max(e, floor(room * 0.27 / e + 0.5) * e)
		self:Bar(power, 3, false, cl, foot, cr, foot + thin)
		foot = foot + thin + e
	elseif room >= 3 * e then
		self:Bar(power, 3, false, cl, foot, cr, foot + e)
		foot = foot + e
	end
	local top = bt - e
	local across = max(e, floor((cr - cl) * share + 0.5))
	self:Bar(health, 3, themed, cl, foot, cl + across, top)
	if top - foot >= 5 * e and cr - cl >= 16 * e then
		local wide = floor((cr - cl) * 0.6)
		local mid = foot + floor((top - foot) / (2 * e) + 0.5) * e
		self:Words(MINI.LIGHT, 0.9, 4, false, cl + 2 * e, cl + 2 * e + wide, mid + e)
	end
	if side > 0 then
		local fl, fb, at = right and r - side or l, b + floor((h - side) / 2), MINI.FACE[who]
		self:Round(mate and at + mate % MINI.MATES or at, at, MINI.LIGHT, 5, false, fl, fb, side)
		if rimmed then self:Ring(Theme.skin.metal, fl, fb, side) end
	end
end
-- One party member's frame, or a whole group cut into members.
function M:Group(l, b, r, t)
	local w, h = r - l, t - b
	local rows = h > 0.55 * w and max(1, floor(h / (0.3 * w) + 0.5)) or 1
	local cols = 1
	if w > 4 * h then cols = min(5, floor(w / (2.6 * h) + 0.5)) end
	rows = max(1, min(rows, 5, floor(h / (3 * self.e))))
	-- Whole pixels, so every member is the same size.
	local gap = self.e
	local cw, ch = floor((w + (cols > 1 and gap or 0)) / cols), floor((h + (rows > 1 and gap or 0)) / rows)
	local x0 = l + self:Lead(w, cols * cw - (cols > 1 and gap or 0), l)
	for i = 0, cols * rows - 1 do
		local x, y = x0 + (i % cols) * cw, t - floor(i / cols) * ch
		local n = self.mates
		self.mates = n + 1
		self:Unit(x, y - ch + (rows > 1 and gap or 0), x + cw - (cols > 1 and gap or 0), y, "group", UI.SCENE.health, false, Mana(),
			1 - (n * 3 % 5) * 0.09, n)
	end
end
-- heat: a threat meter, in the colors of danger with percents. A damage meter has class colors and names.
function M:Meter(l, b, r, t, heat)
	local e, s = self.e, MINI.SHEET
	local top = self:Titled(l, b, r, t, heat and C.bad)
	local area = heat and MINI.THREAT or MINI.METER
	local rows = min(area[4] / MINI.STEP, floor((top - b - e) / (MINI.STEP * e)))
	if rows < 1 then return end
	-- All the bars are one texture, widened to fit. Their height stays a texel a line.
	local tall, left, right = rows * MINI.STEP - 1, l + 2 * e, r - 2 * e
	local tex = self:Region(3, false, left, top - tall * e, right, top)
	-- Half a texel in at the ends: widened, they'd take color from what's beside them on the sheet.
	tex:SetTexCoord((area[1] + 0.5) / s, (area[1] + area[3] - 0.5) / s, area[2] / s, (area[2] + tall) / s)
	self:Paint(tex, MINI.LIGHT, 1)
	if heat then
		self:Text(MINI.NUMBERS, 0, MINI.LIGHT, 0.85, 4, false, left, right - e, top, tall, true)
	else
		self:Text(MINI.NAMES, 0, MINI.LIGHT, 0.85, 4, false, left + 2 * e, right - e, top, tall)
	end
end

-- The map, round if the look's minimap is. In a box taller than it's wide, the room left on top is its header.
function M:Map(l, b, r, t)
	local side, e = min(r - l, t - b), self.e
	local x = l + self:Lead(r - l, side, l)
	local y = b
	if t - b >= side + 4 * e then
		self:Flat(MINI.GROUND, 0.8, 0, false, l, b + side, r, t)
		self:Words(C.head, 1, 4, true, l + 3 * e, l + floor((r - l) * 0.6), t - floor((t - b - side) / 2))
	else
		y = b + t - b - side
	end
	local says = not self.game and UI.LookSays("minimap", self:Look())
	local round = self.game or says ~= nil and (says.face ~= nil or says.ringed ~= nil)
	local inset = round and max(e, floor(side / 16)) or 2 * e
	local land = self.land
	if not land then
		land = self.frame:CreateTexture(nil, "ARTWORK", nil, 3)
		self.land = land
		local at = UI.SCENE.map
		land:SetTexture(at.file, nil, nil, "TRILINEAR")
		land:SetTexCoord(at.left, at.right, at.top, at.bottom)
	end
	if round and not self.mask then
		self.mask = self.frame:CreateMaskTexture()
		self.mask:SetAllPoints(land)
		Shy.Load.Mask(self.mask, MINI.ROUND, "CLAMPTOBLACKADDITIVE")
	end
	if self.mask and self.round ~= round then
		self.round = round
		if round then land:AddMaskTexture(self.mask) else land:RemoveMaskTexture(self.mask) end
	end
	local px = self.px
	land:SetPoint("BOTTOMLEFT", (x + inset) * px, (y + inset) * px)
	land:SetSize((side - 2 * inset) * px, (side - 2 * inset) * px)
	land:SetVertexColor(1, 1, 1, self.alpha)
	land:Show()
	self.landed = true
	if round then
		self:Fill(MINI.MAPRIM, self.metal, 1, 4, true, x, y, x + side, y + side)
	else
		self:Flat(self.metal, 1, 1, true, x, y, x + side, y + side)
		self:Flat(MINI.GROUND, 1, 2, false, x + e, y + e, x + side - e, y + side - e)
	end
	-- You, in the middle.
	local cx, cy = x + floor(side / 2), y + floor(side / 2)
	self:Flat(C.head, 1, 6, true, cx - e, cy - e, cx + e, cy + e)
end

-- Rows of buffs, the first one full and the rest shorter. They start from the side of the screen they're nearer to.
function M:Buffs(l, b, r, t)
	local p = Cell(max(MINI.LEAST, min(self.h + 1, MINI.AURA * self.tall)))
	local gap = p < 10 and 1 or 2
	local cols = min(MINI.COLS, floor((r - l + gap) / p))
	local rows = floor((t - b + gap) / p)
	if cols < 1 or rows < 1 then return self:Flat(MINI.GROUND, 0.75, 0, false, l, b, r, t) end
	local right = (l + r) / 2 > self.middle
	for row = 0, min(rows, 3) - 1 do
		local n = max(1, ceil(cols * (1 - 0.35 * row)))
		self:Cells(right and r - n * p + gap or l, t - row * p, n, 1, p, 1)
	end
end
function M:Cooldowns(l, b, r, t)
	local e = self.e
	self:Panel(l, b, r, t)
	local w, h = r - l - 2 * e, t - b - 2 * e
	local p = Cell(max(MINI.LEAST, min(h + 1, MINI.GEM * self.tall)))
	local gap = p < 10 and 1 or 2
	local cols, rows = min(MINI.COLS, floor((w + gap) / p)), min(MINI.ROWS, floor((h + gap) / p))
	if cols < 1 or rows < 1 then return end
	self:Cells(l + e + self:Lead(w, cols * p - gap, l + e), t - e - floor((h - rows * p + gap) / 2), cols, rows, p, 3)
end

-- What each kind of piece looks like: function(mini, l, b, r, t, opts), in pixels. mini.w, mini.h: the piece's size
-- before it was put on whole ones.
MINI.DRAW = {
	bars = function(m, l, b, r, t) m:Slots(l, b, r, t, 12) end,
	pet = function(m, l, b, r, t) m:Slots(l, b, r, t, 10) end,
	you = function(m, l, b, r, t) m:Unit(l, b, r, t, "you", UI.SCENE.health, false, Yours(), 0.92) end,
	target = function(m, l, b, r, t) m:Unit(l, b, r, t, "target", C.bad, true, Mana(), 0.7) end,
	focus = function(m, l, b, r, t) m:Unit(l, b, r, t, "focus", C.alert, true, Mana(), 0.8) end,
	group = function(m, l, b, r, t) m:Group(l, b, r, t) end,
	chat = function(m, l, b, r, t)
		m:Panel(l, b, r, t)
		local e, tabs = m.e, MINI.TABS[4]
		local n = floor((t - b - 3 * e) / (MINI.PITCH * e))
		if n >= 4 then
			m:Text(MINI.TABS, 0, MINI.LIGHT, 1, 3, false, l + e, r - e, t - e, tabs)
			n = floor((t - b - (tabs + 3) * e) / (MINI.PITCH * e))
		end
		-- Chat fills from the bottom.
		local most = MINI.CHAT[4] / MINI.PITCH
		local foot = b + 2 * e
		while n > 0 do
			local rows = min(n, most)
			local top = foot + rows * MINI.PITCH * e
			m:Text(MINI.CHAT, 0, MINI.LIGHT, 1, 4, false, l + 2 * e, r - 2 * e, top, rows * MINI.PITCH)
			foot, n = top, n - rows
		end
	end,
	meter = function(m, l, b, r, t) m:Meter(l, b, r, t) end,
	threat = function(m, l, b, r, t) m:Meter(l, b, r, t, true) end,
	quests = function(m, l, b, r, t)
		local e = m.e
		m:Quests(l + 3 * e, b + e, r - 2 * e, m:Titled(l, b, r, t, nil, m.game))
	end,
	-- The long strip under the game's bars, with the experience bar along its top. A cap, the gryphon, is at each end.
	strip = function(m, l, b, r, t)
		m:Flat(MINI.GROUND, 0.92, -1, false, l, b, r, t)
		m:Flat(MINI.BRONZE, 0.8, 2, true, l, t - m.e, r, t)
	end,
	cap = function(m, l, b, r, t, opts) m:Gryphon(l, b, r, t, opts ~= nil and opts.side == "right") end,
	menu = function(m, l, b, r, t) m:Slots(l, b, r, t, Filling(max(m.w, m.h), MINI.MENU), true) end,
	bags = function(m, l, b, r, t) m:Slots(l, b, r, t, Filling(max(m.w, m.h), MINI.BAGS), true) end,
	guide = function(m, l, b, r, t)
		local e = m.e
		m:Panel(l, b, r, t)
		-- The next step on top: its arrow in a ring, a title and a line under it. Your quests come after it.
		local h = min(t - b, 15 * e)
		local side = Cell(min(h - 4 * e, 11 * e))
		local x, mid = l + 3 * e, t - floor(h / 2)
		if h >= 9 * e then
			m:Ring(C.head, x, mid - floor(side / 2), side)
			local cx, half = x + floor(side / 2), max(1, floor(side / 6))
			m:Flat(C.head, 1, 5, true, cx - half, mid - half, cx + half, mid + half)
			x = x + side + 2 * e
		end
		m:Words(C.head, 1, 4, true, x, r - 4 * e, mid + 2 * e)
		if h >= 7 * e then m:Words(MINI.LIGHT, 0.6, 4, false, x, x + floor((r - x) * 0.6), mid - e) end
		m:Quests(l + 3 * e, b + e, r - 2 * e, t - h - 2 * e)
	end,
	map = function(m, l, b, r, t) m:Map(l, b, r, t) end,
	buffs = function(m, l, b, r, t) m:Buffs(l, b, r, t) end,
	cooldowns = function(m, l, b, r, t) m:Cooldowns(l, b, r, t) end,
	xp = function(m, l, b, r, t, opts)
		m:Flat(MINI.GROUND, 0.85, 0, false, l, b, r, t)
		local share, e = opts and opts.share or 1, t - b >= 4 * m.e and m.e or 0
		if share > 0 then m:Bar(Theme.Accent, 1, true, l + e, b + e, l + e + max(1, floor((r - l - 2 * e) * share)), t - e) end
	end,
	window = function(m, l, b, r, t)
		local w, h, e = r - l, t - b, m.e
		if min(w, h) < 3 * e then return m:Flat(MINI.GROUND, 0.75, 0, false, l, b, r, t) end
		local long = max(m.w / m.h, m.h / m.w)
		if long >= MINI.LONG then return m:Slots(l, b, r, t, max(1, min(MINI.COLS, floor(long + 0.5))), true) end
		m:Titled(l, b, r, t)
	end,
}
MINI.DRAW.sides, MINI.DRAW.deck = MINI.DRAW.bars, MINI.DRAW.quests

function M:Look() return self.look and self.look() or nil end

local function Rewind(pools)
	for _, pool in pairs(pools) do pool.n = 0 end
end
local function Trim(pools)
	for _, pool in pairs(pools) do
		for i = pool.n + 1, #pool do pool[i]:Hide() end
	end
end

function M:Begin(w, h)
	-- px: one pixel of your monitor, in the host's units. e: the thinnest line, in pixels.
	local px = PixelUtil.GetNearestPixelSize(1, self.frame:GetEffectiveScale(), 1)
	self.px, self.e = px, max(1, floor(w / px / MINI.WIDE + 0.5))
	self.middle, self.tall = w / px / 2, h / px
	self.seed, self.said, self.mates, self.alpha, self.count, self.landed, self.bar.l = 0, 0, 0, 1, 0, false, nil
	Rewind(self.plain)
	Rewind(self.themed)
	if w == self.wide and h == self.high and px == self.at then return end
	self.wide, self.high, self.at = w, h, px
	-- The scene is cut from its middle, one texel a pixel where it's large enough. SCENE_LEAST keeps the cliffs in.
	local across, down = MINI.SCENE_WIDE, MINI.SCENE_TALL
	local cut = min(max(w / px, MINI.SCENE_LEAST), down * w / h, across)
	local u, v = cut / across / 2, cut * h / w / down / 2
	self.scene:SetTexCoord(0.5 - u, 0.5 + u, 0.5 - v, 0.5 + v)
end
function M:Put(kind, l, b, r, t, opts)
	self.count = self.count + 1
	self.alpha = opts and ((opts.outline and MINI.OUTLINE or opts.faint and MINI.FAINT or 1) * (opts.small and MINI.SMALL or 1)) or 1
	self.game = opts ~= nil and opts.game == true
	self.metal = self.game and MINI.BRONZE or Theme.skin.metal
	local px = self.px
	self.w, self.h, self.top = max(1, (r - l) / px), max(1, (t - b) / px), t / px
	l, b, r, t = floor(l / px + 0.5), floor(b / px + 0.5), floor(r / px + 0.5), floor(t / px + 0.5)
	if r <= l then r = l + 1 end
	if t <= b then t = b + 1 end;
	(MINI.DRAW[kind] or MINI.DRAW.window)(self, l, b, r, t, opts)
	if opts and opts.added then
		self.alpha = 1
		self:Edge(C.alert, l, b, r, t)
	end
end
function M:Done()
	Trim(self.plain)
	Trim(self.themed)
	if self.land and not self.landed then self.land:Hide() end
end

function UI.MiniScreen(host, look)
	local frame = CreateFrame("Frame", nil, host)
	frame:SetAllPoints()
	local m = setmetatable({ frame = frame, look = look, plain = {}, themed = {}, bar = {} }, M)
	m.scene = frame:CreateTexture(nil, "BACKGROUND")
	m.scene:SetAllPoints()
	UI.Mipped(m.scene, MINI.SCENE, "CLAMP", "CLAMP")
	return m
end
