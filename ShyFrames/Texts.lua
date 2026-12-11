-- The frame texts: name, health, class line, power and druid mana.
-- Each Write function has a secret-value path that compares and cuts nothing:
--   Name    the whole name through SetFormattedText; the font string's width truncates it.
--   Health  separate font strings in a row, colored and faded by curves on UnitHealthPercent.
--   Class   the race or creature type formatted in unread.
--   Power   separate font strings in a row, colored and faded by curves on UnitPowerPercent.
--   Druid   mana percent or exact numbers; percent through UnitPowerPercent when secret.

local ADDON, ns = ...
local Units = ns.Units

local T = {}
ns.Texts = T

local Secret, Hex, Num, Short = Units.Secret, Units.Hex, Units.Num, Units.Short
local FormatNumber, FormatExact, FormatPercent = Units.FormatNumber, Units.FormatExact, Units.FormatPercent
local floor = math.floor

local function Paint(hex, text)
	return "|cff" .. hex .. text .. "|r"
end

-- Name

-- A name over `limit` characters keeps its last word and the initials of the rest:
-- "Lieutenant General Andorov" -> "LG. Andorov". One long word is cut to the limit.
function T.NameText(name, raidGroup, limit)
	local text = Shy.UI.ShortName(name, limit)
	if raidGroup then return text .. " " .. raidGroup end
	return text
end

local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

-- The bar's color says who it is, so every name is one light ink.
T.INK = Shy.UI.colors.worldInk
T.GONE = Shy.Theme.SIGN.dead       -- dead or offline

-- Dead and offline are never secret. A name is inked on every change of health: told only when it changes.
-- (In a look that letters our words its way, the game's, a name is in its gold, as its frames have theirs.)
-- `game`: a frame in the game's own art, whose name keeps its ink whatever becomes of the unit, as the game's does.
function T.InkName(fs, unit, game)
	local letters = Shy.UI.LookLetters()
	local gone = not game and (Shy.UI.UnitDead(unit, true) or Units.Offline(unit))
	local ink = gone and T.GONE or (letters and letters.title) or T.INK
	if fs.shyInk == ink then return end
	fs.shyInk = ink
	fs:SetTextColor(ink[1], ink[2], ink[3])
end

-- A name cut to its frame, kept by limit, raid group and name: working it out takes a dozen strings.
-- (Kept by limit, then group, then name: asking builds no key.)
local cut, cutCount = {}, 0
local function Cut(name, group, limit)
	local byLimit = cut[limit]
	if not byLimit then
		byLimit = {}
		cut[limit] = byLimit
	end
	local byGroup = byLimit[group or false]
	if not byGroup then
		byGroup = {}
		byLimit[group or false] = byGroup
	end
	local text = byGroup[name]
	if not text then
		if cutCount >= 400 then
			wipe(cut)
			cutCount = 0
			byGroup = {}
			cut[limit] = { [group or false] = byGroup }
		end
		text = T.NameText(name, group, limit)
		byGroup[name], cutCount = text, cutCount + 1
	end
	return text
end

-- Plain text told only when it differs from what the font string was last told here; a secret is always told.
local function Say(fs, text)
	if fs.shySaid == text then return end
	fs.shySaid = text
	fs:SetText(text)
end
local function SayFormatted(fs, ...)
	fs.shySaid = nil
	fs:SetFormattedText(...)
end

-- `first`: the first name alone, for a frame too narrow for both. `whole`: the name as the game writes it, cut by its
-- box with three dots where it runs out (a frame in the game's own art).
function T.WriteName(fs, unit, limit, first, whole)
	T.InkName(fs, unit, whole)
	if whole then
		-- (First name and surname, as the game writes them: formatted together where they are secret.)
		local name, surname, secret = Units.Name(unit)
		if secret then
			local both = Secret(surname) or (surname ~= nil and surname ~= "")
			if both then SayFormatted(fs, "%s" .. SEPARATOR .. "%s", name, surname) else SayFormatted(fs, "%s", name) end
		elseif surname and surname ~= "" then
			Say(fs, (name or "") .. SEPARATOR .. surname)
		else
			Say(fs, name or "")
		end
		return
	end
	if first then
		local given = UnitName(unit)
		if Secret(given) then
			SayFormatted(fs, "%s", given)
		else
			Say(fs, given and Units.Sub(given, 1, limit) or "")
		end
		return
	end
	local name, surname, secret = Units.Name(unit)
	local group = Units.RaidGroup()
	if secret then
		-- Secret: formatted in unread, first name and surname if there is one.
		local pattern = "%s"
		local both = Secret(surname) or (surname ~= nil and surname ~= "")
		if both then pattern = "%s" .. SEPARATOR .. "%s" end
		if group then pattern = pattern .. " " .. group end
		if both then SayFormatted(fs, pattern, name, surname) else SayFormatted(fs, pattern, name) end
	else
		Say(fs, name and Cut(name, group, limit) or "")
	end
end

-- Palettes, dividers and curves

local BONE, DIM, LOST, LOW = "ece8de", "b7b3a8", "ff6b61", "ffb08a"
local HIGH_HEX, MID_HEX, CRIT_HEX = "b8f2c8", "ffe082", "ff7a66"
local STEP_HIGH, STEP_MID, STEP_LOW = "7ee094", "ffd966", "ff6b61"
local LOW_AT = 0.35   -- under this share of health the number turns warm
local DEAD, OFFLINE, RAISED = Paint("ff7a5c", "Dead"), Paint("9b9b9b", "Offline"), Paint("ffcf61", "Being raised")
local BAR = Paint(DIM, "||")
local DOT = Paint(DIM, "\194\183")
local GHOST, REZ, AWAY = Paint("ff7a5c", "Ghost"), Paint("ffcf61", "Rez"), Paint("9b9b9b", "Away")

local inks = {}   -- hex -> { r, g, b }: a handful, read once each
local function Rgb(hex)
	local ink = inks[hex]
	if not ink then
		ink = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
		inks[hex] = ink
	end
	return ink[1], ink[2], ink[3]
end

local function LerpHex(a, b, t)
	local ar, ag, ab = Rgb(a)
	local br, bg, bb = Rgb(b)
	return Hex(ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)
end

local function GradientHex(share)
	if share >= 1 then return HIGH_HEX end
	if share >= 0.5 then return LerpHex(MID_HEX, HIGH_HEX, (share - 0.5) / 0.5) end
	if share <= 0.15 then return CRIT_HEX end
	return LerpHex(CRIT_HEX, MID_HEX, (share - 0.15) / 0.35)
end

-- How multi-part numbers join (`sep`: "slash", "parens" or "compact"):
--   slash    "25.0k / 32.0k" and "25.0k | 78%"
--   parens   "25.0k / 32.0k (78%)"
--   compact  "25.0k/32.0k · 78%"
local function JoinPair(cur, max, sep)
	local slash = sep == "compact" and "/" or " / "
	return cur .. Paint(DIM, slash .. max)
end

local function JoinPercent(main, pct, inkHex, sep)
	if sep == "parens" then
		return main .. Paint(DIM, " (") .. Paint(inkHex, pct) .. Paint(DIM, ")")
	end
	local div = sep == "compact" and (" " .. DOT .. " ") or (" " .. BAR .. " ")
	return main .. div .. Paint(inkHex, pct)
end

local EXACT_MODES = { exact = true, exactcur = true, exactall = true, exactmiss = true }

-- Curves the game evaluates on a secret percent. Each channel is a plain curve returning a number (no color tables).
local curves
local function Curves()
	if curves then return curves end
	local function Color(points)
		local channels = {}
		for i = 1, 4 do
			local curve = C_CurveUtil.CreateCurve()
			curve:SetType(Enum.LuaCurveType.Linear)
			for _, p in ipairs(points) do curve:AddPoint(p[1], i == 4 and (p[5] or 1) or p[i + 1]) end
			channels[i] = curve
		end
		return channels
	end
	local hurt = C_CurveUtil.CreateCurve()
	hurt:SetType(Enum.LuaCurveType.Linear)
	hurt:AddPoint(0, 1)
	hurt:AddPoint(0.9999, 1)
	hurt:AddPoint(1, 0)
	local active = C_CurveUtil.CreateCurve()
	active:SetType(Enum.LuaCurveType.Linear)
	active:AddPoint(0, 0)
	active:AddPoint(0.0001, 1)
	active:AddPoint(0.9999, 1)
	active:AddPoint(1, 0)
	local lr, lg, lb = Rgb(LOW)
	local br, bg, bb = Rgb(BONE)
	local hr, hg, hb = Rgb(HIGH_HEX)
	local mr, mg, mb = Rgb(MID_HEX)
	local cr, cg, cb = Rgb(CRIT_HEX)
	curves = {
		ink = Color({ { 0, lr, lg, lb }, { LOW_AT - 0.0001, lr, lg, lb }, { LOW_AT, br, bg, bb }, { 1, br, bg, bb } }),
		gradient = Color({ { 0, cr, cg, cb }, { 0.15, cr, cg, cb }, { 0.5, mr, mg, mb }, { 1, hr, hg, hb } }),
		hurt = hurt,
		active = active,
		power = Color({
			{ 0, 1, 0, 0, 0 }, { 0.0001, 1, 0, 0 }, { 0.3499, 1, 0, 0 }, { 0.35, 1, 1, 0 }, { 0.70, 1, 1, 0 },
			{ 0.7001, 0, 128 / 255, 0 }, { 0.9999, 0, 128 / 255, 0 }, { 1, 0, 128 / 255, 0, 0 },
		}),
	}
	return curves
end

-- Every event writes only what changed; a secret or formatted piece is always told and forgets what it held.
local function Segment(fs, r, g, b, alpha, text, ...)
	if not fs then return end
	if select("#", ...) > 0 then
		SayFormatted(fs, text, ...)
	elseif Secret(text) then
		fs.shySaid = nil
		fs:SetText(text)
	else
		Say(fs, text)
	end
	if Secret(r, g, b) then
		fs.shyR = nil
		fs:SetTextColor(r, g, b)
	elseif fs.shyR ~= r or fs.shyG ~= g or fs.shyB ~= b then
		fs.shyR, fs.shyG, fs.shyB = r, g, b
		fs:SetTextColor(r, g, b)
	end
	if Secret(alpha) then
		fs.shyAlpha = nil
		fs:SetAlpha(alpha)
	elseif fs.shyAlpha ~= alpha then
		fs.shyAlpha = alpha
		fs:SetAlpha(alpha)
	end
end

-- Secret pieces are staged right-to-left (1 = rightmost), then flushed in order for right/center or reversed for left.
T.SEGMENTS = 6
local staged = { n = 0 }
for i = 1, T.SEGMENTS do staged[i] = {} end

local function Stage(r, g, b, alpha, text, arg)
	local n = staged.n + 1
	if n > T.SEGMENTS then return end
	staged.n = n
	local slot = staged[n]
	slot.r, slot.g, slot.b, slot.a, slot.text, slot.arg, slot.hasArg = r, g, b, alpha, text, arg, arg ~= nil
end

local function ApplySlot(fs, slot)
	if slot.hasArg then
		Segment(fs, slot.r, slot.g, slot.b, slot.a, slot.text, slot.arg)
	else
		Segment(fs, slot.r, slot.g, slot.b, slot.a, slot.text)
	end
end

local function Flush(segs, side)
	local n = staged.n
	if side == "left" then
		for i = 1, n do ApplySlot(segs[i], staged[n - i + 1]) end
	else
		for i = 1, n do ApplySlot(segs[i], staged[i]) end
	end
	for i = n + 1, #segs do Segment(segs[i], 1, 1, 1, 1, "") end
end

local function ClearRest(segs)
	for i = 2, #segs do Segment(segs[i], 1, 1, 1, 1, "") end
end

local function SecretAmount(val, style, exact)
	if exact then
		if style == "plain" then return val, true end
		return BreakUpLargeNumbers(val), false
	end
	if style == "exact" then return BreakUpLargeNumbers(val), false end
	if style == "plain" then return val, true end
	return AbbreviateNumbers(val), false
end

local function StageAmount(r, g, b, alpha, val, style, exact)
	local out, raw = SecretAmount(val, style, exact)
	if raw then Stage(r, g, b, alpha, "%s", out) else Stage(r, g, b, alpha, out) end
end

-- Health

local function Out(parts, s)
	if #parts == 0 and s.away then return AWAY end
	return table.concat(parts, " ")
end

local function Mode(mode, own, friend)
	if mode ~= "smart" then return mode or "full" end
	if own then return "current" end
	return friend and "missing" or "percent"
end
T.HealthMode = Mode

local function HealthInkHex(hp, max, inkMode, customHex)
	local share = max > 0 and (hp / max) or 0
	if inkMode == "clean" then return BONE end
	if inkMode == "gradient" then return GradientHex(share) end
	if inkMode == "class" and customHex then return customHex end
	return share < LOW_AT and LOW or BONE
end

-- s: { hp, max, dead, offline, friend, own, rez, short, mode, cell, ghost, away,
--      style, decimals, sep, inkMode, inkHex, split, restingMode }.
-- Returns `mainText` (and `splitText` when `s.split` is true).
local spoken = {}
function T.HealthText(s)
	local hp, max = s.hp, s.max
	local missing = max - hp
	local ink = HealthInkHex(hp, max, s.inkMode, s.inkHex)
	local percent = FormatPercent(hp, max, s.decimals)
	local style, sep = s.style, s.sep
	local parts = wipe(spoken)
	if s.dead then
		if s.cell then
			parts[#parts + 1] = s.rez and REZ or s.ghost and GHOST or DEAD
		else
			parts[#parts + 1] = s.rez and RAISED or DEAD
		end
	end
	if s.offline then parts[#parts + 1] = OFFLINE end
	if s.short then
		if not s.dead and not s.offline and missing ~= 0 then
			parts[#parts + 1] = Paint(LOST, FormatNumber(-missing, style))
		end
		return Out(parts, s), ""
	end
	local mode = Mode(s.mode, s.own, s.friend)
	if s.dead or mode == "none" then return Out(parts, s), "" end

	local splitOut = ""
	local exact = EXACT_MODES[mode] == true
	local Fmt = exact and FormatExact or FormatNumber

	if mode ~= "full" then
		local said
		if mode == "percent" then
			said = Paint(ink, percent)
		elseif mode == "current" or mode == "exactcur" then
			said = Paint(ink, Fmt(hp, style))
			if s.split and s.restingMode == "percent" and exact then splitOut = Paint(ink, percent) end
		elseif mode == "both" or mode == "exact" then
			said = JoinPair(Paint(ink, Fmt(hp, style)), Fmt(max, style), sep)
			if s.split and s.restingMode == "percent" and exact then splitOut = Paint(ink, percent) end
		elseif mode == "curpct" then
			if s.split then
				said, splitOut = Paint(ink, Fmt(hp, style)), Paint(ink, percent)
			else
				said = JoinPercent(Paint(ink, Fmt(hp, style)), percent, ink, sep)
			end
		elseif mode == "bothpct" or mode == "exactall" then
			local pair = JoinPair(Paint(ink, Fmt(hp, style)), Fmt(max, style), sep)
			if s.split then
				said, splitOut = pair, Paint(ink, percent)
			else
				said = JoinPercent(pair, percent, ink, sep)
			end
		elseif mode == "exactmiss" then
			if missing ~= 0 then
				said = Paint(LOST, FormatExact(-missing, style))
			else
				said = JoinPair(Paint(ink, FormatExact(hp, style)), FormatExact(max, style), sep)
			end
		elseif missing ~= 0 then
			said = Paint(LOST, FormatNumber(-missing, style))
		end
		if said then table.insert(parts, 1, said) end
		local out = table.concat(parts, " ")
		if s.split then return out, splitOut end
		return out
	end

	-- "full": missing + current/max on yourself, missing + percent on friends, short + percent on enemies.
	if s.split then
		if s.own then
			local pair = Paint(ink, FormatNumber(hp, style)) .. Paint(DIM, "/" .. FormatNumber(max, style))
			local left = missing ~= 0 and Paint(LOST, FormatNumber(-missing, style)) or Paint(ink, percent)
			if #parts > 0 then pair = pair .. " " .. table.concat(parts, " ") end
			return pair, left
		elseif s.friend then
			local right = Paint(ink, percent)
			local left = missing ~= 0 and Paint(LOST, FormatNumber(-missing, style)) or ""
			if #parts > 0 then right = table.concat(parts, " ") .. " " .. right end
			return right, left
		else
			local cur = style and style ~= "short" and FormatNumber(hp, style) or Units.VeryShort(hp)
			local right = Paint(ink, cur)
			if #parts > 0 then right = right .. " " .. table.concat(parts, " ") end
			return right, Paint(ink, percent)
		end
	end

	if s.friend and missing ~= 0 then
		parts[#parts + 1] = Paint(LOST, FormatNumber(-missing, style))
		parts[#parts + 1] = BAR
	end
	local last = ""
	if s.own then last = Paint(ink, FormatNumber(hp, style)) .. Paint(DIM, "/" .. FormatNumber(max, style)) end
	if s.friend and not s.own then last = last .. Paint(ink, percent) end
	if not s.friend then
		local cur = style and style ~= "short" and FormatNumber(hp, style) or Units.VeryShort(hp)
		last = last .. JoinPercent(Paint(ink, cur), percent, ink, sep)
	end
	parts[#parts + 1] = last
	return table.concat(parts, " ")
end

local reading = {}

function T.WriteSample(name, segs, s, limit, short, mode, cell, opts)
	if name.shyInk ~= T.INK then
		name.shyInk = T.INK
		name:SetTextColor(T.INK[1], T.INK[2], T.INK[3])
	end
	Say(name, Units.Sub(s.name, 1, limit))
	T.WriteSampleHealth(segs, s, short, mode, cell, opts)
end

function T.WriteSampleName(name, s, limit)
	Say(name, Units.Sub(s.name, 1, limit))
end

function T.WriteSampleHealth(segs, s, short, mode, cell, opts)
	if segs.told then segs.told.hp = nil end
	ClearRest(segs)
	local db = ns.T and ns.T.db
	local words = reading
	words.hp, words.max, words.friend, words.own, words.rez = s.hp, s.max, true, false, false
	words.short, words.mode = short ~= false, mode
	words.cell = cell == true
	words.dead, words.offline = words.cell and s.dead == true, words.cell and s.offline == true
	words.ghost, words.away = words.cell and s.ghost == true, words.cell and s.away == true
	words.style = opts and opts.style or (db and db.numberStyle) or nil
	words.decimals = opts and opts.decimals or (db and db.decimals)
	words.sep = opts and opts.sep or (db and db.separator) or nil
	words.inkMode = opts and opts.inkMode or (db and db.healthInk) or nil
	words.inkHex = nil
	if words.inkMode == "class" and s.class then
		local _, _, _, hex = Units.TextTone(Units.ClassRGB(s.class))
		words.inkHex = hex
	end
	words.split, words.restingMode = false, nil
	Segment(segs[1], 1, 1, 1, 1, (T.HealthText(words)))
end

function T.WriteSamplePower(segs, s, mode, opts)
	if segs.told then segs.told.hp = nil end
	ClearRest(segs)
	local db = ns.T and ns.T.db
	local words = reading
	words.power, words.max, words.kind = s.power or 0, s.powerMax or 0, s.powerType or 0
	words.mode = mode or "exact"
	words.style = opts and opts.style or (db and db.numberStyle) or "short"
	words.decimals = opts and opts.decimals or (db and db.decimals) or 0
	words.sep = opts and opts.sep or (db and db.separator) or "slash"
	words.inkMode = "power"
	words.idle, words.hovered, words.split = false, true, false
	Segment(segs[1], 1, 1, 1, 1, (T.PowerText(words.power, words.max, words)))
end

local function HealthSecretInk(unit, inkMode, c)
	if inkMode == "clean" then
		local r, g, b = Rgb(BONE)
		return r, g, b
	end
	if inkMode == "class" then
		local r, g, b = Units.UnitInk(unit)
		if r then return r, g, b end
	end
	local curve = inkMode == "gradient" and c.gradient or c.ink
	return UnitHealthPercent(unit, true, curve[1]), UnitHealthPercent(unit, true, curve[2]), UnitHealthPercent(unit, true, curve[3])
end

-- segs: font strings in a row, [1] at the anchor end. One string when readable, one piece each when secret.
function T.WriteHealth(segs, unit, short, mode, cell, opts)
	local db = ns.T and ns.T.db
	local style = opts and opts.style or (db and db.numberStyle) or "short"
	local decimals = opts and opts.decimals ~= nil and opts.decimals or (db and db.decimals)
	local sep = opts and opts.sep or (db and db.separator) or "slash"
	local inkMode = opts and opts.inkMode or (db and db.healthInk) or "warm"
	local side = opts and opts.side or "right"
	local splitFs = opts and opts.splitFs or nil
	local restingMode = opts and opts.restingMode or nil

	local hp, max, secret = Units.Health(unit)
	local dead, offline, friend = Shy.UI.UnitDead(unit, true), Units.Offline(unit), Units.IsFriend(unit)
	local own = unit == "player"
	local rez = dead and UnitHasIncomingResurrection(unit)
	if Secret(rez) then rez = false end
	cell = cell == true
	local ghost, away = false, false
	if cell then
		ghost = dead and UnitIsGhost(unit)
		away = not dead and not offline and UnitIsAFK(unit)
		if Secret(ghost) then ghost = false end
		if Secret(away) then away = false end
	end
	local inkHex = nil
	if not secret and inkMode == "class" then
		local _, _, _, hex = Units.UnitInk(unit)
		inkHex = hex
	end
	local useSplit = splitFs ~= nil and not short
	local told = segs.told
	if not secret then
		if not told then
			told = {}
			segs.told = told
		end
		if told.hp == hp and told.max == max and told.dead == dead and told.offline == offline and told.friend == friend
			and told.rez == rez and told.short == short and told.mode == mode and told.ghost == ghost
			and told.away == away and told.style == style and told.decimals == decimals and told.sep == sep
			and told.inkMode == inkMode and told.inkHex == inkHex and told.split == useSplit
			and told.resting == restingMode then return end
		told.hp, told.max, told.dead, told.offline, told.friend = hp, max, dead, offline, friend
		told.rez, told.short, told.mode, told.ghost, told.away = rez, short, mode, ghost, away
		told.style, told.decimals, told.sep, told.inkMode, told.inkHex = style, decimals, sep, inkMode, inkHex
		told.split, told.resting = useSplit, restingMode
		ClearRest(segs)
		-- Fast allocation-free path on frequent health ticks for the default percentage readout.
		if not useSplit and not short and not dead and not offline and max > 0 then
			local said = Mode(mode, own, friend)
			if said == "percent" and decimals == 0 and (inkMode == "warm" or inkMode == "clean") then
				local r, g, b = Rgb(inkMode == "warm" and (hp / max) <= LOW_AT and LOW or BONE)
				Segment(segs[1], r, g, b, 1, "%d%%", hp <= 0 and 0 or floor(hp / max * 100 + 0.5))
				return
			end
		end
		local s = reading
		s.hp, s.max, s.dead, s.offline, s.friend, s.own, s.rez, s.short = hp, max, dead, offline, friend, own, rez, short
		s.mode, s.cell, s.ghost, s.away = mode, cell, ghost, away
		s.style, s.decimals, s.sep, s.inkMode, s.inkHex = style, decimals, sep, inkMode, inkHex
		s.split, s.restingMode = useSplit, restingMode
		local mainText, splitText = T.HealthText(s)
		Segment(segs[1], 1, 1, 1, 1, mainText)
		if splitFs then Segment(splitFs, 1, 1, 1, 1, splitText or "") end
		return
	end
	if told then told.hp = nil end

	-- Dead and offline are never secret.
	if dead then
		ClearRest(segs)
		local word = rez and RAISED or DEAD
		if cell then word = rez and REZ or ghost and GHOST or DEAD end
		Segment(segs[1], 1, 1, 1, 1, offline and word .. " " .. OFFLINE or word)
		if splitFs then Segment(splitFs, 1, 1, 1, 1, "") end
		return
	end

	local c = Curves()
	local r, g, b = HealthSecretInk(unit, inkMode, c)
	local dr, dg, dbCol = Rgb(DIM)
	local lr, lg, lb = Rgb(LOST)
	local pctFmt = decimals == 1 and "%.1f%%" or "%.0f%%"
	local slash = sep == "compact" and "/" or " / "
	local div = sep == "compact" and " \194\183 " or " | "
	staged.n = 0

	if short then
		if offline then
			Stage(1, 1, 1, 1, OFFLINE)
		elseif friend then
			local miss, raw = SecretAmount(UnitHealthMissing(unit, true), style, false)
			Stage(lr, lg, lb, UnitHealthPercent(unit, true, c.hurt), "-%s", raw and miss or miss)
		end
		Flush(segs, "right")
		if splitFs then Segment(splitFs, 1, 1, 1, 1, "") end
		return
	end

	local said = Mode(mode, own, friend)
	local exact = EXACT_MODES[said] == true
	local percent = UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)
	local splitDone = false

	if said ~= "full" then
		if said == "percent" then
			Stage(r, g, b, 1, pctFmt, percent)
		elseif said == "current" or said == "exactcur" then
			StageAmount(r, g, b, 1, hp, style, exact)
			if useSplit and restingMode == "percent" and exact then
				Segment(splitFs, r, g, b, 1, pctFmt, percent)
				splitDone = true
			end
		elseif said == "both" or said == "exact" then
			StageAmount(dr, dg, dbCol, 1, max, style, exact)
			Stage(dr, dg, dbCol, 1, slash)
			StageAmount(r, g, b, 1, hp, style, exact)
			if useSplit and restingMode == "percent" and exact then
				Segment(splitFs, r, g, b, 1, pctFmt, percent)
				splitDone = true
			end
		elseif said == "curpct" then
			if useSplit then
				StageAmount(r, g, b, 1, hp, style, false)
				Segment(splitFs, r, g, b, 1, pctFmt, percent)
				splitDone = true
			elseif sep == "parens" then
				Stage(r, g, b, 1, " (" .. pctFmt .. ")", percent)
				StageAmount(r, g, b, 1, hp, style, false)
			else
				Stage(r, g, b, 1, pctFmt, percent)
				Stage(dr, dg, dbCol, 1, div)
				StageAmount(r, g, b, 1, hp, style, false)
			end
		elseif said == "bothpct" or said == "exactall" then
			if useSplit then
				StageAmount(dr, dg, dbCol, 1, max, style, exact)
				Stage(dr, dg, dbCol, 1, slash)
				StageAmount(r, g, b, 1, hp, style, exact)
				Segment(splitFs, r, g, b, 1, pctFmt, percent)
				splitDone = true
			elseif sep == "parens" then
				Stage(r, g, b, 1, " (" .. pctFmt .. ")", percent)
				StageAmount(dr, dg, dbCol, 1, max, style, exact)
				Stage(dr, dg, dbCol, 1, slash)
				StageAmount(r, g, b, 1, hp, style, exact)
			else
				Stage(r, g, b, 1, pctFmt, percent)
				Stage(dr, dg, dbCol, 1, div)
				StageAmount(dr, dg, dbCol, 1, max, style, exact)
				Stage(dr, dg, dbCol, 1, slash)
				StageAmount(r, g, b, 1, hp, style, exact)
			end
		elseif said == "missing" or said == "exactmiss" then
			local miss = SecretAmount(UnitHealthMissing(unit, true), style, exact)
			Stage(lr, lg, lb, UnitHealthPercent(unit, true, c.hurt), "-%s", miss)
		end
		if offline then Stage(1, 1, 1, 1, OFFLINE .. " ") end
		Flush(segs, side)
		if splitFs and not splitDone then Segment(splitFs, 1, 1, 1, 1, "") end
		return
	end

	-- In "full" mode the game's secret percent is always whole ("62%"), matching the classic secret layout.
	pctFmt = "%.0f%%"

	if useSplit then
		if own then
			StageAmount(dr, dg, dbCol, 1, max, style, false)
			Stage(dr, dg, dbCol, 1, "/")
			StageAmount(r, g, b, 1, hp, style, false)
			local hurt = UnitHealthPercent(unit, true, c.hurt)
			local miss = SecretAmount(UnitHealthMissing(unit, true), style, false)
			Segment(splitFs, lr, lg, lb, hurt, "-%s", miss)
		elseif friend then
			Stage(r, g, b, 1, pctFmt, percent)
			local hurt = UnitHealthPercent(unit, true, c.hurt)
			local miss = SecretAmount(UnitHealthMissing(unit, true), style, false)
			Segment(splitFs, lr, lg, lb, hurt, "-%s", miss)
		else
			StageAmount(r, g, b, 1, hp, style, false)
			Segment(splitFs, r, g, b, 1, pctFmt, percent)
		end
		if offline then Stage(1, 1, 1, 1, OFFLINE .. " ") end
		Flush(segs, side)
		return
	end

	if own then
		StageAmount(dr, dg, dbCol, 1, max, style, false)
		Stage(dr, dg, dbCol, 1, "/")
		StageAmount(r, g, b, 1, hp, style, false)
	elseif friend then
		Stage(r, g, b, 1, pctFmt, percent)
	elseif sep == "parens" then
		Stage(r, g, b, 1, " (" .. pctFmt .. ")", percent)
		StageAmount(r, g, b, 1, hp, style, false)
	else
		Stage(r, g, b, 1, pctFmt, percent)
		Stage(dr, dg, dbCol, 1, div)
		StageAmount(r, g, b, 1, hp, style, false)
	end
	if friend then
		local hurt = UnitHealthPercent(unit, true, c.hurt)
		local miss = SecretAmount(UnitHealthMissing(unit, true), style, false)
		Stage(dr, dg, dbCol, hurt, " | ")
		Stage(lr, lg, lb, hurt, "-%s", miss)
	end
	if offline then Stage(1, 1, 1, 1, side == "left" and (" " .. OFFLINE) or (OFFLINE .. " ")) end
	Flush(segs, side)
	if splitFs then Segment(splitFs, 1, 1, 1, 1, "") end
end

-- Class line: classification, level, druid form, race or creature type

function T.ClassText(classification, level, r, g, b, form, race)
	local text = (classification and classification .. " " or "") .. (level and Paint(Hex(r, g, b), level) .. " " or "")
		.. (form and "(" .. form .. ") " or "") .. (race or "")
	return (text:gsub("%s$", ""))
end

function T.WriteClass(fs, unit, apart)
	local level, r, g, b = Units.Level(unit)
	local race, secret = Units.Race(unit)
	local text = T.ClassText(Units.Classification(unit), not apart and level or nil, r, g, b, Units.DruidForm(unit),
		not secret and race or nil)
	if secret then
		SayFormatted(fs, text:gsub("%%", "%%%%") .. " %s", race)
	else
		Say(fs, text)
	end
end

-- Power: percentages by default, exact on hover, and every resting / color / alignment choice.

local function PowerMode(mode, kind)
	if mode ~= "smart" then return mode or "percent" end
	if kind == nil or kind == Enum.PowerType.Mana then return "percent" end
	return "current"
end
T.PowerMode = PowerMode

-- Classic step colors (tested directly by shyframes_texts.lua and legacy opted-in tests).
local function LegacyPowerInk(power, max)
	local percent = Units.Percent(power, max)
	if percent == 100 or power == 0 then return nil end
	if percent > 70 then return "008000" end
	if percent > 35 then return "ffff00" end
	if percent < 35 then return "ff0000" end
	return nil
end

local function PowerResting(power, max, kind)
	if kind == Enum.PowerType.Rage then return power <= 0 end
	return power >= max
end

local function PowerInkHex(power, max, kind, inkMode)
	if inkMode == "power" then
		local _, _, _, hex = Units.PowerInk(kind)
		return hex
	end
	local share = max > 0 and (power / max) or 0
	if inkMode == "gradient" then return GradientHex(share) end
	if inkMode == "steps" then
		local pct = Units.Percent(power, max)
		if pct > 70 then return "008000" end
		if pct >= 35 then return "ffff00" end
		return "ff0000"
	end
	return BONE
end

function T.PowerText(power, max, s)
	if not s then
		if max <= 0 then return "" end
		local hex = LegacyPowerInk(power, max)
		return hex and Paint(hex, Num(power)) or ""
	end
	if max <= 0 then return "", "" end
	local mode = PowerMode(s.mode, s.kind)
	if mode == "none" then return "", "" end
	if s.idle and not s.hovered then
		if s.inkMode == "steps" then
			local hex = LegacyPowerInk(power, max)
			if not hex then return "", "" end
		elseif PowerResting(power, max, s.kind) then
			return "", ""
		end
	end
	local ink = PowerInkHex(power, max, s.kind, s.inkMode)
	local style, sep, decimals = s.style, s.sep, s.decimals
	local percent = FormatPercent(power, max, decimals)
	local missing = max - power
	local exact = EXACT_MODES[mode] == true
	local Fmt = exact and FormatExact or FormatNumber
	local out, splitOut = "", ""

	if mode == "percent" then
		out = Paint(ink, percent)
	elseif mode == "current" or mode == "exactcur" then
		local num = (s.inkMode == "steps" and not exact and (not style or style == "short") and power < 10000) and Num(power) or Fmt(power, style)
		out = Paint(ink, num)
		if s.split and s.restingMode == "percent" and exact then splitOut = Paint(ink, percent) end
	elseif mode == "both" or mode == "exact" then
		out = JoinPair(Paint(ink, Fmt(power, style)), Fmt(max, style), sep)
		if s.split and s.restingMode == "percent" and exact then splitOut = Paint(ink, percent) end
	elseif mode == "curpct" then
		if s.split then
			out, splitOut = Paint(ink, Fmt(power, style)), Paint(ink, percent)
		else
			out = JoinPercent(Paint(ink, Fmt(power, style)), percent, ink, sep)
		end
	elseif mode == "bothpct" or mode == "exactall" then
		local pair = JoinPair(Paint(ink, Fmt(power, style)), Fmt(max, style), sep)
		if s.split then
			out, splitOut = pair, Paint(ink, percent)
		else
			out = JoinPercent(pair, percent, ink, sep)
		end
	elseif mode == "exactmiss" then
		if missing ~= 0 then
			out = Paint(LOST, FormatExact(-missing, style))
		else
			out = JoinPair(Paint(ink, FormatExact(power, style)), FormatExact(max, style), sep)
		end
	elseif mode == "missing" then
		if missing ~= 0 then out = Paint(LOST, FormatNumber(-missing, style)) end
	end
	if s.split then return out, splitOut end
	return out
end

local powerReading = {}

-- `target` may be a single FontString (`texts.power`) or a row of segments (`powerSegs`).
-- `opts`: { mode, hovered, idle, style, decimals, sep, inkMode, side, splitFs, restingMode, segsFn }.
function T.WritePower(target, unit, opts)
	local fs = type(target) == "table" and target[1] or target
	if not fs then return end
	local segs = type(target) == "table" and target[1] and target or nil
	local db = ns.T and ns.T.db
	local mode = (opts and opts.mode) or (db and db.powerText) or "percent"
	local hovered = opts and opts.hovered == true or false
	local idle = opts and opts.idle ~= nil and opts.idle or (db and db.powerIdle) or false
	local style = (opts and opts.style) or (db and db.numberStyle) or "short"
	local decimals = (opts and opts.decimals ~= nil) and opts.decimals or (db and db.decimals) or 0
	local sep = (opts and opts.sep) or (db and db.separator) or "slash"
	local inkMode = (opts and opts.inkMode) or (db and db.powerInk) or "match"
	local side = (opts and opts.side) or "right"
	local splitFs = opts and opts.splitFs or nil
	local restingMode = opts and opts.restingMode or nil
	local kind = UnitPowerType(unit)
	if Secret(kind) then kind = nil end

	local power, max, secret = Units.Power(unit)
	local useSplit = splitFs ~= nil
	if not secret then
		if fs.shyPower == power and fs.shyPowerMax == max and fs.shyPowerKind == kind and fs.shyPowerMode == mode
			and fs.shyPowerStyle == style and fs.shyPowerDec == decimals and fs.shyPowerSep == sep
			and fs.shyPowerInk == inkMode and fs.shyPowerIdle == idle and fs.shyPowerHov == hovered
			and fs.shyPowerSplit == useSplit and fs.shyPowerRest == restingMode then return end
		fs.shyPower, fs.shyPowerMax, fs.shyPowerKind, fs.shyPowerMode = power, max, kind, mode
		fs.shyPowerStyle, fs.shyPowerDec, fs.shyPowerSep, fs.shyPowerInk = style, decimals, sep, inkMode
		fs.shyPowerIdle, fs.shyPowerHov, fs.shyPowerSplit, fs.shyPowerRest = idle, hovered, useSplit, restingMode
		if segs then ClearRest(segs) end

		local resolved = PowerMode(mode, kind)
		-- Fast allocation-free path on frequent power ticks for single-part modes without split.
		if not useSplit then
			if max <= 0 or resolved == "none" or (idle and not hovered and inkMode ~= "steps" and PowerResting(power, max, kind)) then
				Segment(fs, 1, 1, 1, 1, "")
				return
			end
			if resolved == "percent" and decimals == 0 and (inkMode == "match" or inkMode == "power") then
				local r, g, b
				if inkMode == "power" then r, g, b = Units.PowerInk(kind) else r, g, b = Rgb(BONE) end
				Segment(fs, r, g, b, 1, "%d%%", power <= 0 and 0 or floor(power / max * 100 + 0.5))
				return
			end
			if resolved == "current" and inkMode == "steps" and idle and not hovered and style == "short" and power < 10000 then
				local ink = LegacyPowerInk(power, max)
				if ink then Segment(fs, 1, 1, 1, 1, "|cff%s%.14g|r", ink, power) else Segment(fs, 1, 1, 1, 1, "") end
				return
			end
		end

		local s = powerReading
		s.mode, s.kind, s.style, s.decimals, s.sep, s.inkMode = mode, kind, style, decimals, sep, inkMode
		s.idle, s.hovered, s.split, s.restingMode = idle, hovered, useSplit, restingMode
		local mainText, splitText = T.PowerText(power, max, s)
		Segment(fs, 1, 1, 1, 1, mainText)
		if splitFs then Segment(splitFs, 1, 1, 1, 1, splitText or "") end
		return
	end

	fs.shyPower = nil
	local resolved = PowerMode(mode, kind)
	if resolved == "none" then
		if segs then ClearRest(segs) end
		Segment(fs, 1, 1, 1, 1, "")
		if splitFs then Segment(splitFs, 1, 1, 1, 1, "") end
		return
	end

	local c = Curves()
	local alpha = (idle and not hovered) and UnitPowerPercent(unit, nil, false, c.active) or 1
	local r, g, b
	if inkMode == "steps" then
		local curve = c.power
		r = UnitPowerPercent(unit, nil, false, curve[1])
		g = UnitPowerPercent(unit, nil, false, curve[2])
		b = UnitPowerPercent(unit, nil, false, curve[3])
		if idle and not hovered then alpha = UnitPowerPercent(unit, nil, false, curve[4]) end
	elseif inkMode == "gradient" then
		local curve = c.gradient
		r = UnitPowerPercent(unit, nil, false, curve[1])
		g = UnitPowerPercent(unit, nil, false, curve[2])
		b = UnitPowerPercent(unit, nil, false, curve[3])
	elseif inkMode == "power" then
		r, g, b = Units.PowerInk(kind)
	else
		r, g, b = Rgb(BONE)
	end

	local pctFmt = decimals == 1 and "%.1f%%" or "%.0f%%"
	local exact = EXACT_MODES[resolved] == true

	-- Single-piece secret modes need only the primary font string.
	if not useSplit and (resolved == "percent" or resolved == "current" or resolved == "exactcur"
		or resolved == "missing" or resolved == "exactmiss") then
		if segs then ClearRest(segs) end
		if resolved == "percent" then
			Segment(fs, r, g, b, alpha, pctFmt, UnitPowerPercent(unit, nil, false, CurveConstants.ScaleTo100))
		elseif resolved == "missing" or resolved == "exactmiss" then
			local lr, lg, lb = Rgb(LOST)
			local miss = SecretAmount(UnitPowerMissing(unit), style, exact)
			Segment(fs, lr, lg, lb, UnitPowerPercent(unit, nil, false, c.hurt), "-%s", miss)
		elseif inkMode == "steps" and not exact and style == "short" then
			Segment(fs, r, g, b, alpha, "%s", power)
		else
			local out, raw = SecretAmount(power, style, exact)
			if raw then Segment(fs, r, g, b, alpha, "%s", out) else Segment(fs, r, g, b, alpha, out) end
		end
		return
	end

	-- Multi-piece secret modes borrow or request the full segment row.
	if not segs and opts and opts.segsFn then segs = opts.segsFn() end
	if not segs then
		-- Fallback if no segment row was supplied: show current or percent alone.
		Segment(fs, r, g, b, alpha, pctFmt, UnitPowerPercent(unit, nil, false, CurveConstants.ScaleTo100))
		return
	end

	local dr, dg, dbCol = Rgb(DIM)
	local slash = sep == "compact" and "/" or " / "
	local div = sep == "compact" and " \194\183 " or " | "
	local percent = UnitPowerPercent(unit, nil, false, CurveConstants.ScaleTo100)
	local splitDone = false
	staged.n = 0

	if resolved == "percent" then
		Stage(r, g, b, alpha, pctFmt, percent)
	elseif resolved == "current" or resolved == "exactcur" then
		StageAmount(r, g, b, alpha, power, style, exact)
		if useSplit and restingMode == "percent" and exact then
			Segment(splitFs, r, g, b, alpha, pctFmt, percent)
			splitDone = true
		end
	elseif resolved == "both" or resolved == "exact" then
		StageAmount(dr, dg, dbCol, alpha, max, style, exact)
		Stage(dr, dg, dbCol, alpha, slash)
		StageAmount(r, g, b, alpha, power, style, exact)
		if useSplit and restingMode == "percent" and exact then
			Segment(splitFs, r, g, b, alpha, pctFmt, percent)
			splitDone = true
		end
	elseif resolved == "curpct" then
		if useSplit then
			StageAmount(r, g, b, alpha, power, style, false)
			Segment(splitFs, r, g, b, alpha, pctFmt, percent)
			splitDone = true
		elseif sep == "parens" then
			Stage(r, g, b, alpha, " (" .. pctFmt .. ")", percent)
			StageAmount(r, g, b, alpha, power, style, false)
		else
			Stage(r, g, b, alpha, pctFmt, percent)
			Stage(dr, dg, dbCol, alpha, div)
			StageAmount(r, g, b, alpha, power, style, false)
		end
	elseif resolved == "bothpct" or resolved == "exactall" then
		if useSplit then
			StageAmount(dr, dg, dbCol, alpha, max, style, exact)
			Stage(dr, dg, dbCol, alpha, slash)
			StageAmount(r, g, b, alpha, power, style, exact)
			Segment(splitFs, r, g, b, alpha, pctFmt, percent)
			splitDone = true
		elseif sep == "parens" then
			Stage(r, g, b, alpha, " (" .. pctFmt .. ")", percent)
			StageAmount(dr, dg, dbCol, alpha, max, style, exact)
			Stage(dr, dg, dbCol, alpha, slash)
			StageAmount(r, g, b, alpha, power, style, exact)
		else
			Stage(r, g, b, alpha, pctFmt, percent)
			Stage(dr, dg, dbCol, alpha, div)
			StageAmount(dr, dg, dbCol, alpha, max, style, exact)
			Stage(dr, dg, dbCol, alpha, slash)
			StageAmount(r, g, b, alpha, power, style, exact)
		end
	elseif resolved == "missing" or resolved == "exactmiss" then
		local lr, lg, lb = Rgb(LOST)
		local miss = SecretAmount(UnitPowerMissing(unit), style, exact)
		Stage(lr, lg, lb, UnitPowerPercent(unit, nil, false, c.hurt), "-%s", miss)
	end
	Flush(segs, side)
	if splitFs and not splitDone then Segment(splitFs, 1, 1, 1, 1, "") end
end

-- Druid mana: on a druid's own frame while shapeshifted

function T.WriteDruid(fs, hovered)
	if not fs then return end
	local db = ns.T and ns.T.db
	local mode = (db and db.druidText) or "plain"
	if hovered and db and db.powerHover and db.powerHover ~= "off" then
		mode = db.powerHover
	end
	local style = (db and db.numberStyle) or "short"
	local decimals = (db and db.decimals) or 0
	local sep = (db and db.separator) or "slash"
	local inkMode = (db and db.powerInk) or "match"

	local mana, max = UnitPower("player", Enum.PowerType.Mana), UnitPowerMax("player", Enum.PowerType.Mana)
	if Secret(mana, max) then
		fs.shyPower = nil
		if mode == "percent" then
			local r, g, b
			if inkMode == "power" then r, g, b = Units.PowerInk(Enum.PowerType.Mana) else r, g, b = Rgb(BONE) end
			Segment(fs, r, g, b, 1, decimals == 1 and "%.1f%%" or "%.0f%%",
				UnitPowerPercent("player", Enum.PowerType.Mana, false, CurveConstants.ScaleTo100))
		else
			Segment(fs, 1, 1, 1, 1, "")
		end
		return
	end
	if fs.shyPower == mana and fs.shyPowerMax == max and fs.shyDruidMode == mode and fs.shyDruidStyle == style
		and fs.shyDruidDec == decimals and fs.shyDruidSep == sep and fs.shyDruidInk == inkMode
		and fs.shyDruidHov == (hovered == true) then return end
	fs.shyPower, fs.shyPowerMax, fs.shyDruidMode, fs.shyDruidStyle = mana, max, mode, style
	fs.shyDruidDec, fs.shyDruidSep, fs.shyDruidInk, fs.shyDruidHov = decimals, sep, inkMode, hovered == true

	if max <= 0 or mode == "none" then
		Segment(fs, 1, 1, 1, 1, "")
		return
	end
	if mode == "plain" then
		Segment(fs, 1, 1, 1, 1, "%.14g/%.14g", mana, max)
		return
	end
	local s = powerReading
	s.mode, s.kind, s.style, s.decimals, s.sep = mode, Enum.PowerType.Mana, style, decimals, sep
	s.inkMode = inkMode == "match" and "power" or inkMode
	s.idle, s.hovered, s.split, s.restingMode = false, true, false, nil
	Segment(fs, 1, 1, 1, 1, (T.PowerText(mana, max, s)))
end
