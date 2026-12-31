-- The numbers: pooled texts animated in lanes. A lane is an anchor point that Where.lua places.
-- Hits fly off into rows and hold still to be read. Crits slam in with a burst. Heals and gains float up.
-- The killing blow gets struck again (S.Final).
-- Nothing here measures text. Regions anchored to nameplates are restricted, so line height comes from font size.
-- Amounts may be secret. S.Add passes them to SetFormattedText unread.

local ADDON, ns = ...
local UI, B, Theme = Shy.UI, Shy.Brand, Shy.Theme
local Burst = ns.Burst
local max, min, floor, ceil, exp, cos, sin = math.max, math.min, math.floor, math.ceil, math.exp, math.cos, math.sin
local TURN = 2 * math.pi

local S = {}
ns.Stage = S

S.SIZE = 18           -- font size of a plain hit at 100%
-- size is relative to a hit, never under 0.9 so it stays readable. life is in seconds. pop is the arrival scale,
-- sprung back to 1 (`tau` is the spring's decay in seconds, `hz` its swing). flash is seconds cooling from white,
-- with a `glow` alpha behind. hold is seconds still before rising. shake is in font sizes. slam lands with a burst.
S.KIND = {
	hit    = { size = 1,    life = 1.25, pop = 1.70, tau = 0.030, hz = 6, flash = 0.12, glow = 0.30 },
	crit   = { size = 2.0,  life = 2.00, pop = 2.60, tau = 0.040, hz = 5, flash = 0.40, glow = 0.60, hold = 0.50, shake = 0.11, slam = true },
	glance = { size = 0.90, life = 1.00, pop = 1.30, tau = 0.028, hz = 6 },
	word   = { size = 0.90, life = 0.95, pop = 1.25, tau = 0.028, hz = 6 },
	-- Gains swell from `pop` and rise `rise`. `note` is the dimmer kind for coin, reputation, skill and honor.
	-- Both use the smallest size and sit above every hit, clear of where a crit lands (S.Landing).
	gain   = { size = 0.90, life = 1.40, pop = 0.60, tau = 0.05, hz = 3.5, flash = 0.30, glow = 0.45, rise = 26, gain = true },
	note   = { size = 0.90, life = 1.40, pop = 0.60, tau = 0.05, hz = 3.5, flash = 0.30, glow = 0.35, rise = 26, gain = true },
}
-- Calm motion: crit size, and the share of the arrival pop it keeps.
local CALM = { crit = 1.55, pop = 0.35 }

local LINE = 1.1      -- line height, in font sizes
local IN = 0.04       -- fade-in seconds of a number that doesn't strike
local OUT = 0.35      -- share of life spent fading out
local SETTLE = 5.5    -- a spring is at rest after this many of its `tau`
local FOLLOW = 28     -- how fast a stacked number moves to its new slot
local MOST = 6        -- numbers per lane; past that the oldest fades in HURRY seconds
local HURRY = 0.18
local TAIL = 0.72     -- healer name size, relative to its number
local TAIL_GAP = 4
local THICK = 26      -- from this font size the outline is the thick one
-- Positions snap to 1/FINE of a unit, about a sixth of a screen pixel.
-- A number gets a new SetPoint only when it moves a step, so a still or creeping number costs nothing.
local FINE = 8

-- A fanning lane shows one hit per row, so numbers never overlap. Rows are `pitch` font sizes apart, set `out`
-- from the anchor by row, plus `mid` in a centered lane. A row frees once its number is `free` through fading.
-- With more than `busy` numbers up, the older ones leave within `hurry`, so a flurry stays short.
-- When every row is taken, the newcomer's row is cleared within `bump`.
local ROWS = { most = 4, pitch = 1.3, mid = 12, free = 0.8, busy = 3, hurry = 0.3, bump = 0.1,
	out = { 24, 34, 28, 38 } }
-- Hits fly out along their row from `start` of the way, mostly in the first tenth of a second (`quick`).
-- Fading, they sink. Damage to you falls instead.
local FLY = { start = 0.3, quick = 16, sink = 6, fall = 18, there = 0.45 }   -- `there`: seconds until it arrives
-- Heals and gains fade in, swelling up from under their size (`deep` for a crit heal), and float up `rise`.
-- They stack in a column with the newest at the bottom, so a later one never rises into an earlier one.
-- A heal cools from white over `flash` seconds with a `glow` behind it.
local FLOAT = { rise = 15, pop = 0.72, deep = 0.55, tau = 0.05, hz = 3.5, fadeIn = 0.09, life = 1.25, flash = 0.35, glow = 0.45 }
-- How far a stacked number climbs over its life.
local RISE, SLAM_RISE = 26, 18
-- Seconds to settle, side and vertical frequency, vertical share, and the smallest shake worth drawing.
-- Damage to you shakes too (`hurt`, in font sizes), and a crushing blow by `more`.
local SHAKE = { tau = 0.07, hz = 19, hzUp = 27, up = 0.5, least = 0.25, hurt = 0.14, more = 1.3 }
-- Size in font sizes, and how far it spreads as it fades.
local GLOW = { w = 4.4, h = 2.6, from = 0.55, grows = 0.75 }
-- A number that landed within `within` seconds before the kill is struck again. It leaps by `pop` and grows by
-- `grow` (`slam` if it's a crit already). It's white for `flash` seconds with a `glow`, shakes, and stays `stay` more.
local KILL = { within = 0.6, pop = 1.75, grow = 1.7, slam = 1.25, tau = 0.045, hz = 4.5, flash = 0.5, glow = 0.7, shake = 0.2, stay = 1.5 }
-- How much longer or shorter a number lives when it's bigger or smaller than usual.
local WEIGH = { least = 0.9, most = 1.15 }
-- Frame level over the parent. Gains sit above every hit, so a crit never covers them.
local LAYER = { blow = 1, gain = 20 }

local FOOT = { LEFT = "BOTTOMLEFT", RIGHT = "BOTTOMRIGHT", CENTER = "BOTTOM" }

-- Default parent for numbers: above the world and nameplates, below windows.
local stage = CreateFrame("Frame", nil, UIParent)
stage:SetAllPoints()
stage:SetFrameStrata("LOW")
S.frame = stage
-- Never hidden, so OnUpdate always runs.
local driver = CreateFrame("Frame")
S.driver = driver

local pool = {}
local lanes = {}      -- lanes with live numbers
S.lanes = lanes

-- Font objects cached per lettering and size. Numbers and game words use the theme's lettering when it's on.
-- A player's name never does.
local fonts = {}

local function FontOf(size, plain)
	local shown = (not plain and ns.T.db.lettering) and Theme.FontShown() or "plain"
	local set = fonts[shown]
	if not set then
		set = {}
		fonts[shown] = set
	end
	local font = set[size]
	if not font then
		local flags = size >= THICK and "THICKOUTLINE" or "OUTLINE"
		if shown == "plain" then
			font = UI.NameFont(size, flags)
		else
			local files, face = Theme.FontFiles(shown, size)
			font = UI.NameFont(size, flags, files, face)
		end
		set[size] = font
	end
	return font
end

-- `plain` skips the theme's lettering.
function S.Face(fontString, size, plain)
	local font = FontOf(size, plain)
	if fontString.shyFont == font then return end
	fontString.shyFont = font
	fontString:SetFontObject(font)
	local deep = size >= THICK and 2 or 1
	fontString:SetShadowColor(0, 0, 0, 1)
	fontString:SetShadowOffset(deep, -deep)
end
local Face = S.Face

local function NewEntry()
	local e = CreateFrame("Frame", nil, stage)
	e:SetSize(1, 1)
	e.text = e:CreateFontString(nil, "OVERLAY")
	e.text:SetWordWrap(false)
	e.tail = e:CreateFontString(nil, "OVERLAY")
	e.tail:SetWordWrap(false)
	e.glow = e:CreateTexture(nil, "BACKGROUND")
	e.glow:SetTexture(B.GLOW)
	e.glow:SetBlendMode("ADD")
	e.glow:SetPoint("CENTER", e.text, "CENTER", 0, 0)
	e.glow:Hide()
	return e
end

local function Release(e)
	if Burst then Burst.Stop(e) end
	e.lane = nil
	e:Hide()
	e:ClearAllPoints()
	pool[#pool + 1] = e
end

-- Built before the first fight so its first hits create nothing: pooled numbers, a few bursts, and the font for every
-- size each kind takes at each scale given, calm or not, plus the healer name after it.
local READY, BURSTS = 14, 5
function S.Warm(...)
	for _ = #pool + 1, READY do Release(NewEntry()) end
	if Burst and ns.T.db.motion ~= "calm" then Burst.Warm(BURSTS) end   -- calm never bursts
	for i = 1, select("#", ...) do
		local grow = select(i, ...)
		if type(grow) == "number" and grow > 0 then
			for _, def in pairs(S.KIND) do
				for calm = 0, 1 do
					local size = max(6, floor(S.SIZE * ((calm == 1 and def.slam) and CALM.crit or def.size) * grow + 0.5))
					FontOf(size)
					FontOf(max(6, floor(size * TAIL + 0.5)), true)
				end
			end
		end
	end
end

-- A scale sprung from `pop` back to 1. It overshoots a little, then settles.
local function Spring(pop, tau, hz, t)
	return 1 + (pop - 1) * exp(-t / tau) * cos(TURN * hz * t)
end

-- Where a number with a row sits from its lane's anchor, `t` seconds in.
local function Flight(e, t)
	local x, y = e.sx, e.sy
	if e.move == "fly" and t < FLY.there then x = x * (FLY.start + (1 - FLY.start) * (1 - exp(-FLY.quick * t))) end
	if t > e.sinks then
		local w = (t - e.sinks) / e.fade
		y = y - e.drop * w * w * w
	end
	return x, y
end

-- Finds the lowest `need` free rows on a lane's side, or the ones free soonest.
-- Returns the first row, the side's rows (row -> when it frees), and whether they were still taken.
local function Row(lane, side, need, now)
	local taken = side < 0 and lane.left or lane.right
	if not taken then
		taken = {}
		if side < 0 then lane.left = taken else lane.right = taken end
	end
	local best, soonest
	for r = 1, ROWS.most - need + 1 do
		local latest = 0
		for k = r, r + need - 1 do
			local t = taken[k]
			if t and t > latest then latest = t end
		end
		if latest <= now then return r, taken end
		if not soonest or latest < soonest then best, soonest = r, latest end
	end
	return best, taken, true
end

-- Reserves its rows until it has mostly faded. Called again when its life changes.
local function Hold(e)
	if not e.rows then return end
	local frees = e.born + e.life - e.fade * (1 - ROWS.free)
	for k = e.row, e.row + e.need - 1 do e.rows[k] = frees end
end

-- Makes a number leave within `within` seconds. The killing blow keeps its time.
local function Leave(e, now, within)
	local t = now - e.born
	if e.final or e.life <= t + within then return end
	e.life, e.fade = t + within, within
	e.sinks = e.life - within
	Hold(e)
end

local function Lit(e, bright)
	e.lit, e.bright = true, bright
	e.wide = e.size * e.rest
	e.glow:SetSize(e.wide * GLOW.w * GLOW.from, e.wide * GLOW.h * GLOW.from)
	e.glow:SetVertexColor(e.r, e.g, e.b)
	e.glow:SetAlpha(bright)
	e.glow:Show()
end

-- Scale, color and glow while a number arrives, or while the killing blow is struck again.
local function Arrive(e, t, now)
	local done = t >= e.snap
	local s = done and 1 or Spring(e.pop, e.tau, e.hz, t)
	if e.again then
		local u = now - e.again
		if u < KILL.tau * SETTLE then
			s = s * Spring(KILL.pop, KILL.tau, KILL.hz, u)
			done = false
		else
			e.again = nil
		end
	end
	s = s * e.rest
	if s ~= e.scale then
		e.scale = s
		e.text:SetTextScale(s)
	end
	if e.flash then
		local f = (now - e.hot) / e.flash
		if f >= 1 then
			e.flash = nil
			e.text:SetTextColor(e.r, e.g, e.b)
			if e.lit then
				e.lit = false
				e.glow:Hide()
			end
		else
			done = false
			e.text:SetTextColor(1 + (e.r - 1) * f, 1 + (e.g - 1) * f, 1 + (e.b - 1) * f)
			if e.lit then
				local q = 1 - f
				local wide = GLOW.from + GLOW.grows * (1 - q * q)
				e.glow:SetAlpha(e.bright * q * q)
				e.glow:SetSize(e.wide * GLOW.w * wide, e.wide * GLOW.h * wide)
			end
		end
	end
	e.settled = done
end

local function Step(_, dt)
	local now = GetTime()
	local follow = min(1, dt * FOLLOW)
	for i = #lanes, 1, -1 do
		local lane = lanes[i]
		local list = lane.list
		local to, rel, lx, ly = lane.to, lane.rel, lane.x, lane.y
		local over   -- top of the stacked number below this one
		for j = #list, 1, -1 do   -- newest first
			local e = list[j]
			local t = now - e.born
			if t >= e.life then
				table.remove(list, j)
				Release(e)
			else
				local x, y = 0, nil
				if e.move then
					x, y = Flight(e, t)
				else
					local v = t > e.hold and min(1, (t - e.hold) / (e.span - e.hold)) or 0
					local want = e.rise * (1 - (1 - v) * (1 - v))
					if over and want < over then want = over end
					y = e.y
					if e.fresh then
						y, e.fresh = want, false
					elseif y ~= want then
						y = y + (want - y) * follow
					end
					over = want + e.height
					e.y = y
				end
				if e.shake then
					local u = t - e.lands
					if u >= 0 then
						local far = e.shake * exp(-u / SHAKE.tau)
						if far < SHAKE.least then
							e.shake = nil
						else
							x = x + far * sin(TURN * SHAKE.hz * u)
							y = y + far * SHAKE.up * sin(TURN * SHAKE.hzUp * u + 1)
						end
					end
				end
				e.ox, e.oy = x, y
				-- SetPoint replaces the one point, so it's only called on a move. Alpha too, only on a change.
				x, y = floor((lx + x) * FINE + 0.5) / FINE, floor((ly + y) * FINE + 0.5) / FINE
				if e.px ~= x or e.py ~= y or e.to ~= to or e.rel ~= rel then
					e.px, e.py, e.to, e.rel = x, y, to, rel
					e:SetPoint("CENTER", to, rel, x, y)
				end
				local alpha = (e.life - t) / e.fade
				if e.fadeIn then
					local coming = t / e.fadeIn
					if coming < alpha then alpha = coming end
				end
				if alpha > 1 then alpha = 1 elseif alpha < 0 then alpha = 0 end
				if alpha ~= e.alpha then
					e.alpha = alpha
					e:SetAlpha(alpha)
				end
				if not e.settled then Arrive(e, t, now) end
				if e.bursts and not Burst.Step(e, now) then e.bursts = false end
			end
		end
		if #list == 0 then
			lane.live = false
			table.remove(lanes, i)
		end
	end
	if #lanes == 0 then driver:SetScript("OnUpdate", nil) end
end
local Stepped = Shy.Clocked("hits: the numbers, a frame", Step)

-- Lane fields, set by the owner at any time. to, rel, x, y: the anchor. justify: "LEFT", "RIGHT" or "CENTER".
-- fan: -1 rows to the left, 1 to the right, 0 alternating, nil one stepped column. Heals and gains are always a column.
-- tone: "deal", "hurt", "heal" or "gain", default "deal". parent defaults to the stage. scale multiplies the size.
function S.Lane(tone)
	return { list = {}, x = 0, y = 0, justify = "CENTER", scale = 1, turn = 0, tone = tone }
end

-- Adds a number. kind is a key of S.KIND. grow is its size beside others of its kind (nil for 1).
-- pattern and values work as in string.format. Returns the entry for S.Tail, or nil when the lane has no anchor.
function S.Add(lane, kind, grow, r, g, b, pattern, ...)
	if not lane.to then return nil end
	local def = S.KIND[kind]
	local calm = ns.T.db.motion == "calm"
	local scale = ns.T.db.size * lane.scale
	local size = max(6, floor(S.SIZE * ((calm and def.slam) and CALM.crit or def.size) * scale + 0.5))
	local rest = grow or 1
	local tone = lane.tone or "deal"
	local heal = tone == "heal" or tone == "gain"   -- these fade in and float
	local now = GetTime()
	local e = table.remove(pool) or NewEntry()
	local parent = lane.parent or stage
	e:SetParent(parent)
	e:SetFrameLevel(parent:GetFrameLevel() + (tone == "gain" and LAYER.gain or LAYER.blow))
	e.lane, e.def, e.kind, e.size, e.rest = lane, def, kind, size, rest
	e.height = size * LINE * rest
	e.r, e.g, e.b = r, g, b
	e.y, e.ox, e.oy, e.fresh, e.settled, e.again, e.final, e.guess = 0, 0, 0, true, false, nil, false, nil
	e.pop, e.tau, e.hz = def.pop, def.tau, def.hz
	e.flash, e.hot = def.flash, now
	e.hold, e.shake, e.fadeIn, e.move, e.rows, e.bursts = 0, nil, nil, nil, nil, false
	local life = def.life * max(WEIGH.least, min(WEIGH.most, rest))

	local rows = not calm and lane.fan ~= nil
	if calm then
		e.pop, e.fadeIn = 1 + (def.pop - 1) * CALM.pop, IN
		if not def.slam then e.flash = nil end
	elseif heal then
		e.fadeIn = FLOAT.fadeIn
		if tone == "heal" and not def.slam then e.flash = FLOAT.flash end
		e.pop, e.tau, e.hz = def.slam and FLOAT.deep or def.gain and def.pop or FLOAT.pop, FLOAT.tau, FLOAT.hz
		life = life * FLOAT.life
	elseif rows and not def.slam then
		e.move = "fly"
		if tone == "hurt" and kind ~= "word" then e.shake = SHAKE.hurt * size end
	else
		if rows then e.move = "land" else e.hold = def.hold or 0 end
		if def.shake then e.shake = def.shake * size * (tone == "hurt" and SHAKE.more or 1) end
	end
	e.born, e.life, e.span, e.fade = now, life, life, life * OUT
	e.sinks = life - e.fade
	e.snap, e.lands = e.tau * SETTLE, 1 / (4 * e.hz)

	if e.move then
		lane.turn = lane.turn + 1
		local side = lane.fan
		if side == 0 then side = lane.turn % 2 == 0 and 1 or -1 end
		local pitch = S.SIZE * ROWS.pitch * scale
		e.need = max(1, min(ROWS.most, ceil(e.height / pitch - 0.15)))
		local crowded
		e.row, e.rows, crowded = Row(lane, side, e.need, now)
		if crowded then
			-- Anything still in those rows makes way.
			for _, other in ipairs(lane.list) do
				if other.rows == e.rows and other.row < e.row + e.need and other.row + other.need > e.row then Leave(other, now, ROWS.bump) end
			end
		end
		local out = ROWS.out[e.row] + (lane.justify == "CENTER" and ROWS.mid or 0)
		e.sx, e.sy = side * out * scale, (e.row - 1) * pitch
		e.drop = (tone == "hurt" and FLY.fall or FLY.sink) * scale
		Hold(e)
		e.ox, e.oy = e.move == "fly" and e.sx * FLY.start or e.sx, e.sy
	elseif heal and not calm then
		e.rise = (def.rise or FLOAT.rise) * scale
	else
		e.rise = ((def.slam and not calm) and SLAM_RISE or RISE) * scale
	end

	local text = e.text
	Face(text, size)
	if e.justify ~= lane.justify then
		e.justify = lane.justify
		text:ClearAllPoints()
		text:SetPoint(FOOT[lane.justify], e, "CENTER", 0, 0)
	end
	text:SetFormattedText(pattern, ...)
	if e.flash then text:SetTextColor(1, 1, 1) else text:SetTextColor(r, g, b) end
	e.scale = rest * e.pop
	text:SetTextScale(e.scale)
	e.tail:Hide()
	if e.flash and not calm then
		local mends = tone == "heal"
		Lit(e, (mends and not def.slam) and FLOAT.glow or def.glow)
		-- A crit bursts as it lands. A crit heal blooms with a pillar. A heal at least your usual size sends up motes.
		if Burst and def.slam then
			Burst.Play(e, heal and "bloom" or "crit", r, g, b, heal and 0 or e.lands)
			e.bursts = true
		elseif Burst and mends and rest >= 1 then
			Burst.Play(e, "mend", r, g, b)
			e.bursts = true
		end
	else
		e.lit = false
		e.glow:Hide()
	end
	e.px, e.py = floor((lane.x + e.ox) * FINE + 0.5) / FINE, floor((lane.y + e.oy) * FINE + 0.5) / FINE
	e.to, e.rel = lane.to, lane.rel
	e:SetPoint("CENTER", e.to, e.rel, e.px, e.py)
	-- A hit shows at once. Only heals and gains fade in.
	e.alpha = e.fadeIn and 0 or 1
	e:SetAlpha(e.alpha)
	e:Show()

	local list = lane.list
	list[#list + 1] = e
	-- Too many up, so the oldest leaves. The killing blow stays.
	local old = list[#list - (e.move and ROWS.busy or MOST)]
	if old then Leave(old, now, e.move and ROWS.hurry or HURRY) end
	if not lane.live then
		lane.live = true
		lanes[#lanes + 1] = lane
	end
	driver:SetScript("OnUpdate", Stepped)
	return e
end

-- How tall the killing blow stands where a crit lands. Kill gains rise above it.
function S.Landing(scale)
	return S.SIZE * S.KIND.crit.size * KILL.slam * scale
end

-- Smaller text after a number, like the healer's name. It goes before the number in a right-justified lane.
function S.Tail(e, r, g, b, pattern, ...)
	if not e or not e.lane then return end   -- already released
	local tail = e.tail
	Face(tail, max(6, floor(e.size * TAIL + 0.5)), true)
	tail:ClearAllPoints()
	if e.lane.justify == "RIGHT" then
		tail:SetPoint("BOTTOMRIGHT", e.text, "BOTTOMLEFT", -TAIL_GAP, 1)
	else
		tail:SetPoint("BOTTOMLEFT", e.text, "BOTTOMRIGHT", TAIL_GAP, 1)
	end
	tail:SetFormattedText(pattern, ...)
	tail:SetTextColor(r, g, b)
	tail:Show()
end

-- Strikes the killing blow again: the newest number in the given lanes, if it only just landed.
-- It leaps, grows, flashes white and bursts, then stays longer. Returns it, or nil. A number with `guess` set by its owner
-- may be another player's, so it's never the one.
function S.Final(...)
	if ns.T.db.motion == "calm" then return nil end
	local now, e = GetTime(), nil
	for i = 1, select("#", ...) do
		local lane = select(i, ...)
		local list = lane and lane.list
		-- The newest hit. A dodge after it doesn't count.
		for j = list and #list or 0, 1, -1 do
			local one = list[j]
			if now - one.born > KILL.within or one.final then break end
			if one.kind ~= "word" and not one.guess then
				if not e or one.born > e.born then e = one end
				break
			end
		end
	end
	if not e then return nil end
	local t = now - e.born
	local grow = e.def.slam and KILL.slam or KILL.grow
	e.again, e.settled, e.final = now, false, true
	e.rest = e.rest * grow
	e.flash, e.hot = KILL.flash, now
	e.shake, e.lands = KILL.shake * e.size * grow, t
	e.life = max(e.life, t + KILL.stay)
	e.span, e.sinks = e.life, e.life - e.fade
	if e.rows then
		e.height = e.height * grow
		e.need = max(e.need, min(ROWS.most - e.row + 1, ceil(e.height / (S.SIZE * ROWS.pitch * ns.T.db.size * e.lane.scale) - 0.15)))
		Hold(e)
	end
	e.text:SetTextColor(1, 1, 1)
	Lit(e, KILL.glow)
	if Burst then
		Burst.Play(e, e.def.slam and "slain" or "kill", e.r, e.g, e.b, 0, e.size * grow)
		e.bursts = true
	end
	Arrive(e, t, now)   -- in the frame the unit died, not the next
	return e
end

-- The lane's anchor is going away, like a nameplate losing its unit. Live numbers carry on.
-- It moves to the screen if the newest number can be measured, which on a nameplate it usually can't.
-- Otherwise it moves to the fallback `to`, `rel`, x, y when given.
function S.Detach(lane, to, rel, x, y)
	local newest = lane.list[#lane.list]
	if not newest then
		-- Nothing up yet. Use the fallback for what's still to come, like a kill's gains.
		if to then lane.to, lane.rel, lane.x, lane.y = to, rel, x, y end
		return
	end
	local ok, cx, cy = pcall(newest.GetCenter, newest)
	if ok and cx ~= nil and cy ~= nil and not issecretvalue(cx) and not issecretvalue(cy) then
		-- The number's position less how far it has traveled.
		lane.to, lane.rel, lane.x, lane.y = UIParent, "BOTTOMLEFT", cx - newest.ox, cy - newest.oy
	elseif to then
		lane.to, lane.rel, lane.x, lane.y = to, rel, x, y
	end
end

function S.Clear()
	for i = #lanes, 1, -1 do
		local lane = lanes[i]
		for j = #lane.list, 1, -1 do Release(table.remove(lane.list, j)) end
		lane.left, lane.right = nil, nil
		lane.live = false
		lanes[i] = nil
	end
	driver:SetScript("OnUpdate", nil)
end

function S.Count()
	local n = 0
	for _, lane in ipairs(lanes) do n = n + #lane.list end
	return n
end
