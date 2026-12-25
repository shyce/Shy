-- Shows the content of the game's tooltips in Shy.Hover cards. The game still builds and places the tooltip. It's
-- only hidden with alpha ("veiled"), so IsShown stays true, and the card is anchored to its corner.
--   GameTooltip, SettingsTooltip   a card in the tooltip's place (Shy.Hover.Show)
--   ItemRefTooltip                 a card that stays until closed (Shy.Hover.Stay). The tooltip still takes the mouse
--   ShoppingTooltip1/2             cards beside the main one (Shy.Hover.Beside), when they're needed
--
-- An item's card shows the stat changes as "bands", with the equipped items beside it (Compare.lua). Unit.lua
-- turns a unit's card into a name plate.
--
-- Say returns nil when a card can't show everything: a secret line, an anchor that's restricted or secret, or an
-- embedded frame (bar, money, reward, widget). The real tooltip shows instead. Any value read from a tooltip can be
-- secret, so reading runs under pcall.
--
-- The game rewrites a shown tooltip five times a second. Two schemes keep that cheap: a card is only rebuilt when
-- something it shows has changed (see Shows), and its tables are recycled (see `rec`).

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local Wing = {}
ns.Wing = Wing

local LONG = 48              -- characters: a longer (or wrapped) line is a paragraph
local CHECK = 0.2            -- seconds between checks for changes
local LINGER = 0.4           -- seconds to fade out
local TEXTURES = 30          -- line textures the game makes per tooltip
local LEAST = 170            -- minimum width of an item's card, equipped ones too, so they match

-- Tooltip anchor type -> the corner nearest its owner. The card uses the same corner.
local CORNERS = {
	ANCHOR_RIGHT = "BOTTOMLEFT", ANCHOR_TOPLEFT = "BOTTOMLEFT", ANCHOR_CURSOR_RIGHT = "BOTTOMLEFT",
	ANCHOR_LEFT = "BOTTOMRIGHT", ANCHOR_TOPRIGHT = "BOTTOMRIGHT", ANCHOR_CURSOR_LEFT = "BOTTOMRIGHT",
	ANCHOR_TOP = "BOTTOM", ANCHOR_CURSOR = "BOTTOM",
	ANCHOR_BOTTOM = "TOP", ANCHOR_BOTTOMRIGHT = "TOPLEFT", ANCHOR_BOTTOMLEFT = "TOPRIGHT",
}

-- Timers for ShyMonitor. READ and NEW time a whole update: READ when the tooltip is about the same thing as before,
-- NEW when it isn't. The rest time single steps.
local READ = Shy.Clock("tip: a tooltip read again")
local NEW = Shy.Clock("tip: a tooltip read, something new")
local SAID = Shy.Clock("tip: what the tooltip says, gathered")
local FOUND = Shy.Clock("tip: a card said before, found")
local STOOD = Shy.Clock("tip: the card put up")
local BESIDE = Shy.Clock("tip: the cards beside")
local SHOWS = Shy.Clock("tip: what the tooltip shows, read")

-- Returns Lua's memory in KB for Lap, or nil unless the monitor is measuring it.
local function Heap()
	return Shy.ClockDetail() and collectgarbage("count") or nil
end
local function Lap(clock, from, heap)
	clock:Lap(debugprofilestop() - from, heap and (collectgarbage("count") - heap) or nil)
end

-- Goes up when something a card shows but its tooltip doesn't may have changed: your gear, talents, keys or stat
-- weights, or an item's data arriving. Cards and comparisons cached under an older count are rebuilt.
local beyond = 0
local function Beyond() beyond = beyond + 1 end

-- SHY_GEAR also fires when ShyGear finishes judging one more item. If its stamp hasn't changed, only the comparisons
-- it couldn't answer before are dropped (Unsaid).
local gearAt
local Unsaid   -- defined with the card cache
local function GearChanged()
	local gear = Shy.addons.Gear
	local stamp = gear and gear.Stamp and gear:Stamp()
	if stamp ~= nil and stamp == gearAt then
		if Unsaid then Unsaid() end
		return
	end
	gearAt = stamp
	Beyond()
end

-- Items whose name or quality a card is still missing. The game reports every item it loads, for the auction house
-- and bank too, so only these move `beyond`.
local awaited = { ids = {}, n = 0, MOST = 32 }
function ns.Await(id)
	if type(id) ~= "number" or issecretvalue(id) or awaited.ids[id] or C_Item.IsItemDataCachedByID(id) then return end
	if awaited.n >= awaited.MOST then
		wipe(awaited.ids)
		awaited.n = 0
	end
	awaited.ids[id], awaited.n = true, awaited.n + 1
end
local function Arrived(_, _, id)
	if id == nil or not awaited.ids[id] then return end
	awaited.ids[id], awaited.n = nil, awaited.n - 1
	Beyond()
end

local clock                  -- runs Watch every frame while a card is up
local hosts = {}             -- one per replaced tooltip (see Hosts)
local veiled = setmetatable({}, { __mode = "k" })     -- tooltip -> true while hidden with alpha
local sideSaid = setmetatable({}, { __mode = "k" })   -- comparison tooltip -> content of the card in its place
local told = {}              -- errors already reported

local function On()
	return T.db ~= nil and T.db.replace == true and Shy.Hover ~= nil
end

local function Veil(tip)
	veiled[tip] = true
	tip:SetAlpha(0)
end

local function Unveil(tip)
	if not veiled[tip] then return end
	veiled[tip] = nil
	tip:SetAlpha(1)
end

local function Tell(err)
	err = tostring(err)
	if told[err] then return end
	told[err] = true
	geterrorhandler()("ShyTip's wing: " .. err)
end

-- Reading a tooltip

local function Near(a, b) return math.abs(a - b) < 0.02 end

-- Table pools and scratch tables, kept in one table because Lua limits how many locals a function can use.
--
-- A card is a content table holding a body of sections, each with an array of rows. `owned` marks the ones that came
-- from a pool: "c" content, "s" section, "a" array, "r" row. Sections made elsewhere (Shy.Tips, Unit.lua) aren't
-- marked, so Recycle leaves them alone. It only takes a card back once nothing shows or caches it.
local rec = {
	owned = setmetatable({}, { __mode = "k" }),
	hosted = setmetatable({}, { __mode = "k" }),          -- tooltips that get a card
	shoppingOwner = setmetatable({}, { __mode = "k" }),   -- comparison tooltip -> the tooltip it belongs to
	markSig = setmetatable({}, { __mode = "k" }),         -- color -> its text in an IconSeat's sig
	compareArg = {}, plateArg = {}, quality = {},
	content = Shy.Pool.New(8, function(c)   -- keeps the body table
		local b = c.body
		wipe(c)
		if b then wipe(b) end
		c.body = b
	end),
	sec = Shy.Pool.New(32), arr = Shy.Pool.New(32), row = Shy.Pool.New(128),
}
local Recycle   -- defined with the card cache

local function LeadingSpaces(text)
	if text:byte(1) ~= 32 then return 0 end
	local i, len = 2, #text
	while i <= len and text:byte(i) == 32 do i = i + 1 end
	return i - 1
end

-- `fixed` promises the content won't change once shown, so Shy.Hover can skip drawing the same card twice.
local function AcquireContent()
	local c = rec.content:Get()
	c.card, c.fixed, c.body = true, true, c.body or {}
	rec.owned[c] = "c"
	return c
end

local function Owned(pool, kind)
	local t = pool:Get()
	rec.owned[t] = kind
	return t
end
local function AcquireSection() return Owned(rec.sec, "s") end
local function AcquireArray() return Owned(rec.arr, "a") end
local function AcquireRow() return Owned(rec.row, "r") end

-- Returns a shared { r, g, b } table for a color. Never change it.
local inks = { n = 0, MOST = 64, by = {} }
local function Inked(r, g, b)
	local reds = inks.by[r]
	local greens = reds and reds[g]
	local ink = greens and greens[b]
	if ink then return ink end
	if inks.n >= inks.MOST then
		wipe(inks.by)
		inks.n = 0
	end
	reds = inks.by[r] or {}
	inks.by[r] = reds
	greens = reds[g] or {}
	reds[g] = greens
	ink = { r, g, b }
	greens[b], inks.n = ink, inks.n + 1
	return ink
end
ns.Inked = Inked

-- Returns a line's color, or nil for white and gold, the default text colors. The second return is true for gold.
local function Meaning(r, g, b)
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or type(r) ~= "number" then return nil end
	if Near(r, 1) and Near(g, 1) and Near(b, 1) then return nil end
	local nr, ng, nb = rec.nr, rec.ng, rec.nb
	if not nr then
		nr, ng, nb = NORMAL_FONT_COLOR:GetRGB()
		rec.nr, rec.ng, rec.nb = nr, ng, nb
		rec.gold = Inked(nr, ng, nb)
	end
	if Near(r, nr) and Near(g, ng) and Near(b, nb) then return nil, true end
	return Inked(r, g, b)
end

local function GoldInk()
	if not rec.gold then
		local nr, ng, nb = NORMAL_FONT_COLOR:GetRGB()
		rec.nr, rec.ng, rec.nb = nr, ng, nb
		rec.gold = Inked(nr, ng, nb)
	end
	return rec.gold
end

function ns.QualityInk(quality)
	if type(quality) ~= "number" or issecretvalue(quality) then return nil end
	local kept = rec.quality[quality]
	if kept == nil then
		local about = ColorManager.GetColorDataForItemQuality(quality)
		kept = about and Inked(about.color:GetRGB()) or false
		rec.quality[quality] = kept
	end
	return kept or nil
end

-- Strips line breaks from both ends. Also returns whether it started with one: the game does that to leave a gap
-- above a line, as in recipes.
local function Unbroken(text)
	if not text:find("\n", 1, true) then return text, false end
	local gap = text:find("^%s*\n") ~= nil
	return (text:gsub("^%s*\n", ""):gsub("\n%s*$", "")), gap
end

-- Returns the tooltip's lines, or nil if any is secret. The next read refills the same tables, so don't keep them.
--   gap                 starts with a gap, so it begins a new section
--   left, rightString   the font strings
--   picture             the texture drawn beside it (set by Pictures)
local pools = {}
local function Lines(tip)
	local n = tip:NumLines()
	if issecretvalue(n) or type(n) ~= "number" or n < 1 then return nil end
	local lines = pools[tip]
	if not lines then
		lines = {}
		pools[tip] = lines
	end
	for i = #lines, n + 1, -1 do lines[i] = nil end
	for i = 1, n do
		local left, right = tip:GetLeftLine(i), tip:GetRightLine(i)
		if type(left) ~= "table" then return nil end
		local text = left:GetText()
		if issecretvalue(text) then return nil end
		local color, gold = Meaning(left:GetTextColor())
		local words, gap = Unbroken(text or "")
		local line = lines[i]
		if not line then
			line = {}
			lines[i] = line
		end
		line.text, line.gap, line.color, line.gold, line.left = words, gap, color, gold, left
		line.right, line.rightColor, line.rightString, line.picture = nil, nil, nil, nil
		if type(right) == "table" then
			local shown = right:IsShown()
			if issecretvalue(shown) then return nil end
			if shown then
				local said = right:GetText()
				if issecretvalue(said) then return nil end
				if said and said ~= "" then
					line.right, line.rightColor, line.rightString = said, Meaning(right:GetTextColor()), right
				end
			end
		end
	end
	return lines
end

-- True when the tooltip holds a frame a card can't show.
local function Formless(tip)
	local inserted = tip.insertedFrames
	if type(inserted) == "table" and #inserted > 0 then return true end   -- progress bar, widgets
	if tip.shownMoneyFrames then return true end                          -- money frame
	local item = tip.ItemTooltip
	if type(item) == "table" and item:IsShown() then return true end      -- embedded reward
	local pool = tip.statusBarPool
	if type(pool) == "table" and pool:GetNumActive() > 0 then return true end
	return false
end

-- True when nothing can be anchored to the tooltip.
local function Unplaceable(tip)
	local restricted, secret = tip:IsAnchoringRestricted(), tip:IsAnchoringSecret()
	if issecretvalue(restricted) or issecretvalue(secret) then return true end
	return restricted or secret
end

-- Returns the tooltip's first info, that info's data, and every line's data record by line index. The next read
-- refills the same table of records.
local kindsOf = {}
local NO_KINDS = {}          -- read only
local function Data(tip)
	local kinds = kindsOf[tip]
	if not kinds then
		kinds = {}
		kindsOf[tip] = kinds
	end
	wipe(kinds)
	local list = tip.infoList
	if type(list) ~= "table" then return nil, nil, kinds end
	local first, data
	for index, info in ipairs(list) do
		local d = info.tooltipData
		if not issecretvalue(d) and type(d) == "table" then
			if index == 1 then first, data = info, d end
			local written = d.lines
			if not issecretvalue(written) and type(written) == "table" then
				for _, line in ipairs(written) do
					local at = line.lineIndex
					if not issecretvalue(at) and type(at) == "number" then kinds[at] = line end
				end
			end
		end
	end
	return first, data, kinds
end

-- Returns nil for a secret value.
local function Open(value)
	if issecretvalue(value) then return nil end
	return value
end

local function AuraWord(info)
	local getter = Open(info.getterName)
	if type(getter) == "string" then
		if getter:find("Debuff", 1, true) then return "Debuff" end
		if getter:find("Buff", 1, true) then return "Buff" end
	end
	local args = Open(info.getterArgs)
	if type(args) == "table" then
		for i = 1, args.n or #args do
			local arg = Open(args[i])
			if type(arg) == "string" then
				if arg:find("HARMFUL", 1, true) then return "Debuff" end
				if arg:find("HELPFUL", 1, true) then return "Buff" end
			end
		end
	end
	return "Effect"
end

local function UnitWord(tip)
	local _, unit = tip:GetUnit()
	if issecretvalue(unit) or not unit then return "Creature" end
	local player = UnitIsPlayer(unit)
	if issecretvalue(player) then return "Creature" end
	if player then return "Player" end
	local reaction = UnitReaction(unit, "player")
	if issecretvalue(reaction) or type(reaction) ~= "number" then return "Creature" end
	return reaction <= 3 and "Enemy" or reaction == 4 and "Neutral" or "Friendly"
end

-- Aura time left to the minute. The game's tooltip rounds to whole hours.
--   Left(info)    seconds left on the tooltip's aura, or nil if it can't be read or never ends
--   Line(text)    whether this is the game's time remaining line
--   BY_ID, BY_INDEX   the getters it can read. BY_INDEX holds each one's default filter, false for none
local AuraTime = { patterns = nil,
	BY_ID = { GetUnitBuffByAuraInstanceID = true, GetUnitDebuffByAuraInstanceID = true, GetUnitAuraByAuraInstanceID = true },
	BY_INDEX = { GetUnitAura = false, GetUnitBuff = "HELPFUL", GetUnitDebuff = "HARMFUL" } }
function AuraTime.Left(info)
	local getter, args = Open(info.getterName), Open(info.getterArgs)
	if type(getter) ~= "string" or type(args) ~= "table" then return nil end
	local unit, which = Open(args[1]), Open(args[2])
	if type(unit) ~= "string" or which == nil then return nil end
	local ok, aura
	if AuraTime.BY_ID[getter] then
		ok, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, which)
	elseif AuraTime.BY_INDEX[getter] ~= nil then
		local filter = Open(args[3])
		if type(filter) ~= "string" then filter = AuraTime.BY_INDEX[getter] or nil end
		ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, which, filter)
	end
	if not ok or type(aura) ~= "table" or issecretvalue(aura) then return nil end
	local ends, lasts = Open(aura.expirationTime), Open(aura.duration)
	if type(ends) ~= "number" or type(lasts) ~= "number" or lasts <= 0 or ends <= 0 then return nil end
	return math.max(0, ends - GetTime())
end
function AuraTime.Line(text)
	local patterns = AuraTime.patterns
	if not patterns then
		patterns = {}
		for _, said in ipairs({ SPELL_TIME_REMAINING_SEC, SPELL_TIME_REMAINING_MIN, SPELL_TIME_REMAINING_HOURS, SPELL_TIME_REMAINING_DAYS }) do
			if type(said) == "string" then
				-- "%d |4hour:hours; remaining" becomes "^%d+ .- remaining$". \001 and \002 hold places during escaping.
				local p = said:gsub("|4[^;]*;", "\001"):gsub("%%d", "\002"):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
				p = p:gsub("\001", ".-"):gsub("\002", "%%d+")
				patterns[#patterns + 1] = "^" .. p .. "$"
			end
		end
		AuraTime.patterns = patterns
	end
	for _, p in ipairs(patterns) do
		if text:match(p) then return true end
	end
	return false
end

-- Returns what the tooltip is about as a word, its icon, and true for a unit. nil for kinds not listed here.
local function Kind(tip, info, data)
	local K = Enum.TooltipDataType
	local kind, id = Open(data.type), Open(data.id)
	if kind == nil then return nil end
	if kind == K.Unit then
		-- Unit functions can error on a unit the tooltip still names.
		local ok, word = pcall(UnitWord, tip)
		return ok and word or "Creature", nil, true
	end
	if type(id) ~= "number" then return nil end
	if kind == K.Item then return "Item", Open(C_Item.GetItemIconByID(id)) end
	if kind == K.Spell then return "Spell", Open((C_Spell.GetSpellTexture(id))) end
	if kind == K.UnitAura then return AuraWord(info), Open((C_Spell.GetSpellTexture(id))) end
	return nil
end

-- Returns a "seat" (a drawing for one of Shy.Hover's icon spaces) with an icon in a Shy.Slot. Cached.
--   mark   the item's quality color, or nil
--   worn   adds a tick, for an equipped item
local TICK, TICK_SHADE = 11, 20   -- the tick, and the dark glow behind it
local seats = { n = 0, MOST = 256, plain = {}, by = {} }

local function IconSeat(file, mark, worn)
	local isWorn = worn == true
	if not mark and not isWorn then
		local kept = seats.plain[file]
		if kept then return kept end
		if seats.n >= seats.MOST then
			wipe(seats.plain)
			wipe(seats.by)
			seats.n = 0
		end
		local sig = "icon:" .. tostring(file)
		kept = { key = "shytip-icon", sig = sig, set = function(seat)
			if not seat.picture then
				seat.picture = seat:CreateTexture(nil, "ARTWORK")
				seat.picture:SetAllPoints()
				seat.slot = Shy.Slot.New(seat, { icon = seat.picture, hover = false })
			end
			seat.picture:SetTexture(file)
			seat.slot:Mark()
			if seat.badge then seat.badge:SetShown(false) end
		end }
		seats.plain[file], seats.n = kept, seats.n + 1
		return kept
	end
	local msig = ""
	if mark then
		msig = rec.markSig[mark]
		if not msig then
			msig = (":%.2f,%.2f,%.2f"):format(mark[1], mark[2], mark[3])
			rec.markSig[mark] = msig
		end
	end
	local sig = "icon:" .. tostring(file) .. msig .. (isWorn and ":worn" or "")
	local kept = seats.by[sig]
	if kept then return kept end
	if seats.n >= seats.MOST then
		wipe(seats.plain)
		wipe(seats.by)
		seats.n = 0
	end
	kept = { key = "shytip-icon", sig = sig, set = function(seat)
		if not seat.picture then
			seat.picture = seat:CreateTexture(nil, "ARTWORK")
			seat.picture:SetAllPoints()
			seat.slot = Shy.Slot.New(seat, { icon = seat.picture, hover = false })
		end
		seat.picture:SetTexture(file)
		if mark then seat.slot:Mark(mark[1], mark[2], mark[3]) else seat.slot:Mark() end
		if isWorn and not seat.badge then
			-- Above the slot's textures. The glow keeps the tick readable on any icon.
			local badge = CreateFrame("Frame", nil, seat)
			badge:SetSize(TICK, TICK)
			badge:SetPoint("CENTER", seat, "BOTTOMRIGHT", -2, 2)
			badge:SetFrameLevel(seat:GetFrameLevel() + 5)
			local shade = badge:CreateTexture(nil, "ARTWORK", nil, 1)
			shade:SetSize(TICK_SHADE, TICK_SHADE)
			shade:SetPoint("CENTER")
			shade:SetTexture(Shy.MEDIA .. "Glow")
			shade:SetVertexColor(0, 0, 0, 0.9)
			local tick = badge:CreateTexture(nil, "ARTWORK", nil, 2)
			tick:SetAllPoints()
			Shy.Hover.Glyph(tick, "check", TICK)
			seat.badge = badge
		end
		if seat.badge then seat.badge:SetShown(isWorn) end
	end }
	seats.by[sig], seats.n = kept, seats.n + 1
	return kept
end

ns.IconSeat = IconSeat

-- A seat for a texture the tooltip drew beside a line.
local function PictureSeat(about)
	return { key = "shytip-picture", sig = "picture:" .. tostring(about.atlas or about.file), set = function(seat)
		if not seat.picture then
			seat.picture = seat:CreateTexture(nil, "ARTWORK")
			seat.picture:SetPoint("TOPLEFT", 1, -1)
			seat.picture:SetPoint("BOTTOMRIGHT", -1, 1)
		end
		if about.atlas then seat.picture:SetAtlas(about.atlas) else seat.picture:SetTexture(about.file) end
		seat.picture:SetVertexColor(about.r, about.g, about.b)
	end }
end

local lineArt = setmetatable({}, { __mode = "k" })   -- tooltip -> its line textures. `whole` once all are found

local function LineArt(tip, name)
	local list = lineArt[tip]
	if not list or list.name ~= name then
		list = { name = name, names = {} }
		for i = 1, TEXTURES do list.names[i] = name .. "Texture" .. i end
		lineArt[tip] = list
	end
	if list.whole then return list end
	local whole = true
	for i = 1, TEXTURES do
		if list[i] == nil then list[i] = _G[list.names[i]] end
		if list[i] == nil then whole = false end
	end
	list.whole = whole
	return list
end

-- Sets `picture` on each line that has a texture anchored to it.
local lineAt = {}            -- font string -> line index, refilled on each read
local function Pictures(tip, lines)
	local name = tip:GetName()
	if type(name) ~= "string" then return end
	local at = lineAt
	wipe(at)
	for index, line in ipairs(lines) do
		at[line.left] = index
		if line.rightString then at[line.rightString] = index end
	end
	local art = LineArt(tip, name)
	for i = 1, TEXTURES do
		local texture = art[i]
		if type(texture) == "table" and texture:IsShown() then
			local _, to = texture:GetPoint(1)
			local index = not issecretvalue(to) and to and at[to]
			if index then
				local r, g, b = texture:GetVertexColor()
				if issecretvalue(r) then r, g, b = 1, 1, 1 end
				lines[index].picture = { atlas = Open(texture:GetAtlas()), file = Open(texture:GetTexture()), r = r, g = g, b = b }
			end
		end
	end
end

-- Length of the text without color, texture and link codes.
local function Seen(text)
	if not text:find("|", 1, true) then return #text end
	return #UI.PlainText(text)
end

-- True for the line the beta's issue reporter adds to tooltips ("Press F6 to submit an issue for this ...").
local function Reporter(text)
	local reporter = PTR_IssueReporter
	if type(reporter) ~= "table" then return false end
	local part = reporter.BugTooltipPartialString
	return (type(part) == "string" and text:find(part, 1, true) ~= nil) or text == reporter.MissingBindTooltipString
end

-- The item's quality color, or nil below uncommon.
local function Quality(data)
	local id = Open(data.id)
	if type(id) ~= "number" then return nil end
	local quality = Open(C_Item.GetItemQualityByID(id))
	if type(quality) ~= "number" or quality < Enum.ItemQuality.Uncommon then return nil end
	return ns.QualityInk(quality)
end

-- Whether the comma-separated list `text` contains `want`. 44 is a comma.
local function HasId(text, want)
	local len, pos = #text, 1
	while true do
		local s, e = text:find(want, pos, true)
		if not s then return false end
		if (s == 1 or text:byte(s - 1) == 44) and (e == len or text:byte(e + 1) == 44) then return true end
		pos = e + 1
	end
end

-- Returns a spell's school mask from Data/Schools.lua. Spells that aren't listed are physical (1).
local schools = {}
local function School(id)
	local data = ns.schools
	if not data then return nil end
	local mask = schools[id]
	if mask then return mask end
	local want = tostring(id)
	mask = 1
	for each, lines in pairs(data) do
		for i = 1, #lines do
			if HasId(lines[i], want) then
				mask = each
				break
			end
		end
		if mask ~= 1 then break end
	end
	schools[id] = mask
	return mask
end

-- Whether the game is showing comparison tooltips for this one.
local function Comparing(tip)
	local list = tip.shoppingTooltips
	if type(list) ~= "table" then return false end
	for _, side in ipairs(list) do
		if side:IsShown() and side:IsOwned(tip) then return true end
	end
	return false
end

-- Whether two cards would look the same. Tables with a `sig` (seats, added sections) are compared by it alone, any two
-- functions count as equal, and secrets never do.
local DEEP = 12
local function Same(a, b, depth)
	if issecretvalue(a) or issecretvalue(b) then return false end
	local kind = type(a)
	if kind ~= "table" or type(b) ~= "table" then
		return a == b or ((kind == "function" or kind == "userdata") and type(b) == kind)
	end
	if a == b then return true end
	depth = (depth or 0) + 1
	if depth > DEEP then return false end
	if a.sig ~= nil or b.sig ~= nil then return a.sig == b.sig end
	local n = 0
	for key, value in pairs(a) do
		n = n + 1
		if not Same(value, b[key], depth) then return false end
	end
	for _ in pairs(b) do n = n - 1 end
	return n == 0
end
ns.Same = Same

-- Meaning for a color from tooltip data, where a missing color means gold.
local function Ink(color)
	if issecretvalue(color) or type(color) ~= "table" then return Meaning(NORMAL_FONT_COLOR:GetRGB()) end
	return Meaning(color:GetRGB())
end

-- Returns the card for an equipped item, or nil if its data is missing or secret. It's built from the item's data, so
-- it doesn't need a comparison tooltip. A tab, a tick and a grey light tell it from the main card.
local function Worn(item)
	local guid, link = Open(item.guid), Open(item.hyperlink)
	local data
	if guid then
		data = C_TooltipInfo.GetItemByGUID(guid)
	elseif type(link) == "string" and link ~= "" then
		data = C_TooltipInfo.GetHyperlink(link)
	end
	if issecretvalue(data) or type(data) ~= "table" then return nil end
	local written, id = Open(data.lines), Open(data.id)
	if type(written) ~= "table" or type(id) ~= "number" then return nil end
	local L = Enum.TooltipDataLineType
	local GOLD = GoldInk()
	local content = AcquireContent()
	content.tab, content.light, content.about, content.least = EQUIPPED, C.dim, "Worn:" .. id, LEAST
	local body = content.body
	local rows
	for _, line in ipairs(written) do
		local what, text, right = line.type, line.leftText, line.rightText
		if issecretvalue(what) or issecretvalue(text) or issecretvalue(right) then
			Recycle(content)
			return nil
		end
		if type(text) ~= "string" then text = "" end
		if type(right) ~= "string" or right == "" then right = nil end
		local gap
		text, gap = Unbroken(text)
		if gap then rows = nil end
		if not content.title then
			if text == "" then
				Recycle(content)
				return nil
			end
			content.title, content.titleColor = text, Ink(line.leftColor)
		elseif what == L.SellPrice then
			-- Left out: it doesn't help you compare.
		elseif what == L.Separator or what == L.Blank or ((text == "" or text == " ") and not right) then
			rows = nil
		else
			if not rows then
				rows = AcquireArray()
				local sec = AcquireSection()
				sec.rows = rows
				body[#body + 1] = sec
			end
			local blanks = LeadingSpaces(text)
			local color, gold = Ink(line.leftColor)
			local row = AcquireRow()
			row.text = blanks == 0 and text or text:sub(blanks + 1)
			row.indent = math.floor(blanks / 3)
			row.color = color or (gold and GOLD) or nil
			row.right = right
			row.rightColor = right and Ink(line.rightColor) or nil
			rows[#rows + 1] = row
		end
	end
	if not content.title then
		Recycle(content)
		return nil
	end
	ns.Await(id)
	local icon = Open(C_Item.GetItemIconByID(id))
	if icon then content.seat = IconSeat(icon, content.titleColor, true) end
	return content
end

-- Cards for equipped items, by GUID or link. Cleared when `beyond` changes.
local wear = { cards = {}, n = 0, at = -1, MOST = 8 }

local function WornKept(item)
	local key = Open(item.guid) or Open(item.hyperlink)
	if type(key) ~= "string" or key == "" then return Worn(item) end
	if wear.at ~= beyond then
		wipe(wear.cards)
		wear.n, wear.at = 0, beyond
	end
	local content = wear.cards[key]
	if not content then
		content = Worn(item)
		if not content then return nil end
		if wear.n >= wear.MOST then
			wipe(wear.cards)
			wear.n = 0
		end
		wear.cards[key], wear.n = content, wear.n + 1
	end
	return content
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: what you wear, as cards", function()
		wipe(wear.cards)
		wear.n = 0
	end, function() return wear.n end)
	Shy.Memory.Cache("tip: line colors", function()
		wipe(inks.by)
		inks.n = 0
	end, function() return inks.n end)
	Shy.Memory.Cache("tip: item pictures", function()
		wipe(seats.plain)
		wipe(seats.by)
		seats.n = 0
	end, function() return seats.n end)
end

-- Splits a price line into its label and coins, so the coins can go on the right. Returns nil for other lines.
-- A price range is a heading with no coins (""), then a minimum and a maximum. Pass `range` for the lines after it.
local priced   -- the sell price label with its colon, then the others without and with one
local function Price(words, range)
	if not priced then
		priced = { SELL_PRICE .. ":" }
		for _, label in ipairs({ MINIMUM, MAXIMUM }) do priced[#priced + 1], priced[#priced + 2] = label, label .. ":" end
	end
	local sold = priced[1]
	if words:find(sold, 1, true) == 1 then return SELL_PRICE, words:match("^%s*(.-)%s*$", #sold + 1) end
	if not range then return nil end
	for i = 2, #priced, 2 do
		local label, colon = priced[i], priced[i + 1]
		if words:find(colon, 1, true) == 1 then return label, words:match("^%s*(.-)%s*$", #colon + 1) end
	end
end

-- The last 16 comparisons (Compare.Read), by item GUID or link: the bands, the equipped items, and whether ShyGear had
-- no answer yet (`unsaid`). `quiet` is set if that's true of any. Cleared when `beyond` changes or ShyGear is turned on
-- or off. `order` and `atIdx` decide which to replace.
local compared = { bands = {}, worn = {}, unsaid = {}, order = {}, atIdx = 0, n = 0, at = -1, MOST = 16, quiet = false }
local RecycleCompared -- defined with the card cache

-- Returns a cached comparison, or saves one when `bands` is given.
local function Compared(key, bands, worn, quiet)
	if type(key) ~= "string" or key == "" then return nil end
	local gear = ns.GearSays() or false
	if compared.at ~= beyond or compared.gear ~= gear then
		for k, b in pairs(compared.bands) do
			if RecycleCompared then RecycleCompared(b, compared.worn[k]) end
		end
		wipe(compared.bands)
		wipe(compared.worn)
		wipe(compared.unsaid)
		wipe(compared.order)
		compared.n, compared.atIdx, compared.at, compared.gear, compared.quiet = 0, 0, beyond, gear, false
	end
	if not bands then
		local b = compared.bands[key]
		if not b then return nil end
		return b, compared.worn[key], compared.unsaid[key]
	end
	local oldB = compared.bands[key]
	if not oldB then
		compared.atIdx = compared.atIdx % compared.MOST + 1
		local evictKey = compared.order[compared.atIdx]
		if evictKey ~= nil then
			local eb, ew = compared.bands[evictKey], compared.worn[evictKey]
			compared.bands[evictKey], compared.worn[evictKey], compared.unsaid[evictKey] = nil, nil, nil
			if eb then
				if RecycleCompared then RecycleCompared(eb, ew) end
			else
				compared.n = compared.n + 1
			end
		else
			compared.n = compared.n + 1
		end
		compared.order[compared.atIdx] = key
	elseif oldB ~= bands and RecycleCompared then
		RecycleCompared(oldB, compared.worn[key])
	end
	compared.bands[key], compared.worn[key], compared.unsaid[key] = bands, worn, quiet and true or false
	if quiet then compared.quiet = true end
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: what an item stands against", function()
		wipe(compared.bands)
		wipe(compared.worn)
		wipe(compared.unsaid)
		wipe(compared.order)
		compared.n, compared.atIdx, compared.quiet = 0, 0, false
	end, function() return compared.n end)
end
-- Cards built from a comparison ShyGear hadn't answered yet (see Unsaid).
local quietCards = setmetatable({}, { __mode = "k" })

-- Returns an item's comparison bands, and sets content.worn to the equipped items it was compared with.
local function Against(content, key, info, data, side)
	local bands, keptWorn, quiet = Compared(key)
	if bands then
		content.worn = keptWorn
	else
		local arg = rec.compareArg
		arg.info, arg.data, arg.side = info, data, side
		local ok, read, worn, unsaid = pcall(ns.Compare.Read, arg)
		arg.info, arg.data, arg.side = nil, nil, nil
		if ok then
			bands, content.worn, quiet = read, worn, read ~= nil and unsaid
			if read then Compared(key, read, worn, unsaid) end
		else
			Tell(read)
		end
	end
	if quiet then quietCards[content] = true end
	return bands
end

-- tostring for a tooltip's owner, cached per frame.
local ownerWords = setmetatable({}, { __mode = "k" })
local function OwnerWord(owner)
	if type(owner) ~= "table" then return tostring(owner) end
	local words = ownerWords[owner]
	if not words then
		words = tostring(owner)
		ownerWords[owner] = words
	end
	return words
end

-- Builds a card's content from a tooltip. Returns nil when a card can't show all of it. Every line is kept, in order,
-- so lines from other addons are too.
--   label   the header over a comparison tooltip ("Equipped"), nil for any other
--   open    passed on to Unit.Plate, which doesn't use it
--   guess   compare the item before the game does (see UNASKED_COMPARE)
local function Say(tip, label, open, guess)
	if tip:IsForbidden() or Formless(tip) or Unplaceable(tip) then return nil end
	local lines = Lines(tip)
	if not lines then return nil end
	local info, data, kinds = Data(tip)
	local first = lines[1]
	-- The text can be rewritten while the old data stays, so check that the first line still matches.
	if data then
		local named = kinds[1] and kinds[1].leftText
		if issecretvalue(named) or type(named) ~= "string" or Unbroken(named) ~= first.text then info, data, kinds = nil, nil, NO_KINDS end
	end
	pcall(Pictures, tip, lines)

	local content = AcquireContent()
	local body = content.body
	local word, icon, unit
	if data then word, icon, unit = Kind(tip, info, data) end
	local auraLeft = data and Open(data.type) == Enum.TooltipDataType.UnitAura and AuraTime.Left(info) or nil
	local from = 2
	local item = word == "Item"
	local GOLD = item and GoldInk() or nil
	if word then
		content.title, content.titleColor = first.text, first.color
		content.kind = not label and (first.right or (not item and word or nil)) or nil
		content.tab = label
		if icon then content.seat = IconSeat(icon, first.color) end
		if item then
			ns.Await(Open(data.id))
			local quality = Quality(data)
			content.light, content.edge = quality, quality
			content.least = LEAST
		elseif not unit then
			-- Spells and effects take the color of their school.
			local id = Open(data.id)
			local mask = type(id) == "number" and School(id)
			if mask then
				local school = Inked(Shy.Theme.School(mask))
				content.light, content.edge = school, school
			end
		end
	elseif label then
		content.title, from = label, 1
	else
		-- The first line is the title, unless it's a paragraph.
		local wrapped = Open(first.left:GetNumLines())
		if Seen(first.text) > LONG or (type(wrapped) == "number" and wrapped > 1) then
			from = 1
		else
			content.title, content.titleColor, content.kind = first.text, first.color, first.right
		end
	end

	-- ShyGear's "stats" detail compares every item, without Shift.
	local gear = ns.GearSays()
	local wantCompare = label == nil and (guess == true or (gear ~= nil and gear.db.detail == "stats") or Comparing(tip) or TooltipUtil.ShouldDoItemComparison(tip))
	rec.lastCompared = item and wantCompare or false
	local bands
	if item and ns.Compare and wantCompare then
		local key = Open(data.guid) or Open(data.hyperlink)
		bands = Against(content, key, info, data, false)
	end

	local L = Enum.TooltipDataLineType
	local rows, ranged
	for i = from, #lines do
		local line = lines[i]
		local record = kinds[i]
		local what = record and Open(record.type)
		local text = line.text
		if line.gap then rows = nil end
		if Reporter(text) then
			-- `extras` go at the bottom of the card.
			content.extras = content.extras or {}
			content.extras[#content.extras + 1] = { text = text }
		elseif (what ~= nil and what == L.Separator) or ((text == "" or text == " ") and not line.right) then
			rows = nil
		elseif record == nil and not line.right and Shy.Hover.Headed(text) then
			-- A heading added with Shy.Hover.Heading. The lines after it are its rows.
			rows = AcquireArray()
			local sec = AcquireSection()
			sec.title, sec.rows = text, rows
			body[#body + 1] = sec
		elseif what ~= nil and what == L.QuestTitle and not line.right then
			-- A quest's name is a heading for its objectives.
			rows = AcquireArray()
			local sec = AcquireSection()
			sec.title, sec.rows = text:match("^ *(.-)$"), rows
			body[#body + 1] = sec
		else
			local blanks = LeadingSpaces(text)
			local words = blanks == 0 and text or text:sub(blanks + 1)
			-- A texture written at the start of the text becomes the row's icon.
			local mark, rest = Shy.Hover.Lead(words)
			if mark then words = rest end
			local wrapped = Open(line.left:GetNumLines())
			local long = not item and not line.right and blanks == 0 and (Seen(words) > LONG or (type(wrapped) == "number" and wrapped > 1))
			local flavor = not item and not line.right and ((what ~= nil and what == L.FlavorText) or (line.gold and words:match('^".*"$') ~= nil))
			if long or flavor then
				rows = nil
				local sec = AcquireSection()
				sec.text, sec.color = words, flavor and C.hot or line.color
				body[#body + 1] = sec
			else
				if not rows then
					rows = AcquireArray()
					local sec = AcquireSection()
					sec.rows = rows
					body[#body + 1] = sec
				end
				local row = AcquireRow()
				row.text = words
				if auraLeft and not line.right and AuraTime.Line(words) then row.text = UI.TimeLeft(auraLeft, true) .. " left" end
				row.indent = math.floor(blanks / 3)
				row.color = line.color or (item and line.gold and GOLD) or nil
				row.right, row.rightColor = line.right, line.rightColor
				local named, price
				if item and not line.right then named, price = Price(words, ranged) end
				ranged = named ~= nil and (price == "" or named ~= SELL_PRICE)
				if named then
					row.text, row.right, row.quiet = named, price ~= "" and price or nil, true
				end
				if mark then
					row.seat = mark
				elseif what == nil then
					-- No type: often a line from another addon.
					if line.picture and (line.picture.atlas or line.picture.file) then row.seat = PictureSeat(line.picture) end
				elseif what == L.QuestObjective then
					if Open(record.completed) then row.done = true else row.glyph, row.tint = "coin", C.dim end
				elseif what == L.LearnableSpell and Open(record.spellIcon) then
					row.icon = record.spellIcon
				elseif line.picture and (line.picture.atlas or line.picture.file) then
					row.seat = PictureSeat(line.picture)
				end
				-- Moves an objective's count ("3/8") to the right.
				if record == nil or what == L.QuestObjective then Shy.Hover.Tally(row) end
				rows[#rows + 1] = row
			end
		end
	end

	local sections = data and Shy.Tips and Shy.Tips.For(tip, data)
	if sections then
		for _, block in ipairs(sections) do body[#body + 1] = block end
	end

	if unit then
		local look = ns.LookOf(tip)
		if ns.Unit then
			local pa = rec.plateArg
			pa.tip, pa.name, pa.look, pa.lines, pa.kinds, pa.data, pa.open = tip, first.text, look, lines, kinds, data, open
			ns.Unit.Plate(content, pa)
			pa.tip, pa.name, pa.look, pa.lines, pa.kinds, pa.data, pa.open = nil, nil, nil, nil, nil, nil, nil
		else
			if look then
				if look.danger then
					content.light, content.pulse = look.danger.color, look.danger.pace
				elseif look.edge then
					content.light = look.edge
				end
				content.wash = look.wash
			end
			local bar = tip.StatusBar
			if type(bar) == "table" then
				local shown = bar:IsShown()
				if not issecretvalue(shown) and shown then
					body[#body + 1] = { bar = { live = function() return bar:GetValue() end, color = look and look.health or C.good } }
				end
			end
		end
	end

	-- An action button ShyKeys laid out: its key and name go under the title, and a band above the lines says what
	-- it's for and what it will cast next.
	local owner = Open(tip:GetOwner())
	local slot = type(owner) == "table" and not owner:IsForbidden() and Open(owner.action) or nil
	local lead = type(slot) == "number" and Shy.Keys and Shy.addons.Keys and Shy.Keys.On(slot) or nil
	if lead then
		content.key = { { text = lead.key or "No key", color = C.head }, { text = lead.name, color = C.text } }
		if lead.what or lead.next then
			table.insert(body, 1, { band = { lead = "This key", title = lead.what or lead.next, titleColor = C.text,
				rows = lead.what and lead.next and { { text = lead.next, color = C.dim } } or nil } })
		end
	end

	if bands then
		for i = 1, #bands do
			local sec = AcquireSection()
			sec.band = bands[i]
			body[#body + 1] = sec
			content.banded = true
		end
	end
	-- Your talents that change this spell.
	if word and not item and not unit and ns.Talents then
		local ok, changed = pcall(ns.Talents.For, Open(data.id))
		if not ok then
			Tell(changed)
		elseif changed then
			local sec = AcquireSection()
			sec.title, sec.rows = "Modified by", changed
			body[#body + 1] = sec
		end
	end

	-- What the card is about, to tell a rewrite (a cooldown ticking) from a new subject.
	content.about = (word or "") .. ":" .. tostring(Open(data and data.id) or first.text) .. ":" .. OwnerWord(Open(tip:GetOwner()))
	return content
end

-- Hosts
--
-- A host is a replaced tooltip and the state of its card. The fields that need explaining:
--   holder           the owner given to Shy.Hover. One each, so hiding one tooltip can't close another's card
--   stay             the id for Shy.Hover.Stay instead, for links
--   said             the content on the card now
--   again            it's still about the same thing (for the timers)
--   worn             equipped items to show beside the card
--   banded           the card has comparison bands
--   sidesDue         a comparison tooltip changed, so run Sides on the next frame
--   since            seconds since the last check for changes. CHECK makes the next frame check
--   leaving          when the card started fading out
--   was              the card being closed, while Down runs Sides
--   kept, keptAt     what the tooltip showed when the card was built (see Shows). It's only valid while keptAt is set
--   keptUnit         the card is a unit's
--   comparedTried    the card was built with a comparison, even if there was nothing to compare
--   guessed, unguessed, unaskedGetter   see UNASKED_COMPARE

local function Corner(host)
	if host.corner then return host.corner end
	local tip = host.tip
	local corner = CORNERS[Open(tip:GetAnchorType()) or ""]
	if corner then return corner end
	-- ANCHOR_NONE: go by its first point.
	local ok, point = pcall(tip.GetPoint, tip, 1)
	if ok and not issecretvalue(point) and type(point) == "string" then return point end
	return "BOTTOMLEFT"
end

-- Returns the host's card frame, or nil if the hover is now someone else's.
local function Mine(host)
	local Hover = Shy.Hover
	if host.stay then return Hover.Staying(host.stay) end
	return Hover.Owner() == host.holder and Hover.Frame() or nil
end

-- ItemRefTooltip still takes clicks and drags, so its clickable area is fitted to the card.
local function Grip(host, frame)
	local tip = host.tip
	local wide, tall = tip:GetSize()
	local mine, high = frame:GetSize()
	if issecretvalue(wide) or issecretvalue(tall) or issecretvalue(mine) or issecretvalue(high) then return end
	tip:SetHitRectInsets(wide - mine, 0, 0, tall - high)
	host.gripped = true
end

local function Ungrip(host)
	if not host.gripped then return end
	host.gripped = nil
	host.tip:SetHitRectInsets(0, 0, 0, 0)
end

local Recall, SideRecall, Keep, StandsFor   -- defined with the card cache

-- Updates the cards beside the main one. With host.worn, those are the equipped items, whether or not the game is
-- comparing. Without it, each of the game's comparison tooltips gets a card, unless the main card's bands cover it. A
-- comparison tooltip is veiled while a card shows its content.
local function Sides(host)
	local Hover = Shy.Hover
	local list = host.tip.shoppingTooltips
	if type(list) ~= "table" then return end
	host.sidesDue = nil
	local from, heap = debugprofilestop(), Heap()
	local of = host.up and Mine(host) or nil
	local worn = of and host.worn or nil
	local count = worn and #worn or 0
	if not worn then
		for _, side in ipairs(list) do
			if side:IsShown() and side:IsOwned(host.tip) then count = count + 1 end
		end
	end
	for n, side in ipairs(list) do
		local beside = Hover.Frame(n)
		local ours = beside and beside.of == of
		local content
		local live = of and side:IsShown() and side:IsOwned(host.tip)
		local banded = live and host.banded
		if worn then
			if worn[n] then
				local ok
				ok, content = pcall(WornKept, worn[n])
				if not ok then
					Tell(content)
					content = nil
				end
			end
		elseif banded then
			-- Already on the main card.
		elseif live then
			local header = side.CompareHeader
			local label = type(header) == "table" and header:IsShown() and Open(header.Label:GetText()) or nil
			local ok
			ok, content = pcall(SideRecall, side, label ~= "" and label or nil)
			if not ok then
				Tell(content)
				content = nil
			end
		end
		if content then
			local was = sideSaid[side]
			if ours and was and content ~= was and Same(content, was) then
				StandsFor(content, was)
				content = was
			elseif not ours or content ~= was then
				local opts = host.besideOpts
				if not opts then
					opts = {}
					host.besideOpts = opts
				end
				opts.of, opts.count = of, count
				local ok, err = pcall(Hover.Beside, n, content, opts)
				if not ok then
					Tell(err)
					content = nil
				end
			end
		end
		if content then
			sideSaid[side] = content
			if live then Veil(side) end
		elseif banded then
			sideSaid[side] = nil
			Veil(side)
			if ours then Hover.Beside(n, nil) end
		else
			sideSaid[side] = nil
			Unveil(side)
			-- Only close a side card that belongs to this host's card.
			if ours or (beside and not host.up and beside.of == host.was) then Hover.Beside(n, nil) end
		end
	end
	Lap(BESIDE, from, heap)
end

-- Closes the card and unveils the tooltip.
local function Down(host)
	local Hover = Shy.Hover
	local oldSaid = host.said
	host.was = Hover and Mine(host) or nil
	if host.up and Hover then
		if host.stay then Hover.Stay(host.stay, nil) else Hover.Hide(host.holder, true) end
	end
	local wasGuessed = host.guessed
	host.up, host.said, host.content, host.leaving, host.guessed, host.comparedTried = false, nil, nil, nil, nil, nil
	if wasGuessed then host.unaskedGetter = nil end
	Ungrip(host)
	Unveil(host.tip)
	if Hover then Sides(host) end
	host.was = nil
	if oldSaid then Recycle(oldSaid) end
end

-- Shows the card for what the tooltip says now. Returns false if it can't.
local function Stand(host)
	local Hover = Shy.Hover
	local tip = host.tip
	local oldSaid = host.said
	local from, heap = debugprofilestop(), Heap()
	local content, taken, guessed, found = Recall(host)
	host.unguessed = nil
	Lap(found and FOUND or SAID, from, heap)
	-- Must happen before Sides, which overwrites `held`.
	local noted = (taken or guessed) and content ~= nil and not host.stay
	if noted then Keep(host, true) end
	host.taken, host.guessed = noted, guessed
	if not content then return false end
	local corner = Corner(host)
	local scale = tip:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local scaled = math.floor(scale * 1000 + 0.5)
	host.banded, host.content = content.banded, content
	-- A link's card stays up, so equipped items only show beside it while the game compares.
	host.worn = not host.stay and content.worn or nil
	local frame = Mine(host)
	host.again = host.said ~= nil and host.said.about == content.about
	local same = host.said ~= nil and (content == host.said or Same(content, host.said))
	if same and content ~= host.said then
		-- Looks the same, so keep the content that's up.
		local dup = content
		StandsFor(dup, host.said)
		content = host.said
		host.content = content
		Recycle(dup)
	end
	if not frame or not same or host.at ~= corner or host.scaled ~= scaled then
		-- Shy.Hover holds on to this table, so hosts can't share one.
		local opts = host.opts
		if not opts then
			opts = { at = {}, keep = false }
			host.opts = opts
		end
		opts.at[1], opts.at[2], opts.at[3] = corner, tip, corner
		opts.scale, opts.onClose = scale, host.close
		from, heap = debugprofilestop(), Heap()
		if host.stay then frame = Hover.Stay(host.stay, content, opts) else frame = Hover.Show(host.holder, content, opts) end
		Lap(STOOD, from, heap)
	end
	if not frame then return false end
	-- Stop a fade-out, unless the card is still fading in.
	if host.leaving and not frame.rising then frame:SetAlpha(1) end
	host.said, host.at, host.scaled, host.leaving = content, corner, scaled, nil
	if host.stay then Grip(host, frame) end
	if oldSaid and oldSaid ~= content then Recycle(oldSaid) end
	return true
end

local Fresh   -- defined with the card cache

-- Updates the card from its tooltip, or falls back to the tooltip.
local function Sync(host)
	local tip = host.tip
	local from, heap = debugprofilestop(), Heap()
	host.keptAt = nil
	if not tip:IsShown() then return end
	if not On() or ns.Hushed(tip) then
		if host.up or veiled[tip] then Down(host) end
		return
	end
	-- The mouse is outside the game window, which closed the card. Keep the tooltip hidden too.
	if host.up and not host.stay and Shy.Hover.Away() then
		Veil(tip)
		return
	end
	local ok, up = pcall(Stand, host)
	if not ok then Tell(up) end
	if not (ok and up) then
		Down(host)
		return
	end
	host.up, host.since = true, host.guessed and CHECK or 0
	if clock then clock:Show() end
	Veil(tip)
	Sides(host)
	if not host.stay and not host.taken then Keep(host) end
	Lap(host.again and READ or NEW, from, heap)
end

-- When to rebuild a card
--
-- Shows writes everything a card is built from into `held`, a flat list of values: the lines, textures, owner and
-- anchor, and what the tooltip doesn't show (`beyond`, added sections, a unit's target). If the list equals an earlier
-- one, that card is still right:
--   Fresh    compares it with host.kept, which Keep saved when the card went up
--   Recall   compares it with the last 16 cards, for going back to something you just pointed at
--
-- So anything new that Say or Unit.lua reads has to be added to Shows too, or cards will go stale.
--
-- `held` is shared: each call overwrites the last. A secret value raises SECRET, so call Shows with pcall.
local SECRET = {}
local held, count = {}, 0    -- the list and its length
local comparedAt             -- index in `held` of whether the game is comparing
local targets = {}           -- unit token -> its target's token

local Secret = issecretvalue

local function Put(value)
	if Secret(value) then error(SECRET, 0) end
	count = count + 1
	held[count] = value
end

local function PutColor(c, n)
	if type(c) ~= "table" then
		Put(false)
		return
	end
	for i = 1, n do Put(c[i]) end
end

local TAG_LAYERS = { "back", "face", "over" }   -- a tag's extra textures (see Tag in ShyPlates)

local function PackRGB(r, g, b)
	return math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5)
end

local function Shows(host)
	local tip = host.tip
	local n = tip:NumLines()
	if Secret(n) or type(n) ~= "number" then error(SECRET, 0) end
	held[1] = n
	local k = 1
	-- Fresh needs held[1] to be the line count and held[2] the first line's text.
	for i = 1, n do
		local left, right = tip:GetLeftLine(i), tip:GetRightLine(i)
		if type(left) ~= "table" then error(SECRET, 0) end
		local text, wraps = left:GetText(), left:GetNumLines()
		local r, g, b = left:GetTextColor()
		if Secret(text) or Secret(wraps) or Secret(r) or Secret(g) or Secret(b) then error(SECRET, 0) end
		held[k + 1], held[k + 2], held[k + 3] = text, wraps, PackRGB(r, g, b)
		k = k + 3
		local shown = false
		if type(right) == "table" then
			shown = right:IsShown()
			if Secret(shown) then error(SECRET, 0) end
		end
		if shown then
			local said = right:GetText()
			local sr, sg, sb = right:GetTextColor()
			if Secret(said) or Secret(sr) or Secret(sg) or Secret(sb) then error(SECRET, 0) end
			held[k + 1], held[k + 2], held[k + 3] = true, said, PackRGB(sr, sg, sb)
			k = k + 3
		else
			k = k + 1
			held[k] = false
		end
	end
	count = k
	local name = tip:GetName()
	if type(name) == "string" then
		local art = LineArt(tip, name)
		local texCount = 0
		for i = 1, TEXTURES do
			local texture = art[i]
			if texture then
				local shown = texture:IsShown()
				if Secret(shown) then error(SECRET, 0) end
				if shown then
					texCount = texCount + 1
					local _, to = texture:GetPoint(1)
					local r, g, b = texture:GetVertexColor()
					if Secret(r) or Secret(g) or Secret(b) then error(SECRET, 0) end
					Put(i)
					Put(to)
					Put(texture:GetAtlas())
					Put(texture:GetTexture())
					Put(PackRGB(r, g, b))
				end
			end
		end
		Put(texCount)
	end
	local list = tip.infoList
	local first   -- the tooltip's data, for Shy.Tips
	-- Changes each minute, and each second of the last one.
	local aura = type(list) == "table" and type(list[1]) == "table" and list[1] or nil
	local auraData = aura and aura.tooltipData
	if type(auraData) == "table" and not issecretvalue(auraData) and Open(auraData.type) == Enum.TooltipDataType.UnitAura then
		local left = AuraTime.Left(aura)
		Put(left and (left < 60 and math.ceil(left) or 1000 + math.ceil(left / 60)) or false)
	end
	Put(type(list) == "table")
	if type(list) == "table" then
		for index, info in ipairs(list) do
			local data = info.tooltipData
			if Secret(data) then error(SECRET, 0) end
			if index == 1 and type(data) == "table" then first = data end
			Put(type(data) == "table")
			Put(info.getterName)
			if type(data) == "table" then
				Put(data.type)
				Put(data.id)
				Put(data.guid)
				local lines = data.lines
				Put(type(lines) == "table")
				if type(lines) == "table" then
					for _, line in ipairs(lines) do
						Put(line.lineIndex)
						Put(line.type)
						Put(line.completed)
						Put(line.spellIcon)
						Put(line.leftText)
					end
				end
			end
		end
	end
	local _, unit = tip:GetUnit()
	local restricted, secret = tip:IsAnchoringRestricted(), tip:IsAnchoringSecret()
	local bar = tip.StatusBar
	local owner = tip:GetOwner()
	Put(unit)
	Put(owner)
	Put(type(owner) == "table" and not owner:IsForbidden() and owner.action or false)
	Put(Shy.Keys ~= nil and Shy.addons.Keys ~= nil)
	Put(tip:GetAnchorType())
	Put(tip:GetEffectiveScale())
	Put(restricted)
	Put(secret)
	if not (restricted or secret) then Put((tip:GetPoint(1))) end
	Put(tip:IsForbidden())
	Put(type(bar) == "table" and bar:IsShown())
	Put(Formless(tip))
	comparedAt = count + 1
	Put(Comparing(tip))
	Put(On())
	Put(ns.Hushed(tip))
	Put(Shy.Hover.Away())
	local glance = ns.GlanceOf(tip)
	local tag = type(glance) == "table" and glance.tag
	Put(glance ~= nil)
	Put(type(tag) == "table")
	if type(tag) == "table" then
		Put(tag.texture)
		PutColor(tag.coords, 4)
		PutColor(tag.color, 3)
		Put(tag.count)
		Put(tag.mark)
		for _, key in ipairs(TAG_LAYERS) do
			local layer = type(tag[key]) == "table" and tag[key] or nil
			Put(layer ~= nil)
			if layer then
				Put(layer.texture)
				PutColor(layer.coords, 4)
				PutColor(layer.color, 3)
			end
		end
	end
	local look = ns.LookOf(tip)
	if look then
		PutColor(look.edge, 3)
		PutColor(look.wash, 4)
		PutColor(look.health, 3)
		local danger = look.danger
		Put(danger ~= nil)
		if danger then
			PutColor(danger.color, 3)
			Put(danger.pace)
			Put(danger.base)
			Put(danger.above)
		end
	end
	if type(unit) == "string" then
		local player = UnitIsPlayer(unit)
		Put(UnitLevel(unit))
		Put(player)
		Put(UnitCanAttack("player", unit))
		if player then Put((GetGuildInfo(unit))) end
		local theirs = targets[unit]
		if not theirs then
			theirs = unit .. "target"
			targets[unit] = theirs
		end
		local there = UnitExists(theirs)
		Put(there)
		if there then
			Put(UnitIsUnit(theirs, "player"))
			Put(UnitName(theirs))
		end
	end
	if not host.keptUnit then
		Put(beyond)
		Put(ns.Talents ~= nil and ns.Talents.Stamp())
		local gear = ns.GearSays()
		Put(gear or false)
		Put(gear ~= nil and gear.db.detail or false)
		Put(TooltipUtil.ShouldDoItemComparison(tip))
		local sections = first and Shy.Tips and Shy.Tips.For(tip, first)
		Put(sections ~= nil and #sections)
		if sections then
			for _, block in ipairs(sections) do Put(block.sig or block) end
		end
	end
	return count
end

-- The card cache: 16 entries, each a copy of `held` with the card's content. An entry is found by its tooltip, `key`
-- (see CardKey) and `mode`: "spell" for a spell, otherwise whether the game was comparing.
local cards = { ring = {}, at = 0, used = 0, MOST = 16 }
local sides = setmetatable({}, { __mode = "k" })   -- comparison tooltip -> a ring of 4 (see SideRecall)

local function Forget()
	for _, entry in ipairs(cards.ring) do entry.key, entry.content = nil, nil end
	for _, kept in pairs(sides) do
		for _, entry in ipairs(kept.ring) do entry.content = nil end
	end
end

-- ShyGear may have an answer it didn't have before. Drops only the comparisons and cards built without one.
Unsaid = function()
	if compared.quiet then
		for key, unsaid in pairs(compared.unsaid) do
			if unsaid then
				compared.bands[key], compared.worn[key], compared.unsaid[key] = nil, nil, nil
				compared.n = compared.n - 1
			end
		end
		compared.quiet = false
	end
	if next(quietCards) == nil then return end
	for _, entry in ipairs(cards.ring) do
		if entry.content and quietCards[entry.content] then entry.content = nil end
	end
	-- The tooltip hasn't changed, so Fresh would keep the card that's up.
	for _, host in ipairs(hosts) do
		if host.content and quietCards[host.content] then host.keptAt = nil end
	end
	wipe(quietCards)
end

local function Card(key, mode, tip)
	for _, entry in ipairs(cards.ring) do
		if entry.key == key and entry.mode == mode and entry.tip == tip then return entry end
	end
	return nil
end

-- Whether an entry equals `held`, ignoring the index `skip`.
local function Matches(entry, skip)
	if entry == nil or entry.n ~= count then return false end
	for i = 1, count do
		if entry[i] ~= held[i] and i ~= skip then return false end
	end
	return true
end

-- Saves `held` and a card's content in an entry.
local function Note(entry, content)
	for i = 1, count do entry[i] = held[i] end
	for i = count + 1, entry.n or 0 do entry[i] = nil end
	entry.n, entry.content = count, content
end

-- Whether anything still shows or caches this content.
local function InUse(c)
	for i = 1, #hosts do
		local h = hosts[i]
		if h.said == c or h.content == c then return true end
	end
	for i = 1, #cards.ring do
		if cards.ring[i].content == c then return true end
	end
	for _, kept in pairs(sides) do
		for i = 1, #kept.ring do
			if kept.ring[i].content == c then return true end
		end
	end
	for _, w in pairs(wear.cards) do
		if w == c then return true end
	end
	for _, s in pairs(sideSaid) do
		if s == c then return true end
	end
	local Hover = Shy.Hover
	if Hover then
		local f = Hover.Frame()
		if f and f.content == c then return true end
		for i = 1, 2 do
			local b = Hover.Frame(i)
			if b and b.content == c then return true end
		end
	end
	return false
end

-- Whether a card uses this band, or this array of equipped items. Pass nil for the one you aren't asking about.
local function CardHoldsBand(c, band, worn)
	if not c then return false end
	if worn and c.worn == worn then return true end
	if band and type(c.body) == "table" then
		for i = 1, #c.body do
			if c.body[i].band == band then return true end
		end
	end
	return false
end

local function ComparedHoldsBand(band)
	for _, list in pairs(compared.bands) do
		for i = 1, #list do
			if list[i] == band then return true end
		end
	end
	return false
end

local function ComparedHoldsWorn(worn)
	for _, w in pairs(compared.worn) do
		if w == worn then return true end
	end
	return false
end

local function AnyCardHolds(band, worn)
	for i = 1, #hosts do
		local h = hosts[i]
		if CardHoldsBand(h.said, band, worn) or CardHoldsBand(h.content, band, worn) then return true end
	end
	for i = 1, #cards.ring do
		if CardHoldsBand(cards.ring[i].content, band, worn) then return true end
	end
	local Hover = Shy.Hover
	if Hover then
		local f = Hover.Frame()
		if f and CardHoldsBand(f.content, band, worn) then return true end
	end
	return false
end

-- Gives a dropped comparison's tables back to Compare.lua, except those a card still uses. Cards hold single bands,
-- never the `bands` array.
RecycleCompared = function(bands, worn)
	if not ns.Compare then return end
	if bands and ns.Compare.RecycleBand then
		for i = 1, #bands do
			if not AnyCardHolds(bands[i], nil) then ns.Compare.RecycleBand(bands[i]) end
		end
	end
	if worn and ns.Compare.RecycleWorn and not AnyCardHolds(nil, worn) then ns.Compare.RecycleWorn(worn) end
	if bands and ns.Compare.RecycleBandsList then ns.Compare.RecycleBandsList(bands) end
end

-- Puts a card's tables back in their pools, unless something still uses it (see `rec`).
Recycle = function(c)
	if not c or rec.owned[c] ~= "c" or InUse(c) then return end
	local cmp = ns.Compare
	if c.worn and cmp and cmp.RecycleWorn and not ComparedHoldsWorn(c.worn) and not AnyCardHolds(nil, c.worn) then
		cmp.RecycleWorn(c.worn)
	end
	local body = c.body
	if type(body) == "table" then
		for i = 1, #body do
			local sec = body[i]
			if rec.owned[sec] == "s" then
				if sec.band and cmp and cmp.RecycleBand and not ComparedHoldsBand(sec.band) and not AnyCardHolds(sec.band, nil) then
					cmp.RecycleBand(sec.band)
				end
				local arr = sec.rows
				if rec.owned[arr] == "a" then
					for j = 1, #arr do
						local r = arr[j]
						if rec.owned[r] == "r" then rec.row:Put(r) end
					end
					rec.arr:Put(arr)
				end
				rec.sec:Put(sec)
			end
		end
	end
	rec.content:Put(c)
end

-- Returns nil for a tooltip that can't be cached, otherwise:
--   its key (unit GUID, spell ID, or item GUID or link), its item or spell ID, whether it's a unit, "spell" for a
--   spell, and an item's getter name
local function CardKey(tip)
	local list = tip.infoList
	local info = type(list) == "table" and list[1] or nil
	local data = type(info) == "table" and info.tooltipData or nil
	if issecretvalue(data) or type(data) ~= "table" then return nil end
	local kind = Open(data.type)
	if kind == Enum.TooltipDataType.Unit then
		local guid = Open(data.guid)
		if type(guid) ~= "string" or guid == "" then return nil end
		return guid, nil, true
	end
	if kind == Enum.TooltipDataType.Spell then
		local id = Open(data.id)
		if type(id) ~= "number" then return nil end
		return id, id, false, "spell"
	end
	if kind ~= Enum.TooltipDataType.Item then return nil end
	local key = Open(data.guid) or Open(data.hyperlink)
	if type(key) ~= "string" or key == "" then return nil end
	return key, Open(data.id), false, nil, Open(info.getterName)
end

-- The game compares these items without Shift, just after it writes the tooltip. Waiting for that would draw each card
-- twice, so Recall guesses:
--   host.unaskedGetter   set once the game compares one of these. The getter's next card includes the comparison
--   host.guessed         the card up is such a guess
--   host.unguessed       the game didn't compare it after all, so Look has it rebuilt without
local UNASKED_COMPARE = {
	GetMerchantItem = true,
	GetBuybackItem = true,
	GetQuestItem = true,
	GetQuestLogItem = true,
}

-- Returns the card for the host's tooltip, from the cache if nothing has changed, then three flags:
--   taken     `held` matches the card, so Keep can use it as it is
--   guessed   the card includes a comparison the game hasn't shown yet
--   found     it came from the cache
function Recall(host)
	local tip = host.tip
	host.comparedTried = nil
	local key, id, unit, kindMode, getter = CardKey(tip)
	if not key or host.stay then return Say(tip, nil, host.stay ~= nil), false end
	-- Must agree with how Keep sets it, or their lists would never match.
	host.keptUnit = unit == true and ns.Unit ~= nil
	if not pcall(Shows, host) then return Say(tip, nil, false), false end
	local mode = kindMode or (held[comparedAt] == true)
	local unasked = not unit and not kindMode and not TooltipUtil.ShouldDoItemComparison(tip)
	if mode == true and unasked and UNASKED_COMPARE[getter] then host.unaskedGetter = getter end
	local entry = Card(key, mode, tip)
	cards.used = cards.used + 1
	if not mode and unasked and not host.unguessed then
		-- The game compared this very item last time, so go straight to that card.
		local compared = Card(key, true, tip)
		if compared and compared.content and compared.unasked and compared.used > (entry and entry.used or 0)
			and Matches(compared, comparedAt) then
			compared.used = cards.used
			return compared.content, false, true, true
		end
	end
	if entry and entry.content and Matches(entry) then
		if not unit and not kindMode then ns.Await(id) end
		entry.used = cards.used
		host.comparedTried = entry.comparedTried == true
		return entry.content, true, false, true
	end
	local predict = not mode and unasked and not host.unguessed and type(getter) == "string" and getter == host.unaskedGetter
	local content = Say(tip, nil, false, predict)
	if not content then return nil, true end
	local tried = rec.lastCompared == true
	host.comparedTried = tried
	local guessed = predict and (content.banded == true or content.worn ~= nil)
	local saveMode = guessed and true or mode
	if guessed then entry = Card(key, true, tip) end
	if not entry then
		cards.at = cards.at % cards.MOST + 1
		entry = cards.ring[cards.at]
		if not entry then
			entry = {}
			cards.ring[cards.at] = entry
		end
		entry.key, entry.mode, entry.tip = key, saveMode, tip
	end
	local evicted = entry.content
	entry.used, entry.unasked, entry.comparedTried = cards.used, unasked, tried
	Note(entry, content)
	if guessed then entry[comparedAt] = true end
	if evicted and evicted ~= content then Recycle(evicted) end
	return content, not guessed, guessed
end

-- Returns the card for a comparison tooltip, from its last 4 if one matches.
function SideRecall(side, label)
	local kept = sides[side]
	if not kept then
		kept = { tip = side, keptUnit = false, ring = {}, at = 0 }
		sides[side] = kept
	end
	if not pcall(Shows, kept) then return Say(side, label, true) end
	local ring = kept.ring
	for i = 1, #ring do
		local entry = ring[i]
		if entry.content and entry.label == label and Matches(entry) then return entry.content end
	end
	local content = Say(side, label, true)
	kept.at = kept.at % 4 + 1
	local entry = ring[kept.at]
	if not entry then
		entry = {}
		ring[kept.at] = entry
	end
	local evicted = entry.content
	entry.label = label
	Note(entry, content)
	if evicted and evicted ~= content then Recycle(evicted) end
	return content
end

-- Swaps new content for the old in the cache when both look the same. Shy.Hover can then skip drawing it again.
function StandsFor(new, old)
	for _, entry in ipairs(cards.ring) do
		if entry.content == new then entry.content = old end
	end
	for _, kept in pairs(sides) do
		for i = 1, #kept.ring do
			if kept.ring[i].content == new then kept.ring[i].content = old end
		end
	end
end

if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: cards said, by item", function()
		cards.ring, cards.at = {}, 0
		for _, kept in pairs(sides) do
			kept.ring, kept.at = {}, 0
		end
		rec.content:Clear()
		rec.sec:Clear()
		rec.arr:Clear()
		rec.row:Clear()
		wipe(rec.quality)
	end, function() return #cards.ring + rec.content:Size() + rec.row:Size() end)
end

-- Saves what the tooltip shows now, for Fresh. `taken` skips reading it, when `held` already has it.
function Keep(host, taken)
	if not taken then
		local from = debugprofilestop()
		host.keptUnit = host.content ~= nil and host.content.plate ~= nil
		local ok = pcall(Shows, host)
		SHOWS:Lap(debugprofilestop() - from)
		if not ok then
			host.keptAt = nil
			return
		end
	end
	local kept = host.kept
	if not kept then
		kept = {}
		host.kept = kept
	end
	for i = 1, count do kept[i] = held[i] end
	for i = count + 1, kept.n or 0 do kept[i] = nil end
	kept.n, host.keptAt = count, GetTime()
end

-- Whether the card still matches its tooltip. Returns false, true if the only change is whether the game is comparing.
-- `placed` skips checking that the card is up.
function Fresh(host, placed)
	if not host.keptAt or not host.up then return false end
	local tip = host.tip
	if not placed and not (tip:IsShown() and Mine(host)) then return false end
	local kept = host.kept
	if not kept or tip:IsForbidden() then return false end
	-- Moving to something else usually changes the line count or the title, so check those before running Shows.
	local n = tip:NumLines()
	if Secret(n) or n ~= kept[1] then return false end
	if n >= 1 then
		local left1 = tip:GetLeftLine(1)
		if type(left1) ~= "table" then return false end
		local text1 = left1:GetText()
		if Secret(text1) or text1 ~= kept[2] then return false end
	end
	local from = debugprofilestop()
	local ok = pcall(Shows, host)
	SHOWS:Lap(debugprofilestop() - from)
	if not ok or count ~= kept.n then return false end
	local comparing = false
	for i = 1, count do
		if kept[i] ~= held[i] then
			if i ~= comparedAt then return false end
			comparing = true
		end
	end
	return not comparing, comparing
end

-- Runs fn. After an error it closes the card and unveils the tooltip, so you're never left with neither.
local function Safe(fn, host, ...)
	local ok, err = pcall(fn, host, ...)
	if ok then return end
	host.up, host.said, host.leaving = false, nil, nil
	Unveil(host.tip)
	pcall(function()
		if host.stay then Shy.Hover.Stay(host.stay, nil) else Shy.Hover.Hide(host.holder, true) end
	end)
	Tell(err)
end

-- Runs every frame while the card is up. It closes here and not in OnHide, so it doesn't blink when you move to the
-- next button and the tooltip is hidden and shown again. Alpha is set each time in case something reset it.
local function Look(host, elapsed)
	local tip = host.tip
	if host.leaving then
		local gone = (GetTime() - host.leaving) / LINGER
		local frame = Mine(host)
		if gone >= 1 or not frame then Down(host) else frame:SetAlpha(1 - gone) end
	elseif not tip:IsShown() then
		Down(host)
	elseif not host.stay and Shy.Hover.Owner() and Shy.Hover.Owner() ~= host.holder then
		-- Something else is using the hover.
		Down(host)
	elseif not Mine(host) then
		if not host.stay and Shy.Hover.Away() then
			-- The mouse is outside the game window. Show neither until it moves.
			tip:SetAlpha(0)
		else
			-- Something else closed the card. Show it again.
			host.said = nil
			Sync(host)
		end
	else
		tip:SetAlpha(0)
		if host.sidesDue then Sides(host) end
		host.since = (host.since or 0) + elapsed
		if host.since >= CHECK then
			local fresh = Fresh(host, true)
			if fresh and host.guessed then
				host.guessed, host.unguessed, host.unaskedGetter = nil, true, nil
				Sync(host)
			elseif fresh then
				host.since = 0
			else
				Sync(host)
			end
		end
	end
end

-- Stops once no card is up. Sync starts it again.
local function Watch(self, elapsed)
	local any = false
	for _, host in ipairs(hosts) do
		if host.up then
			Safe(Look, host, elapsed)
			any = any or host.up
		end
	end
	if not any then self:Hide() end
end

local function Host(tip, stay)
	local host = { tip = tip, stay = stay, up = false }
	hosts[#hosts + 1] = host
	if not stay then host.holder = CreateFrame("Frame") end
	local function Shown() Safe(Sync, host) end
	-- Showing a tooltip runs both OnShow and the Show hook, and the game calls Show again on every rewrite. Mostly
	-- nothing has changed, so skip those. A fading card is always updated, to bring it back. Links skip nothing (Shown),
	-- because Grip needs the tooltip's final size.
	--
	-- When the game rewrites an item it hides the comparison tooltips and shows them again after. If that's the only
	-- change, wait for the next frame.
	local function Again()
		if not host.leaving then
			local fresh, comparing = Fresh(host)
			if fresh or (comparing and held[comparedAt] ~= true) then
				host.since = (fresh and not host.guessed) and 0 or CHECK
				Veil(tip)
				return
			elseif comparing and held[comparedAt] == true and (host.guessed or host.comparedTried) then
				-- The game started comparing, and the card already has the comparison.
				host.kept[comparedAt] = true
				host.guessed, host.since = nil, 0
				Veil(tip)
				if host.sidesDue then Safe(Sides, host) end
				return
			end
		end
		Safe(Sync, host)
	end
	tip:HookScript("OnShow", stay and Shown or Again)
	hooksecurefunc(tip, "Show", stay and Shown or Again)
	hooksecurefunc(tip, "SetShown", stay and Shown or Again)
	tip:HookScript("OnHide", function(self)
		Unveil(self)
		-- A link's card closes now. Look closes the others.
		if stay and host.up then Safe(Down, host) end
	end)
	if stay then
		-- Lines the tooltip's close button up with the card's.
		host.corner = "TOPRIGHT"
		host.close = function() tip:Hide() end
	else
		-- The game's fade sets the tooltip's alpha, which would unveil it. Hide it and fade the card instead.
		hooksecurefunc(tip, "FadeOut", function(self)
			if not host.up or not self:IsShown() then return end
			host.leaving = GetTime()
			self:Hide()
		end)
	end
	-- The game writes a comparison tooltip in steps, hiding and showing it on the way. Wait for the next frame to update
	-- the side cards, and veil it until then if a card will cover it.
	local sideList = type(tip.shoppingTooltips) == "table" and tip.shoppingTooltips or nil
	if sideList then
		for n, side in ipairs(sideList) do
			rec.shoppingOwner[side] = tip
			local function Changed()
				if not host.up then return end
				local covered = not host.worn or host.worn[n] ~= nil or host.banded
				if covered and side:IsShown() and side:IsOwned(tip) then Veil(side) end
				host.sidesDue = true
				if clock then clock:Show() end
			end
			side:HookScript("OnShow", Changed)
			hooksecurefunc(side, "Show", Changed)
			hooksecurefunc(side, "SetShown", Changed)
			side:HookScript("OnHide", function(self)
				Unveil(self)
				Changed()
			end)
		end
	end
	return host
end

-- The tooltips that get a card, besides ItemRefTooltip.
local HOVERS = { "GameTooltip", "SettingsTooltip" }

function Wing.Start()
	if clock then return end
	-- Tells Shy.Tips which tooltips have a card, because it writes its sections as lines on the others. A comparison
	-- tooltip counts if the tooltip it belongs to does.
	if Shy.Tips then
		local hosted, shoppingOwner = rec.hosted, rec.shoppingOwner
		local function Track(tip)
			if not tip then return end
			hosted[tip] = true
			if type(tip.shoppingTooltips) == "table" then
				for _, side in ipairs(tip.shoppingTooltips) do shoppingOwner[side] = tip end
			end
		end
		Shy.Tips.Drawn(function(tip)
			if not On() then return false end
			if hosted[tip] then return not Formless(tip) and not Unplaceable(tip) end
			local owner = shoppingOwner[tip]
			if not owner then
				local o = Open(tip:GetOwner())
				if o and hosted[o] and type(o.shoppingTooltips) == "table" then
					for _, side in ipairs(o.shoppingTooltips) do
						if side == tip then
							shoppingOwner[tip] = o
							owner = o
							break
						end
					end
				end
			end
			return owner ~= nil and not Formless(owner) and not Unplaceable(owner)
		end)
		for _, name in ipairs(HOVERS) do Track(_G[name]) end
		Track(ItemRefTooltip)
	end
	-- The card shows the key, so ShyKeys needn't add lines for it. addons.Tip is nil while ShyTip is turned off.
	if Shy.Keys then Shy.Keys.Carded = function() return Shy.addons.Tip ~= nil and On() end end
	clock = CreateFrame("Frame")
	clock:SetScript("OnUpdate", Shy.Clocked("tip: a frame's work", Watch))
	local more = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "UPDATE_BINDINGS", "PLAYER_LEVEL_UP", "UPDATE_INVENTORY_DURABILITY" }) do
		more:RegisterEvent(event)
	end
	-- Catches a poison or sharpening stone, which changes a weapon's card but not its link.
	more:RegisterEvent("UNIT_INVENTORY_CHANGED")
	more:SetScript("OnEvent", Shy.Clocked("tip: what a card adds changed", function(_, event, unit)
		if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
		Beyond()
	end))
	local come = CreateFrame("Frame")
	come:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	come:SetScript("OnEvent", Arrived)
	for _, word in ipairs({ "SHY_KEYS_MODE", "SHY_BUILD", "SHY_SPELLS", "SHY_THEME" }) do Shy:On(word, Beyond) end
	Shy:On("SHY_GEAR", GearChanged)
	for _, name in ipairs(HOVERS) do
		if _G[name] then Host(_G[name]) end
	end
	Host(ItemRefTooltip, "link")
end

-- Rebuilds every card after a setting changes.
function Wing.Apply()
	-- ShyGear's section shows more when cards are off.
	if Shy.Tips then Shy.Tips.Changed() end
	Forget()
	for _, host in ipairs(hosts) do
		host.said = nil
		if host.tip:IsShown() then Safe(Sync, host) elseif host.up then Safe(Down, host) end
	end
end
