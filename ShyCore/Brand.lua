-- Shy.Brand: the names, and the animated titles, emblems, lines and login splash.
--
--   B.Name("Tip")                     -> "ShyTip" with "Shy" in the accent's colors and the rest white
--   B.Name()                          -> "ShyUI", the name of the whole set
--   B.Plain("Tip"), B.Plain()         -> the same names without color codes
--   B.FAMILY, B.STEM, B.OLD           -> "ShyUI", "Shy", and what the set was called before
--   B.LINE                            -> the tagline
--   B.Gradient(text)                  -> the text with color codes running from dark to light accent
--   B.Ramp(u)                         -> r, g, b of the accent: 0 dark, 0.5 the accent, 1 light
--   B.Cycle(t)                        -> Ramp going up and back down once for each 1 in t
--   B.Icon(path, size)                -> inline icon markup in the accent color
--   B.Chat(text)                      -> "«ShyUI» text", for a chat message an addon sends by itself
--   B.Lit(msg)                        -> that message with our icon and colored name, or nil if it isn't one
--   B.GetFont()                       -> the display font
--   B.CreateTitle(parent, "Tip", 32)  -> an animated title
--   B.CreateEmblem(parent, icon, 64)  -> an icon with a pulsing glow and a sheen
--   B.CreateLine(parent, w, h, segments, solid)   -> an animated accent line, tapered unless `solid`. Anchor both
--                                        ends to stretch it.
--   B.ShowSplash(), B.SplashIn(delay) -> shows the login splash, now or in `delay` seconds
--   B.Splashing()                     -> whether it's showing or about to. SHY_SPLASH_OVER fires when it ends
--
-- The animated ones follow an accent change. Text from B.Name doesn't: set it again on "SHY_THEME" (UI.Themed).

local B = {}
Shy.Brand = B
local Theme = Shy.Theme

-- White, to be tinted.
B.GLOW = Shy.MEDIA .. "Glow"      -- soft and round
B.SHEEN = Shy.MEDIA .. "Sheen"    -- a slanted band

B.titles, B.emblems, B.lines = {}, {}, {}

local floor, abs, sin, pi, max, min = math.floor, math.abs, math.sin, math.pi, math.max, math.min
local format, concat = string.format, table.concat
local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"

local ICE = Theme.light   -- the near-white a letter or line turns when fully lit
local Ramp = Theme.Ramp
B.Ramp = Ramp

function B.Cycle(t)
	local u = t % 1
	return Ramp(u < 0.5 and u * 2 or (1 - u) * 2)
end

local function Hex(r, g, b)
	return format("%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

-- Text helpers

function B.Gradient(text)
	local chars = {}
	for ch in text:gmatch(UTF8_CHAR) do chars[#chars + 1] = ch end
	local out = {}
	for i, ch in ipairs(chars) do
		out[i] = "|cff" .. Hex(Ramp((i - 1) / max(1, #chars - 1))) .. ch .. "|r"
	end
	return concat(out)
end

-- Names. Don't write them out in other files.
B.STEM = "Shy"                 -- the colored part of every name
local FAMILY_SUFFIX = "UI"
B.FAMILY = B.STEM .. FAMILY_SUFFIX
B.LINE = "The All-in-One UI for WoW Forever"
B.OLD = B.STEM                 -- still in the game's saved lists (Edit Mode layouts) from before the rename

-- Returns what follows "Shy". A suffix that starts with a space goes after the set's name: " layout" gives
-- "ShyUI layout".
local function Suffix(suffix)
	if not suffix or suffix == "" or suffix:sub(1, 1) == " " then return FAMILY_SUFFIX .. (suffix or "") end
	return suffix
end

-- The colored "Shy" (lit.stem) and the letter colors it was made with. Only remade when those change.
local lit = {}
function B.Name(suffix)
	local n = #B.STEM
	local same = lit.stem ~= nil
	for i = 1, n do
		local r, g, b = Ramp((i - 1) / max(1, n - 1))
		local k = (i - 1) * 3
		if lit[k + 1] ~= r or lit[k + 2] ~= g or lit[k + 3] ~= b then same = false end
		lit[k + 1], lit[k + 2], lit[k + 3] = r, g, b
	end
	if not same then lit.stem = B.Gradient(B.STEM) end
	return lit.stem .. "|cffffffff" .. Suffix(suffix) .. "|r"
end

function B.Plain(suffix)
	return B.STEM .. Suffix(suffix)
end

-- The default theme is called ShyUI.
for _, preset in ipairs(Theme.PRESETS) do
	if preset.house then preset.name = B.FAMILY end
end

B.Icon = Theme.IconMarkup

-- Starts every message an addon sends by itself, so nobody thinks you typed it. Sent chat can't have colors or icons.
-- The bytes are « and ».
B.CHAT = "\194\171" .. B.FAMILY .. "\194\187 "
function B.Chat(text)
	return B.CHAT .. text
end

-- Players with Shy see that mark as our icon and colored name. Older versions send "<ShyUI> ".
local MARKS = { B.CHAT, "<" .. B.FAMILY .. "> " }
local HEARD = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
	"CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
	"CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }

function B.Lit(msg)
	if issecretvalue(msg) or type(msg) ~= "string" then return nil end
	for _, mark in ipairs(MARKS) do
		if msg:sub(1, #mark) == mark then
			return B.Icon(Shy.core.mark, 14) .. " " .. B.Name() .. " " .. msg:sub(#mark + 1)
		end
	end
end

local function Light(_, _, msg, ...)
	local lit = B.Lit(msg)
	if lit then return false, lit, ... end
	return false
end
for _, event in ipairs(HEARD) do ChatFrameUtil.AddMessageEventFilter(event, Light) end

-- Loads the font now, or the first text measured with it gets the wrong width.
local preload = UIParent:CreateFontString(nil, "BACKGROUND")
preload:SetFont(Shy.FONT, 14, "")
preload:SetText(B.FAMILY)
preload:Hide()

function B.GetFont()
	return Shy.FONT
end

-- Animated widgets
-- Titles and lines are animated by one shared OnUpdate (B.driver), only while they show. An emblem uses the game's
-- animations. REST draws each kind standing still, when it's made and when the accent changes.
-- All times are in seconds.

local POWER_STEP, POWER_TIME = 0.07, 0.22   -- delay between letters lighting up, and how long each takes
local SCAN_EVERY, SCAN_TIME = 6, 1.0        -- how often a gleam crosses the title, and how long it takes

-- Both are set further down.
local Watch
local REST

local function Step(v)
	return floor(v * 255 + 0.5)
end

local SHEEN_EVERY, SHEEN_TIME = 6, 0.9   -- how often a sheen crosses an emblem, and how long it takes
-- breath: seconds per pulse. low: the glow's faintest, as a share of its full alpha. glow, sheen: full alphas.
local EMBLEM = { breath = 2 * pi / 1.2, low = 0.5, glow = 0.48, sheen = 0.4 }

-- Starts the emblem's glow and sheen.
local function MoveEmblem(f)
	local UI = Shy.UI
	UI.LookBreath(f.glow, EMBLEM.breath, EMBLEM.low)
	local drift = f.sheen.shyDrift
	local going = drift and drift:IsPlaying()
	UI.LookDrift(f.sheen, 2 * f.glowSize, 0, SHEEN_TIME, SHEEN_EVERY - SHEEN_TIME)
	if not going then
		-- Start partway through, so emblems don't all flash together.
		drift = f.sheen.shyDrift
		drift:Stop()
		drift:Play(false, f.delay % SHEEN_EVERY)
	end
end

local function SizeEmblem(f)
	local size = f:GetWidth()
	if f.glowSize == size then return end
	f.glowSize = size
	f.glow:SetSize(size * 1.9, size * 1.9)
	f.sheen:SetSize(size, size)
	f.sheen:SetPoint("CENTER", f, "CENTER", -size, 0)
	if f:IsVisible() then MoveEmblem(f) end
end

-- One FontString per letter. They light up in turn when it shows, then a gleam crosses now and then.
function B.CreateTitle(parent, suffix, size)
	local f = CreateFrame("Frame", nil, parent)
	local font = B.GetFont()
	f.letters, f.colors = {}, {}
	for ch in B.Plain(suffix):gmatch(UTF8_CHAR) do
		local fs = f:CreateFontString(nil, "OVERLAY")
		fs:SetFont(font, size, "OUTLINE")
		fs:SetShadowOffset(0, -2)
		fs:SetText(ch)
		local i = #f.letters + 1
		f.letters[i] = fs
		f.colors[i] = i <= #B.STEM and Theme.ramp[i] or ICE   -- the theme's table, so it follows the accent
	end
	local function Layout()
		local x = 0
		for _, fs in ipairs(f.letters) do
			fs:SetPoint("LEFT", f, "LEFT", x, 0)
			x = x + fs:GetStringWidth()
		end
		f:SetSize(x, size * 1.4)
		f.born = GetTime()
	end
	Layout()
	f:HookScript("OnShow", Layout)
	B.titles[f] = true
	Watch(f, "title")
	return f
end

function B.CreateEmblem(parent, icon, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.glow = f:CreateTexture(nil, "BACKGROUND")
	f.glow:SetTexture(B.GLOW)
	f.glow:SetBlendMode("ADD")
	f.glow:SetPoint("CENTER")
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	Theme.Icon(f.icon, icon, size)
	f.sheen = f:CreateTexture(nil, "OVERLAY")
	Shy.UI.Mipped(f.sheen, B.SHEEN)
	f.sheen:SetBlendMode("ADD")
	f.sheen:SetVertexColor(1, 1, 1, EMBLEM.sheen)
	f.sheen:SetAlpha(0)
	local mask = f:CreateMaskTexture()
	Shy.UI.Mipped(mask, icon, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(f.icon)
	f.sheen:AddMaskTexture(mask)
	local count = 0
	for _ in pairs(B.emblems) do count = count + 1 end
	f.delay = count * 0.18
	B.emblems[f] = true
	f.shyKind = "emblem"
	SizeEmblem(f)
	f:HookScript("OnSizeChanged", SizeEmblem)
	f:HookScript("OnShow", MoveEmblem)
	REST.emblem(f)
	if f:IsVisible() then MoveEmblem(f) end
	return f
end

function B.CreateLine(parent, width, height, segments, solid)
	segments = segments or 32
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	f.segs, f.solid = {}, solid
	for i = 1, segments do
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		f.segs[i] = t
	end
	local function Fit(self, w)
		local step = w / segments
		for i, t in ipairs(self.segs) do
			t:SetWidth(step + 0.5)
			t:SetPoint("TOPLEFT", (i - 1) * step, 0)
			t:SetPoint("BOTTOMLEFT", (i - 1) * step, 0)
		end
	end
	Fit(f, width)
	f:SetScript("OnSizeChanged", Fit)
	-- Offset, so lines don't all glimmer together.
	local count = 0
	for _ in pairs(B.lines) do count = count + 1 end
	f.offset = count * 0.37
	B.lines[f] = true
	Watch(f, "line")
	return f
end

-- UpdateTitle and UpdateLine take the time and return when to run next. That's every frame while letters light up or a
-- gleam crosses, else after CALM seconds, enough for the title's slow pulse.
local CALM = 0.05

local function UpdateTitle(f, t)
	local n = #f.letters
	local age = t - f.born
	local deep = Theme.ramp[1]
	if f.shade ~= deep[1] + deep[2] + deep[3] then   -- accent changed, or first frame
		f.shade = deep[1] + deep[2] + deep[3]
		for _, fs in ipairs(f.letters) do fs:SetShadowColor(deep[1] * 0.8, deep[2] * 0.8, deep[3] * 0.8, 0.85) end
	end
	local scanning = age > 1.5 and ((age - 1.5) % SCAN_EVERY) / SCAN_TIME
	local scanAt = scanning and scanning <= 1 and scanning * (n + 3) - 1.5
	for i, fs in ipairs(f.letters) do
		local c = f.colors[i]
		local power = (age - (i - 1) * POWER_STEP) / POWER_TIME
		local r, g, b
		if power <= 0 then
			r, g, b = c[1] * 0.24, c[2] * 0.24, c[3] * 0.24
		else
			local light = power < 1 and 1 - power or 0
			if scanAt then light = max(light, 1 - abs(i - scanAt) / 1.5) end
			local breath = i <= 3 and 0.94 + 0.06 * sin(t * 1.6 - i * 0.7) or 1
			r, g, b = (c[1] + (ICE[1] - c[1]) * light) * breath, (c[2] + (ICE[2] - c[2]) * light) * breath, c[3] + (ICE[3] - c[3]) * light
		end
		local ink = (Step(r) * 256 + Step(g)) * 256 + Step(b)
		if fs.shyInk ~= ink then
			fs.shyInk = ink
			fs:SetTextColor(r, g, b)
		end
	end
	if scanAt or age < (n - 1) * POWER_STEP + POWER_TIME then return t end
	local gleam = age < 1.5 and 1.5 - age or SCAN_EVERY - (age - 1.5) % SCAN_EVERY
	return t + min(CALM, gleam)
end

local GLIMMER_EVERY, GLIMMER_WIDTH = 2.6, 0.3   -- gap between glimmers and their width, in line lengths

-- Colors the line with no glimmer on it.
local function PaintLine(f)
	local n = #f.segs
	f.base = f.base or {}
	for i, seg in ipairs(f.segs) do
		local u = (i - 0.5) / n
		local c = f.base[i] or {}
		f.base[i] = c
		c[1], c[2], c[3] = Ramp(u * 0.7)
		c[4] = f.solid and 1 or sin(pi * u) ^ 0.7
		seg:SetVertexColor(c[1], c[2], c[3], c[4])
	end
	f.lo, f.hi = n + 1, 0
end

-- Recolors only the segments under the glimmer now (lo to hi) or last time (f.lo to f.hi).
local function UpdateLine(f, t)
	local segs, base = f.segs, f.base
	local n = #segs
	local at = (t * 0.3 + f.offset) % GLIMMER_EVERY - GLIMMER_WIDTH
	local lo = max(1, math.ceil((at - GLIMMER_WIDTH) * n + 0.5))
	local hi = min(n, floor((at + GLIMMER_WIDTH) * n + 0.5))
	local from, to = lo, hi
	if f.lo <= f.hi then from, to = min(lo, f.lo), max(hi, f.hi) end
	for i = from, to do
		local c = base[i]
		local light = 0
		if i >= lo and i <= hi then light = max(0, 1 - abs((i - 0.5) / n - at) / GLIMMER_WIDTH) ^ 2 * 0.75 end
		segs[i]:SetVertexColor(c[1] + (ICE[1] - c[1]) * light, c[2] + (ICE[2] - c[2]) * light, c[3] + (ICE[3] - c[3]) * light, c[4])
	end
	f.lo, f.hi = lo, hi
	if lo <= n then return t end
	-- Past the end: sleep until the next one.
	return t + (GLIMMER_EVERY - (at + GLIMMER_WIDTH)) / 0.3
end

local UPDATE = { title = UpdateTitle, line = UpdateLine }
REST = {
	title = function(f) UpdateTitle(f, GetTime()) end,
	emblem = function(f)
		local r, g, b = Ramp(0.3)
		f.glow:SetVertexColor(r, g, b, EMBLEM.glow)
	end,
	line = function(f)
		PaintLine(f)
		-- Some looks have no accent lines.
		f:SetAlpha(Shy.UI.LookSays("accentLines") == false and 0 or 1)
	end,
}

-- The driver hides itself when nothing is due soon, and a timer (Ring) shows it again for the next one.
local NEAR = 0.02     -- seconds; anything due sooner keeps it running
local awake = {}      -- widget -> its update function, while it shows
local wakeAt = math.huge   -- when the soonest timer fires
B.driver = CreateFrame("Frame")
B.driver:Hide()
local function Ring()
	-- An older timer can fire after a sooner one did the work.
	if GetTime() >= wakeAt - NEAR then
		wakeAt = math.huge
		B.driver:Show()
	end
end
B.driver:SetScript("OnUpdate", Shy.Clocked("brand: animation", function(self)
	local t = GetTime()
	local soonest = math.huge
	for f, update in pairs(awake) do
		if t >= f.shyDue then
			if f:IsVisible() then f.shyDue = update(f, t) else awake[f] = nil end
		end
		if awake[f] and f.shyDue < soonest then soonest = f.shyDue end
	end
	if soonest - t > NEAR then
		self:Hide()
		if soonest < wakeAt then
			wakeAt = soonest
			C_Timer.After(soonest - t, Ring)
		end
	end
end))

local function Wake(f)
	awake[f] = UPDATE[f.shyKind]
	f.shyDue = 0
	B.driver:Show()
end

local function Sleep(f)
	awake[f] = nil
end

-- Animates a title or line whenever it shows. `kind` is a key of UPDATE.
Watch = function(f, kind)
	f.shyKind = kind
	REST[kind](f)
	f:HookScript("OnShow", Wake)
	f:HookScript("OnHide", Sleep)
	if f:IsVisible() then Wake(f) end
end

-- Recolors what's visible now, and the rest when it next shows (Shy.EachSeen).
local function Rest(f) REST[f.shyKind](f) end
Shy:On("SHY_THEME", function()
	Shy.EachSeen(B.titles, Rest)
	Shy.EachSeen(B.emblems, Rest)
	Shy.EachSeen(B.lines, Rest)
end)

-- Login splash

-- The fox and the name are pictures, one frame of the fox at a time. SplashFox and SplashWord are grey and take the
-- accent. SplashFoxTop, over the fox, has the untinted parts. The art is released when the splash hides.

local SPLASH = {
	level = 9500,                              -- its frame level: the highest is 10000
	top = 100,                                 -- units from the top of the screen
	size = 130,                                -- the fox's picture, in units, before it's fitted to the pixels
	-- In texels: a frame of the fox and its sheet, the name and its sheet, a letter
	cell = 192, columns = 10, sheet = 2048,
	shadeSpan = 240, shadeShare = 48 / 512,    -- the fox's shadow: the texels a frame of it covers, its share of its sheet
	-- The name's shadows: how far they reach past a letter, and past the end of the tagline's plate, an end's width there.
	-- Their sheet's size, and where the plate's starts in it, in texels: it's drawn at a quarter size.
	shadePad = 24, shadeOut = 16, shadeEnd = 68, shadeWide = 1024, shadeTall = 512, shadeFoot = 256,
	wordWide = 512, wordTall = 128, letterWide = 96,
	wordDown = 152,                            -- from the fox's top to the name's: its tail goes behind the letters
	-- Each stretch of the fox: first frame, last frame, seconds. The same frame twice is a pause.
	fox = { { 0, 57, 0.95 }, { 57, 57, 0.35 }, { 58, 66, 0.20 }, { 67, 76, 0.25 }, { 76, 76, 0.60 }, { 77, 83, 0.16 },
		{ 83, 83, 0.50 }, { 84, 99, 0.36 } },
	-- Each letter's middle, in texels right of and above the middle of the name
	letters = { { -98, 8 }, { -47, 5 }, { -3, -11 }, { 54, 5 }, { 104, 3 } },
	wordAt = 0.55, letterStep = 0.06, letterTime = 0.26,
	wordsAt = 0.95, wordsTime = 0.50,          -- the tagline, letter by letter, its plate growing with it
	-- The tagline's plate, in texels: its middle and the text's below the name's top, its height with the clear edge,
	-- an end's width, where the ends start in the sheet, how far the text stays from the edge, and the text's size
	footDown = 116, footTall = 48, footEnd = 28, footLeft = 88, footRight = 396, footPad = 26, textSize = 17,
	shineAt = 1.50, shineTime = 0.60, shineFrames = 16, shineColumns = 4,
	fadeIn = 0.15, fadeOut = 0.30,
	-- It starts once the art is in and the game has run steadily for `steady` seconds, or after `patience` seconds.
	steady = 0.4, patience = 8,
	hitch = 0.05,                              -- a frame longer than this isn't steady, and moves the fox no further
}
SPLASH.length = 0
for _, part in ipairs(SPLASH.fox) do SPLASH.length = SPLASH.length + part[3] end

local function EaseOutBack(x)
	local c = 1.9
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
end

-- The fox's frame, `e` seconds in.
local function SplashFrame(e)
	for _, part in ipairs(SPLASH.fox) do
		if e < part[3] then return min(part[2], part[1] + floor((part[2] - part[1] + 1) * e / part[3])) end
		e = e - part[3]
	end
	return SPLASH.fox[#SPLASH.fox][2]
end

-- Shows cell `n` (from 0) of a sheet. `wide` and `tall` are a cell's share of the sheet.
local function ShowCell(texture, n, columns, wide, tall)
	local x, y = n % columns, floor(n / columns)
	texture:SetTexCoord(x * wide, (x + 1) * wide, y * tall, (y + 1) * tall)
end

-- The units a texel of the splash takes: a whole number of pixels when that is close to the size wanted, so it's
-- drawn pixel for pixel.
local function SplashTexel()
	local per = Shy.Per(UIParent)
	if not per then return SPLASH.size / SPLASH.cell end
	local pixels = SPLASH.size * per / SPLASH.cell
	local whole = max(1, floor(pixels + 0.5))
	if abs(pixels / whole - 1) < 0.2 then pixels = whole end
	return pixels / per
end

local function PaintSplash(f)
	local r, g, b = Ramp(0.42)
	Shy.Gradient(f.fox, "VERTICAL", r, g, b, 1, Ramp(0.74))
	f.glow:SetVertexColor(Ramp(0.5))
	-- "Shy" runs from the dark accent to the light one, "UI" from the light one to white.
	r, g, b = Ramp(0.3)
	local r2, g2, b2 = Ramp(0.85)
	for _, t in ipairs(f.foot) do t:SetVertexColor(r2, g2, b2) end
	-- f.typed[n]: the first n letters of the tagline and the version. The version is in the accent.
	local color = ("|cff%02x%02x%02x"):format(floor(r2 * 255), floor(g2 * 255), floor(b2 * 255))
	local version = Shy.core.version and "  v" .. Shy.core.version or ""
	f.typed, f.said = {}, nil
	for n = 1, #B.LINE do f.typed[n] = B.LINE:sub(1, n) end
	for n = 1, #version do f.typed[#B.LINE + n] = B.LINE .. color .. version:sub(1, n) .. "|r" end
	for i, letter in ipairs(f.letters) do
		Shy.Gradient(letter.plate, "VERTICAL", r, g, b, 1, r2, g2, b2, 1)
		if i <= #B.STEM then
			Shy.Gradient(letter.face, "VERTICAL", r, g, b, 1, r2, g2, b2, 1)
		else
			Shy.Gradient(letter.face, "VERTICAL", r2, g2, b2, 1, 1, 1, 1, 1)
		end
	end
end

local function MakeSplash()
	local UI = Shy.UI
	local f = CreateFrame("Frame", nil, UIParent)
	f:Hide()
	-- Over every window: you can open one while the splash plays.
	f:SetFrameStrata("TOOLTIP")
	f:SetFrameLevel(SPLASH.level)
	f.art = {}
	local function Art(layer, level, file, blend)
		local t = f:CreateTexture(nil, layer, nil, level)
		if blend then t:SetBlendMode(blend) end
		f.art[t] = Shy.MEDIA .. file
		return t
	end
	f.glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	f.glow:SetTexture(B.GLOW)
	f.glow:SetBlendMode("ADD")
	f.shadow = Art("BACKGROUND", 2, "SplashShadow")
	f.fox = Art("ARTWORK", 0, "SplashFox")
	f.top = Art("ARTWORK", 1, "SplashFoxTop")
	-- SplashWord has four rows: the letters, the light on them, the plate behind them, and the tagline's plate.
	-- The tagline's plate: its left end, its right end and what lies between. The letters overlap it.
	f.foot = { Art("BORDER", 0, "SplashWord"), Art("BORDER", 0, "SplashWord"), Art("BORDER", 0, "SplashWord") }
	local row, half = 0.875, SPLASH.footTall / 2 / (SPLASH.wordTall * 4)   -- the middle of the last row
	for i, from in ipairs({ SPLASH.footLeft, SPLASH.footRight, SPLASH.wordWide / 2 }) do
		f.foot[i]:SetTexCoord(from / SPLASH.wordWide, (from + SPLASH.footEnd) / SPLASH.wordWide, row - half, row + half)
	end
	-- Its shadow, in the same three parts
	f.footShade = {}
	local top, tall = SPLASH.shadeFoot / SPLASH.shadeTall, (SPLASH.footTall - 8 + 2 * SPLASH.shadePad) / SPLASH.shadeTall
	for i, from in ipairs({ 0, 300, 160 }) do
		f.footShade[i] = Art("BACKGROUND", 3, "SplashWordShadow")
		f.footShade[i]:SetTexCoord(from / SPLASH.shadeWide, (from + SPLASH.shadeEnd) / SPLASH.shadeWide, top, top + tall)
	end
	f.words = f:CreateFontString(nil, "OVERLAY", nil, 7)
	f.words:SetFont(Shy.FONT, SPLASH.textSize, "")
	f.words:SetShadowOffset(1, -1)
	f.words:SetShadowColor(0, 0, 0, 0.6)
	f.shine = Art("OVERLAY", 7, "SplashShine", "ADD")
	f.letters = {}
	local from = 0
	for i, at in ipairs(SPLASH.letters) do
		-- Each letter is drawn over the previous one. Its piece of the plate runs from the previous letter's middle to
		-- this letter's, so it fills the gap between the two.
		local to = i < #SPLASH.letters and SPLASH.wordWide / 2 + at[1] or SPLASH.wordWide
		local letter = { face = Art("OVERLAY", 2 * i - 8, "SplashWord"), light = Art("OVERLAY", 2 * i - 7, "SplashWord"),
			plate = Art("ARTWORK", 2, "SplashWord"), shadow = Art("BACKGROUND", 4, "SplashWordShadow"),
			x = at[1], y = at[2], from = from, to = to }
		local span = (SPLASH.letterWide + 2 * SPLASH.shadePad) / SPLASH.shadeWide
		letter.shadow:SetTexCoord((i - 1) * span, i * span, 0, (SPLASH.wordTall + 2 * SPLASH.shadePad) / SPLASH.shadeTall)
		letter.shadow:SetPoint("CENTER", letter.face)
		letter.plate:SetTexCoord(from / SPLASH.wordWide, to / SPLASH.wordWide, 0.5, 0.75)
		from = to
		local wide = SPLASH.letterWide / SPLASH.wordWide
		letter.face:SetTexCoord((i - 1) * wide, i * wide, 0, 0.25)
		letter.light:SetTexCoord((i - 1) * wide, i * wide, 0.25, 0.5)
		letter.light:SetAllPoints(letter.face)
		f.letters[i] = letter
	end

	-- Laid again each time: the UI scale may have changed since the last.
	function f:Lay()
		local per, k = UI.Per(UIParent), SplashTexel()
		local cell, wide, tall = SPLASH.cell * k, SPLASH.wordWide * k, SPLASH.wordTall * k
		self.texel = k
		self:SetSize(wide, SPLASH.wordDown * k + tall + 40)
		self:ClearAllPoints()
		self:SetPoint("TOP", UIParent, "TOP", 0, -UI.Px(SPLASH.top, per))
		for _, t in ipairs({ self.fox, self.top }) do
			t:SetSize(cell, cell)
			t:SetPoint("TOP")
		end
		self.shadow:SetSize(SPLASH.shadeSpan * k, SPLASH.shadeSpan * k)
		self.shadow:SetPoint("CENTER", self.fox)
		self.glow:SetSize(cell * 1.5, cell * 1.5)
		self.glow:SetPoint("CENTER", self.fox, "CENTER", 0, -cell * 0.12)
		self.shine:SetSize(wide, tall)
		self.shine:SetPoint("TOP", 0, -SPLASH.wordDown * k)
		for _, letter in ipairs(self.letters) do
			letter.face:SetPoint("CENTER", self.shine, "CENTER", letter.x * k, letter.y * k)
			letter.plate:SetSize((letter.to - letter.from) * k, tall)
			letter.plate:SetPoint("TOPLEFT", self.shine, "TOPLEFT", letter.from * k, 0)
		end
		self.words:SetFont(Shy.FONT, UI.Px(SPLASH.textSize * k, per), "")
		-- self.ends[n]: the plate's width with n letters on it, in whole pixels so its ends stay sharp
		local pad = UI.Px(SPLASH.footPad * k, per)
		self.ends, self.said = {}, nil
		for n, text in ipairs(self.typed) do
			self.words:SetText(text)
			self.ends[n] = 2 * pad + UI.Px(self.words:GetStringWidth(), per)
		end
		local left, right, middle = unpack(self.foot)
		self.across = UI.Px(self.ends[#self.ends] / 2, per)
		self.words:SetPoint("LEFT", self.shine, "TOP", pad - self.across, -SPLASH.footDown * k)
		left:SetSize(SPLASH.footEnd * k, SPLASH.footTall * k)
		left:SetPoint("LEFT", self.shine, "TOP", -self.across, -SPLASH.footDown * k)
		right:SetSize(SPLASH.footEnd * k, SPLASH.footTall * k)
		middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
		local shadeLeft, shadeRight, shadeMiddle = unpack(self.footShade)
		local shadeTall = (SPLASH.footTall - 8 + 2 * SPLASH.shadePad) * k
		shadeLeft:SetSize(SPLASH.shadeEnd * k, shadeTall)
		shadeLeft:SetPoint("LEFT", left, "LEFT", -SPLASH.shadeOut * k, 0)
		shadeRight:SetSize(SPLASH.shadeEnd * k, shadeTall)
		shadeRight:SetPoint("RIGHT", right, "RIGHT", SPLASH.shadeOut * k, 0)
		shadeMiddle:SetPoint("TOPLEFT", shadeLeft, "TOPRIGHT")
		shadeMiddle:SetPoint("BOTTOMRIGHT", shadeRight, "BOTTOMLEFT")
	end

	-- Shows the first n letters of the tagline, on as much of the plate.
	function f:Say(n)
		if self.said == n then return end
		self.said = n
		self.words:SetShown(n > 0)
		for _, t in ipairs(self.foot) do t:SetShown(n > 0) end
		-- The shadow waits until the plate is wide enough for both its ends.
		local room = n > 0 and self.ends[n] >= 2 * (SPLASH.shadeEnd - SPLASH.shadeOut) * self.texel
		for _, t in ipairs(self.footShade) do t:SetShown(room) end
		if n == 0 then return end
		self.words:SetText(self.typed[n])
		self.foot[2]:SetPoint("RIGHT", self.shine, "TOP", self.ends[n] - self.across, -SPLASH.footDown * self.texel)
	end

	function f:At(e)
		local out = (e - SPLASH.length + SPLASH.fadeOut) / SPLASH.fadeOut
		self:SetAlpha(max(0, min(1, e / SPLASH.fadeIn, 1 - out)))
		local frame = SplashFrame(e)
		if self.frame ~= frame then
			self.frame = frame
			local share = SPLASH.cell / SPLASH.sheet
			ShowCell(self.fox, frame, SPLASH.columns, share, share)
			ShowCell(self.top, frame, SPLASH.columns, share, share)
			ShowCell(self.shadow, frame, SPLASH.columns, SPLASH.shadeShare, SPLASH.shadeShare)
		end
		self.glow:SetAlpha(0.34 * min(1, e / SPLASH.wordAt))
		for i, letter in ipairs(self.letters) do
			local grown = max(0, min(1, (e - SPLASH.wordAt - (i - 1) * SPLASH.letterStep) / SPLASH.letterTime))
			if letter.grown ~= grown then
				letter.grown = grown
				local pop = max(0.01, EaseOutBack(grown)) * self.texel
				letter.face:SetSize(SPLASH.letterWide * pop, SPLASH.wordTall * pop)
				letter.shadow:SetSize((SPLASH.letterWide + 2 * SPLASH.shadePad) * pop, (SPLASH.wordTall + 2 * SPLASH.shadePad) * pop)
				letter.shadow:SetAlpha(min(1, grown * 2))
				letter.face:SetAlpha(min(1, grown * 2))
				letter.light:SetAlpha(min(1, grown * 2))
				letter.plate:SetShown(grown == 1)
			end
		end
		self:Say(max(0, min(#self.typed, floor((e - SPLASH.wordsAt) / SPLASH.wordsTime * #self.typed) + 1)))
		local shine = (e - SPLASH.shineAt) / SPLASH.shineTime
		if shine >= 0 and shine < 1 then
			ShowCell(self.shine, floor(shine * SPLASH.shineFrames), SPLASH.shineColumns, 1 / SPLASH.shineColumns,
				SPLASH.shineColumns / SPLASH.shineFrames)
			self.shine:SetAlpha(1)
		else
			self.shine:SetAlpha(0)
		end
	end

	f:SetScript("OnHide", function(self)
		for t in pairs(self.art) do t:SetTexture(nil) end
	end)
	-- at: how far into the splash it is, nil while it waits
	f:SetScript("OnUpdate", Shy.Clocked("brand: splash", function(self, elapsed)
		if not self.at then
			self.waited = self.waited + elapsed
			self.calm = elapsed <= SPLASH.hitch and self.calm + elapsed or 0
			if self.waited < SPLASH.patience then
				if self.calm < SPLASH.steady then return end
				for t in pairs(self.art) do
					if not t:IsObjectLoaded() then return end
				end
			end
			self.at = 0
			self:Lay()   -- the font may not have been in the first time
		end
		self.at = self.at + min(elapsed, SPLASH.hitch)
		if self.at >= SPLASH.length then
			self:Hide()
			Shy:Fire("SHY_SPLASH_OVER")
		else
			self:At(self.at)
		end
	end))
	return f
end

-- Whether the splash is on screen or about to be. The windows that open by themselves after login wait for it to end
-- (SHY_SPLASH_OVER), because it's drawn over them.
function B.Splashing()
	return B.splashDue == true or (B.splash ~= nil and B.splash:IsShown())
end

-- Shows it after `delay` seconds. B.Splashing() is true from now on.
function B.SplashIn(delay)
	B.splashDue = true
	C_Timer.After(delay, B.ShowSplash)
end

function B.ShowSplash()
	local f = B.splash or MakeSplash()
	B.splash, B.splashDue = f, nil
	f:Hide()
	for t, file in pairs(f.art) do Shy.UI.Mipped(t, file) end
	PaintSplash(f)
	f:Lay()   -- after PaintSplash: it measures the tagline
	f.at, f.waited, f.calm, f.frame = nil, 0, 0, nil
	for _, letter in ipairs(f.letters) do letter.grown = nil end
	f:At(0)
	f:Show()
end

Shy:On("SHY_THEME", function()
	if B.splash and B.splash:IsShown() then PaintSplash(B.splash) end
end)
