-- Shy.Notices: the "head", the first piece of the column at the top of the screen (Shy.Top). It's a circle with a wide
-- "plate" behind it.
--
-- A "voice" is what the circle and the plate's text show. Normally that's your level and zone. Others take over by
-- priority: the quest arrow, an error, a zone's name.
-- A "notice" is a small icon at the plate's right end that waits for you, like errors or whispers.
--
-- Notices
--   Shy.Notices.Post(id, {                  -- posting the same id again replaces it. A higher count makes it flash.
--       order = 10,                         -- lower is further left (default 50)
--       icon = "Interface\\...\\Glyph",     -- white art, tinted with `color`
--       glyph = "note",                     -- or a name from Shy.Hover.GLYPHS
--       color = Shy.UI.colors.bad,          -- a palette table, { r, g, b } or a function
--       fill = { r, g, b },                 -- makes it an alarm: a ring around the icon and this color behind it, at
--                                           -- the plate's end. Only one notice can be shown that way.
--       count = 3,                          -- or text = "Full". Goes after the icon.
--       title = "Errors",                   -- for the tooltip, the list and the menu
--       says = "Click opens ...",           -- the tooltip's text, or a function that returns it
--       note = "12 in all",                 -- the tooltip's note, or a function
--       sections = { { rows = { ... } } },  -- Shy.Hover sections for the tooltip, or a function
--       rows = { ... },                     -- its rows in the list (see below), or a function
--       click = function(button) end,       -- left click. Without it, a click opens the list.
--       menu = function(root) end,          -- adds entries to the right-click menu, before Dismiss
--       dismiss = function() end,           -- runs when you dismiss it, before it's cleared. false: can't be dismissed
--       dismissText = "Mark all read",      -- default "Dismiss"
--       hold = 12,                          -- clears it after this many seconds, but not while the mouse is on the
--                                           -- head or the list is open. Without it, it stays until cleared.
--       gone = function() end,              -- runs after it was dismissed or its time ran out, not after Clear
--   })
--   Shy.Notices.Clear(id)                   -- removes it
--   Shy.Notices.Dismiss(id)                 -- removes it as if you had dismissed it
--   Shy.Notices.DismissAll()
--   Shy.Notices.Get(id)                     -- a copy of the table that was posted, or nil
--   Shy.Notices.List()                      -- the ids in order. Don't change the table.
--
-- The list shows every notice with its rows under the head, in Shy.Top's drawer.
--   Shy.Notices.Open(id) / Close() / IsOpen()
--   Shy.Notices.Shown()                     -- what's in it: { { id, label, rows = { row, ... } }, ... }
--   A row: { icon = file, glyph = name, tint = the glyph's color, text, color, quality, right = "x2", rightColor,
--            indent = 1, link = hyperlink, spell = spellID, click = function(row) end }
--   Everything is optional. With a link or a spell it has the game's tooltip, and Shift-click links it in chat.
--
-- Voices
--   Shy.Notices.Voice(id, {                 -- the same id again updates it. nil removes it.
--       priority = 10,                      -- the highest one is shown (your level's is 0)
--       hold = 3,                           -- removes it after this many seconds
--       seen = true,                        -- counts `hold` only while the voice is visible. If a higher one covers it,
--                                           -- it waits, then shows for the whole `hold`.
--       -- The circle. One of these:
--       seat = function(frame, over) end,   -- draws your own. Runs once. `frame` is shown while this voice is.
--                                           -- `over` is above the ring, for something on the edge.
--       icon = file,                        -- a picture, cut round
--       glyph = name or file,               -- a sign: a name from Shy.Top.Make.SIGNS fills the circle, and a
--                                           -- Shy.Hover glyph or a file is drawn smaller
--       lamp = color,                       -- the circle's color, if it isn't `color`
--       count = "2",                        -- a small number under the sign
--       arc = true,                         -- your XP around the circle
--       pulse = true,                       -- makes the glow beat
--       -- The plate:
--       color = { r, g, b },                -- of the sign, the glow and the light on the plate
--       title = "...", titleColor = color,  -- title and under can be functions. They're called a few times a second.
--       under = "...", underColor = color,  -- the smaller line below
--       right = "38s",                      -- text at the end of the title's line
--       told = true,                        -- calls the functions only after Shy.Notices.Said, never on a timer
--       fill = color, share = 0.6,          -- turns the plate into a bar, filled to `share` (0 to 1)
--       busy = true,                        -- or a function. Shows that it's still working something out: a light runs
--                                           -- around the circle, and the text is dimmer. Not shown if it's done within
--                                           -- BUSY.wait seconds. A string instead of true keeps `under` bright: use it
--                                           -- when `under` says what's happening.
--       click = function(button) end, menu = function(root) end, hover = function(owner) end,
--   })
--   Shy.Notices.Share(id, share)            -- changes only the bar. Cheap enough for every frame.
--   Shy.Notices.Said(id)                    -- calls the voice's functions again on the next frame
--   Shy.Notices.Speaking()                  -- the id of the voice that's shown
--   Shy.Notices.Headline(def)               -- shows a zone's name on the plate in place of the voice's text, bigger:
--                                           -- { name, land, area, color, alpha, side }. side: the lower line's alpha,
--                                           -- as a share of `alpha`. nil ends it.
--   Shy.Notices.Headlined()                 -- the headline that's shown, or nil
--   Shy.Notices.Fits(under)                 -- whether the text fits in a voice's `under` without being cut
--   Shy.Notices.Plate()                     -- the plate's frame, for placing things next to it. nil before setup.
--   Shy.Notices.Picture(parent, def)        -- a still picture of the head (see below)
--
-- Events: SHY_NOTICES (count) when a notice is posted or cleared. SHY_HEAD once the head exists.
--
-- Everything is laid out on whole screen pixels. In combat nothing slides or fades.

local Shy = Shy
local HUD, UI, B, Theme = Shy.HUD, Shy.UI, Shy.Brand, Shy.Theme
local C = UI.colors
local MEDIA = Shy.MEDIA

local N = {}
Shy.Notices = N

-- Sizes
local CIRCLE = 46           -- the circle, and the box's height
local FACE = 56             -- the size of the Dial texture: its circle is 46 wide
local TALL = 40             -- the plate's height
local PLATE_Y = (CIRCLE - TALL) / 2
local R = CIRCLE / 2
local INSET = 6             -- between the circle and the text
local LIFT = 1              -- moves the text up a little, to make up for its shadow
local LIGHT = 12            -- the light along the plate's top
local END = 12              -- space at the plate's end
local TITLE, UNDER, BIG = UI.TYPE.title, UI.TYPE.small, UI.TYPE.figure
local SMALL, LEADING = UI.TYPE.body, 1.2  -- for a long title without a second line: its font size and line height
local WIDEST = 300          -- the text's maximum width. Longer text is cut off.
local LEAST = 120           -- its minimum
local BETWEEN = 5           -- from the title's baseline to the top of the line below
local BESIDE = 12           -- the smallest space between the title and `right`
-- Notices
local GLYPH, SPACE, FONT = 12, 4, UI.TYPE.body
local GAP = 14              -- between two notices
local SEP = 9               -- on each side of the line before the notices
local RING, RING_FACE = 24, 29
-- The SpinnerTrack texture's size. At 64 its ring lies exactly on the circle's.
local ARC = 64
-- For a sign: the light in the circle's middle (as a share of CIRCLE, and its alpha). COUNT_AT: how far right of and
-- below the middle a count goes when the sign fills the circle.
local BEAM, BEAM_ALPHA = 0.8, 0.35
local COUNT_AT = 15
-- For an icon: its size, and how much is cut off each side to hide the icon's border.
local PICTURE, ZOOM = 40, 0.08
-- Times are in seconds.
local GLIDE, SPEAK = 0.18, 0.15   -- the plate's width, and a new voice's fade
local FLARE = 0.7           -- a notice's flash
local PULSE, SWELL = 1.1, 0.4   -- `pulse`: a beat, and the share of it the glow is up
local REST, HOT = 0.7, 1    -- a light's alpha without and with the mouse on it
local EVERY, RESTING = 0.25, 0.5   -- how often a voice's functions are called while you move and stand still
-- `busy`. wait: how long before it shows. fade, turn, breath, flare: how long each takes. inside, guess: the alpha of
-- what's in the circle and of the lower line meanwhile.
-- state: nil, "wait", "spin" or "flare" (it just finished). at: when that started. k: how visible it is, 0 to 1.
local BUSY = { wait = 0.3, fade = 0.3, turn = 1.4, breath = 2.2, flare = 0.7, inside = 0.55, guess = 0.5, at = 0, k = 0 }
-- When a notice's `hold` is over: how long it slides up, how far, and how much longer it stays while the mouse is on
-- the head.
local LEAVE, RISE, GRACE = 0.3, 14, 2
local BUG = "bug"                               -- the sign for the circle
local BUG_ART = MEDIA .. "GlyphBug"            -- the icon for the notice
local CRIMSON = Theme.COMBO[#Theme.COMBO]
local WHITE = { 1, 1, 1 }
-- The list: its minimum and maximum width, its fade, and the size of a heading's close button and its glyph.
local LIST_LEAST, LIST_MOST = 200, 300
local OPEN = 0.12
local CROSS, CROSS_GLYPH = 16, 8

local notices, order = {}, {}
local parts = false          -- see Parts
-- box: the whole head. strip: the plate and everything on it. plaque: its background, on `housing`. medal: the circle.
-- span: the area of the circle and the plate, for the outline in Edit Mode. The box has the plate's full width.
local box, housing, plaque, strip, medal, span
local cells = {}             -- id -> a notice's button
local voices = {}            -- id -> def
local speaking               -- the id of the voice that's shown
local glide = { from = 0, to = 0, at = 0, w = 0 }   -- the plate's width: w now, on its way to `to` since `at`
-- Tick runs every frame while something moves. Otherwise the driver sleeps, and one timer wakes it.
--   due      when to call the voice's functions next
--   still    nothing moved in the last frame
--   wakeAt   when the timer fires
local beat = { due = 0, still = false, wakeAt = math.huge, items = {}, wide = {} }
local headline               -- Headline's { name, land, area, color }, or nil
local list, opened           -- the list's frame, and the notice that was clicked to open it
local laid = {}              -- N.Shown

local function Quiet() return InCombatLockdown() end

-- Call it after changing anything that moves or runs out.
function beat.Stir()
	beat.still = false
	if beat.driver then beat.driver:Wake() end
end

local function Before(a, b)
	local x, y = notices[a].order or 50, notices[b].order or 50
	if x ~= y then return x < y end
	return a < b
end

local function Sort()
	wipe(order)
	for id in pairs(notices) do order[#order + 1] = id end
	table.sort(order, Before)
end

-- Screen pixels per unit of the box.
local function PerPixel()
	local _, high = GetPhysicalScreenSize()
	return high / UIParent:GetHeight() * (box and box:GetScale() or 1)
end

-- Rounds to whole pixels, at least one.
local function Px(v, ppu)
	return UI.Px(v, ppu, 1)
end

local function Value(v, ...)
	if type(v) == "function" then return v(...) end
	return v
end

local function Hue(color)
	if type(color) == "function" then return color() end
	return color[1], color[2], color[3]
end

local function Rows(def)
	local rows = def and Value(def.rows, def)
	if type(rows) ~= "table" or #rows == 0 then return nil end
	return rows
end

local function Words(parent, font)
	return UI.Words(parent, font, nil, { wrap = false })
end

-- Theme.FontLine for a string's current font: where its baseline is and how tall its capitals are, as shares of `size`.
local function LineOf(fs, size)
	local file = fs:GetFont()
	if issecretvalue(file) or type(file) ~= "string" then return Theme.FontLine(size) end
	return Theme.FontLine(size, file)
end

-- none: what to return if the width is secret.
local function Width(fs, none)
	local w = fs:GetStringWidth()
	if w == nil or issecretvalue(w) then return none end
	return w
end

-- Replaces every digit with 0, so "12 yards" and "38 yards" measure the same. Leaves |T and |A codes alone.
local function Zeroed(text)
	if not text:find("|", 1, true) then return (text:gsub("%d", "0")) end
	local keep = {}
	text = text:gsub("|[TA].-|[ta]", function(e)
		keep[#keep + 1] = e
		return "\001"
	end)
	text = text:gsub("%d", "0")
	local i = 0
	return (text:gsub("\001", function()
		i = i + 1
		return keep[i]
	end))
end

-- The width to give a string. It's measured with its digits as 0 and rounded up to a multiple of STEP, so the plate
-- doesn't change size while a number counts.
-- FIT: extra space. In a box exactly as wide as GetStringWidth says, the game can still cut the text off with "...".
local STEP, FIT = 8, 4
local function Steady(fs, none)
	local text = fs:GetText()
	if text == nil or issecretvalue(text) then return Width(fs, none) end
	fs.ruler = fs.ruler or fs:GetParent():CreateFontString(nil, "BACKGROUND")
	local ruler = fs.ruler
	ruler:Hide()
	local object = fs:GetFontObject()
	ruler:SetFontObject(object)
	-- A look can change the font file without changing the font object, and then the ruler needs that file too. Otherwise
	-- the font object is better: a font family's GetFont returns only one alphabet's file, which can be narrower.
	local file, height, flags = fs:GetFont()
	local ownFile, ownHeight, ownFlags
	if type(object) == "table" and object.GetFont then ownFile, ownHeight, ownFlags = object:GetFont() end
	if file and not (file == ownFile and height == ownHeight and (flags or "") == (ownFlags or "")) then
		ruler:SetFont(file, height, flags or "")
	end
	ruler:SetText(Zeroed(text))
	local w = Width(ruler, none)
	-- A digit can be wider than 0.
	if w then w = math.max(w, Width(fs, 0)) end
	return w and math.ceil((w + FIT) / STEP) * STEP or w
end

-- Secret text can't be compared, so it counts as different.
local function Same(a, b)
	if issecretvalue(a) or issecretvalue(b) then return false end
	return a == b
end

-- The same as Zeroed(a) == Zeroed(b), but creates no strings, because this runs a few times a second. It's on `beat` to
-- save a local: the file is close to Lua's limit of 200.
function beat.Shaped(a, b)
	local n = #a
	if n ~= #b then return false end
	local byte = string.byte
	local inside = false
	for i = 1, n do
		local x, y = byte(a, i), byte(b, i)
		if x ~= y then
			if inside or x < 48 or x > 57 or y < 48 or y > 57 then return false end
		elseif x == 124 then
			-- "|T" or "|A" starts an icon's code, "|t" or "|a" ends it. Digits in there must match.
			local after = byte(a, i + 1)
			if not inside and (after == 84 or after == 65) then
				inside = true
			elseif inside and (after == 116 or after == 97) then
				inside = false
			end
		end
	end
	return true
end

local Make = Shy.Top.Make
local Plaque, Shape, Look, Hatch, Ring = Make.Plaque, Make.Shape, Make.Look, Make.Hatch, Make.Ring

-- Places a string with its baseline `base` below the plate's top. share: LineOf's first value.
local function Seat(fs, size, share, x, base)
	fs:SetHeight(size)
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", strip, "TOPLEFT", x, -(base - size * share))
end

-- The notices at the plate's right end

local Toggle

-- A notice's right-click menu. owner: the frame that was clicked, on the plate or in the list.
local function Menu(owner, id)
	local def = notices[id]
	if not def then return end
	UI.ContextMenu(owner, function(root)
		if def.title then root:CreateTitle(def.title) end
		if def.menu then def.menu(root) end
		if def.dismiss == false then return end
		if def.menu then root:CreateDivider() end
		root:CreateButton(def.dismissText or "Dismiss", function() N.Dismiss(id) end)
	end, { row = owner })
end

-- Creates a notice's button. Its light and hatch (an alarm's background) are on the strip, under it.
local function Cell(id)
	local b = CreateFrame("Button", nil, strip)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.light = strip:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.light, MEDIA .. "HoverLight")
	b.light:SetHeight(LIGHT)
	b.light:SetAlpha(REST)
	UI.LookLight(b.light)   -- hides it in looks without lights
	b:SetFrameLevel(strip:GetFrameLevel() + 1)
	b.hatch = Hatch(strip, strip.mask, true)
	b.hatch:Hide()
	b.glow = b:CreateTexture(nil, "BACKGROUND", nil, 2)
	b.glow:SetTexture(B.GLOW)
	b.glow:SetAlpha(0)
	b.ring = Ring(b)
	b.ring:SetSize(RING_FACE, RING_FACE)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.Concentric(b.ring, b.glyph, b.glow)
	b.words = Words(b, UI.NameFont(FONT))
	b.id = id
	HUD.Manage(box, b, false)
	b:SetScript("OnClick", function(self, button)
		if HUD.WasDragged(box) then return end
		local def = notices[self.id]
		if not def then return end
		UI.TipHide(self, true)
		if button == "RightButton" then
			Menu(self, self.id)
		elseif def.click then
			def.click(self)
		else
			Toggle(self.id)
		end
	end)
	b:SetScript("OnEnter", function(self)
		local def = notices[self.id]
		if not def then return end
		self.hot = true
		self.light:SetAlpha(HOT)
		self.glow:SetAlpha(self.lit and self.glow:GetAlpha() or 0.3)
		-- No tooltip while the list is open or something is being dragged.
		if (list and list:IsShown()) or HUD.InHand() then return end
		UI.Tip(self, def.title or "", Value(def.says, def), { side = "BOTTOM", note = Value(def.note, def),
			sections = Value(def.sections, def) })
	end)
	b:SetScript("OnLeave", function(self)
		self.hot = false
		self.light:SetAlpha(self.open and HOT or REST)
		if not self.lit then self.glow:SetAlpha(0) end
		UI.TipHide(self)
	end)
	return b
end

-- Fills a notice's button. Returns its width.
local function Dress(b, def, ppu)
	local fill = def.fill
	local glyph = Px(GLYPH, ppu)
	if def.glyph then
		Shy.Hover.Glyph(b.glyph, def.glyph, glyph)
	else
		UI.Mipped(b.glyph, def.icon or BUG_ART)
		b.glyph:SetTexCoord(0, 1, 0, 1)
	end
	b.glyph:SetSize(glyph, glyph)
	UI.Tint(b.glyph, fill and C.text or def.color or C.text)
	UI.Tint(b.glow, def.color or C.text)
	UI.Tint(b.light, fill or def.color or C.text)
	UI.Ink(b.words, fill and WHITE or C.text)
	b.ring:SetShown(fill ~= nil)
	b.hatch:SetShown(fill ~= nil)
	if fill then
		UI.Tint(b.ring, Theme.skin.metal)
		UI.Tint(b.hatch, fill, 0.85)
	end
	local words = def.count ~= nil and tostring(def.count) or def.text or ""
	b.words:SetText(words)
	local width = fill and Px(RING, ppu) or glyph
	if words ~= "" then width = width + Px(SPACE, ppu) + math.ceil(Width(b.words, 8) * ppu) / ppu end
	return width
end

-- The circle

-- Creates the circle. From bottom to top: face, track and arc (your XP), inside (what a voice shows), rim (the look's
-- border), over (what a voice puts on the edge).
local function Medal()
	local m = CreateFrame("Button", nil, box)
	m:SetSize(CIRCLE, CIRCLE)
	m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	m.glow = m:CreateTexture(nil, "BACKGROUND", nil, -6)
	m.glow:SetTexture(B.GLOW)
	m.glow:SetPoint("CENTER")
	m.glow:SetSize(CIRCLE * 1.6, CIRCLE * 1.6)
	m.glow:SetAlpha(0)
	m.face = m:CreateTexture(nil, "ARTWORK")
	UI.Mipped(m.face, MEDIA .. "Dial")
	m.face:SetSize(FACE, FACE)
	m.face:SetPoint("CENTER")
	UI.Tint(m.face, Theme.skin.metal)
	-- The arc is a Cooldown that's paused at your XP (see Arc).
	m.track = m:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(m.track, MEDIA .. "SpinnerTrack")
	m.track:SetSize(ARC, ARC)
	m.track:SetPoint("CENTER")
	UI.Tint(m.track, Theme.skin.metal, 0.35)
	m.arc = CreateFrame("Cooldown", nil, m)
	m.arc:SetSize(ARC, ARC)
	m.arc:SetPoint("CENTER")
	m.arc:SetSwipeTexture(MEDIA .. "SpinnerTrack")
	m.arc:SetDrawEdge(false)
	m.arc:SetDrawBling(false)
	m.arc:SetHideCountdownNumbers(true)
	m.arc:SetReverse(true)
	m.inside = CreateFrame("Frame", nil, m)
	m.inside:SetAllPoints()
	m.inside:SetFrameLevel(m.arc:GetFrameLevel() + 2)
	-- Call Theme.Centre on it when its text or font changes.
	m.level = Words(m.inside, UI.TitleFont(UI.TYPE.badge))
	m.level:SetPoint("CENTER", 0, 0)
	m.sign = m.inside:CreateTexture(nil, "OVERLAY")
	m.sign:SetPoint("CENTER")
	m.picture = m.inside:CreateTexture(nil, "ARTWORK", nil, 2)
	m.picture:SetSize(PICTURE, PICTURE)
	m.picture:SetPoint("CENTER")
	m.round = m.inside:CreateMaskTexture()
	m.round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m.round:SetAllPoints(m.picture)
	m.picture:AddMaskTexture(m.round)
	-- Behind a sign: a woven pattern and a soft light, the same as behind the quest arrow.
	m.weave = m.inside:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(m.weave, MEDIA .. "HatchDisc")
	m.weave:SetAllPoints(m.picture)
	m.weave:Hide()
	m.beam = m.inside:CreateTexture(nil, "ARTWORK", nil, 2)
	m.beam:SetTexture(B.GLOW)
	m.beam:SetSize(CIRCLE * BEAM, CIRCLE * BEAM)
	m.beam:SetPoint("CENTER")
	m.beam:Hide()
	m.count = Words(m.inside, UI.NameFont(UI.TYPE.small))
	m.count:SetJustifyH("CENTER")
	UI.Concentric(m.glow, m.face, m.track, m.sign, m.picture, m.weave, m.beam)
	m.seats = {}
	m.rim = CreateFrame("Frame", nil, m)
	m.rim:SetAllPoints()
	m.rim:SetFrameLevel(m.inside:GetFrameLevel() + 2)
	m.look = UI.LookRing(m.face, CIRCLE, m.rim)
	-- A look's border would cover the arc, so the arc goes above it.
	local arcLevel = m.arc:GetFrameLevel()
	function m:Arc()
		self.arc:SetFrameLevel(UI.LookRingArt(Theme.Look(), CIRCLE) and self.rim:GetFrameLevel() + 1 or arcLevel)
	end
	m:Arc()
	m.over = CreateFrame("Frame", nil, m)
	m.over:SetAllPoints()
	m.over:SetFrameLevel(m.rim:GetFrameLevel() + 2)
	m.overs = {}
	-- For `busy`: a comet that runs around the ring, the whole ring for the flare, and a glow behind the circle.
	local b = CreateFrame("Frame", nil, m)
	b:SetAllPoints()
	b:SetFrameLevel(m.rim:GetFrameLevel() + 1)
	b.glow = m:CreateTexture(nil, "BACKGROUND", nil, -5)
	b.glow:SetTexture(B.GLOW)
	b.glow:SetPoint("CENTER")
	b.glow:SetSize(CIRCLE * 1.9, CIRCLE * 1.9)
	b.glow:SetAlpha(0)
	b.ring = b:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(b.ring, MEDIA .. "SpinnerTrack")
	b.ring:SetSize(ARC, ARC)
	b.ring:SetPoint("CENTER")
	b.ring:SetBlendMode("ADD")
	b.comet = CreateFrame("Frame", nil, b)
	b.comet:SetAllPoints()
	local turning = {}
	for i, part in ipairs({ "Arc", "Head" }) do
		local t = b.comet:CreateTexture(nil, "ARTWORK", nil, i + 1)
		UI.Mipped(t, MEDIA .. "Spinner" .. part)
		t:SetSize(ARC, ARC)
		t:SetPoint("CENTER")
		if part == "Head" then UI.Tint(t, Theme.light, 0.9) end
		b[part:lower()] = t
		local group = t:CreateAnimationGroup()
		local turn = group:CreateAnimation("Rotation")
		turn:SetDegrees(-360)
		turn:SetDuration(BUSY.turn)
		group:SetLooping("REPEAT")
		turning[i] = group
	end
	-- Started together, so the comet's head stays on its tail.
	b:SetScript("OnShow", function()
		for _, group in ipairs(turning) do group:Play() end
	end)
	b:SetScript("OnHide", function()
		for _, group in ipairs(turning) do group:Stop() end
	end)
	b:Hide()
	m.busy = b
	return m
end

-- Shows your XP around the circle, except at the maximum level.
local function Arc(on)
	local m = medal
	local max = UnitXPMax("player")
	local level, top = UnitLevel("player"), GetMaxLevelForPlayerExpansion()
	local share = (max and max > 0 and not issecretvalue(max)) and (UnitXP("player") / max) or nil
	local show = on and share ~= nil and level < top
	m.track:SetShown(show)
	m.arc:SetShown(show)
	if not show then return end
	m.arc:SetSwipeColor(Theme.Accent())
	-- A 1000 second cooldown that started `share` of that time ago, then paused.
	m.arc:SetCooldown(GetTime() - share * 1000, 1000)
	m.arc:Pause()
end

-- The voices

-- Removes voices whose time is up, and returns the id with the highest priority.
local function Current()
	local best, at = nil, -math.huge
	local now = GetTime()
	for id, def in pairs(voices) do
		if def.untilAt and now >= def.untilAt then
			voices[id] = nil
		elseif (def.priority or 0) > at then
			best, at = id, def.priority or 0
		end
	end
	return best
end

local Lay, Show

-- Sets the circle, the plate's fill and the glow for a voice.
local function Fill(m, id, def)
	for sid, seat in pairs(m.seats) do seat:SetShown(sid == id) end
	for sid, over in pairs(m.overs) do over:SetShown(sid == id) end
	m.level:Hide()
	m.sign:Hide()
	m.picture:Hide()
	m.weave:Hide()
	m.beam:Hide()
	UI.Tint(m.face, Theme.skin.metal)
	m.look:Plain(true)
	strip.light:SetAlpha(1)
	strip.drain:SetShown(def.fill ~= nil)
	if def.fill then
		UI.Tint(strip.drain.fill, def.fill, 1)
		strip.drain:Share(def.share or 1)
	end
	m.count:SetShown(def.count ~= nil)
	m.count:SetText(def.count or "")
	Theme.Centre(m.count, m.inside, 0, -11)
	if def.seat then
		local seat = m.seats[id]
		if not seat then
			seat = CreateFrame("Frame", nil, m.inside)
			seat:SetAllPoints()
			m.seats[id] = seat
			local over = CreateFrame("Frame", nil, m.over)
			over:SetAllPoints()
			m.overs[id] = over
			def.seat(seat, over)
		end
		seat:Show()
		m.overs[id]:Show()
	elseif def.level then
		m.level:SetText(def.level)
		Theme.Centre(m.level, m.inside)
		m.level:Show()
	elseif def.icon then
		UI.Mipped(m.picture, def.icon)
		m.picture:SetTexCoord(ZOOM, 1 - ZOOM, ZOOM, 1 - ZOOM)
		m.picture:Show()
	elseif def.glyph then
		local light = Make.Light(def.lamp or def.color or Theme.Accent)
		local fills = Make.SeatSign(m.sign, def.glyph, CIRCLE, m.inside, def.count and 6 or 0)
		UI.Tint(m.sign, light)
		m.sign:Show()
		UI.Tint(m.face, light)
		-- If the color means something, like red for an error, the look's border is hidden so the colored ring shows.
		local meant = def.lamp or def.color
		m.look:Plain(meant == nil or meant == Theme.Accent or meant == C.hot)
		Shy.Skin.WeaveTint(m.weave, light)
		m.weave:Show()
		UI.Tint(m.beam, light, BEAM_ALPHA)
		m.beam:Show()
		if fills then
			Theme.Centre(m.count, m.inside, COUNT_AT, -COUNT_AT)
		end
	end
	UI.Tint(m.glow, def.color or Theme.Accent)
	m.glow:SetAlpha(def.icon and 0.45 or 0)
	Arc(def.arc == true)
end

local function Rests() return Shy.core.db.headRest ~= false end

-- Whether the current voice is a `seen` one whose `hold` hasn't started.
local function Unseen()
	local def = speaking and voices[speaking]
	return def ~= nil and def.seen == true and def.hold ~= nil and def.untilAt == nil
end

-- Starts the `hold` of a `seen` voice once it's visible: no headline over it, and the UI neither hidden nor faded out.
local function Begin()
	if not Unseen() or headline or not box or not box:IsVisible() or UIParent:GetAlpha() < 0.5 then return end
	voices[speaking].untilAt = GetTime() + voices[speaking].hold
end

-- Shows the current voice, if it changed.
local function Speak(force)
	if not medal then return end
	local id = Current()
	local def = id and voices[id]
	if id ~= speaking or force then
		if id ~= speaking then
			BUSY.state = nil
			BUSY.Put(0, 0, GetTime())
			-- A `seen` voice that gets covered starts its `hold` again when it's back.
			local covered = speaking and voices[speaking]
			if covered and covered.seen then covered.untilAt = nil end
		end
		speaking = id
		beat.Stir()
		if def then Fill(medal, id, def) end
		local quiet = Quiet()
		medal.inside.at = not quiet and GetTime() or nil
		medal.inside:SetAlpha(quiet and 1 or 0)
		medal.over:SetAlpha(quiet and 1 or 0)
		-- The last voice may have left the text half faded.
		if quiet and not headline then
			strip.title:SetAlpha(1)
			strip.under:SetAlpha(1)
			strip.right:SetAlpha(1)
		end
		if box and not Rests() then HUD.Update(box) end
		if Lay then Lay() end
		Begin()
	end
end

-- What the plate says now, from the headline or the voice.
-- Returns title, lower line, their colors, the light's color, whether it's a headline (bigger), and `right`.
local function Said()
	if headline then
		local under = headline.land and headline.area and (headline.land .. "  ·  " .. headline.area) or headline.land or headline.area or ""
		return headline.name or "", under, C.text, C.head, headline.color, true, ""
	end
	local def = speaking and voices[speaking]
	if not def then return "", "", C.text, C.head, Theme.Accent, false, "" end
	return Value(def.title, def) or "", Value(def.under, def) or "", def.titleColor or C.text, def.underColor or C.head,
		def.color or Theme.Accent, false, def.right or ""
end

-- The plate

-- Lay sets the text and the notices and works out the plate's width. The text is anchored to the plate's left end and
-- the notices to its right, so nothing jumps while the width glides or when the column makes the plate wider.

local function Ease(u) return 1 - (1 - u) ^ 3 end

local function Settle()
	glide.w, glide.from = glide.to, glide.to
	strip:SetWidth(glide.w)
end

-- Starts the glide to a width. Does nothing if it's already going there.
local function Aim(width)
	if width == glide.to then
		if glide.w ~= width and (Quiet() or not box:IsShown()) then Settle() end
		return
	end
	glide.from, glide.to, glide.at = glide.w, width, GetTime()
	beat.Stir()
	if Quiet() or not box:IsShown() or glide.w <= 1 then Settle() end
end

-- Moves the plate by a part of a pixel, so its top and its middle are on whole ones wherever the column puts the box.
local function Snap()
	if not strip then return end
	local ppu = PerPixel()
	local top, middle = box:GetTop(), select(1, box:GetCenter())
	if not top or not middle then return end
	local dy = (math.floor(top * ppu + 0.5) - top * ppu) / ppu
	local dx = (math.floor(middle * ppu + 0.5) - middle * ppu) / ppu
	strip:ClearAllPoints()
	strip:SetPoint("TOP", box, "TOP", dx, dy - PLATE_Y)
end

function Lay()
	if not box then return end
	local ppu = PerPixel()
	local title, under, ink, underInk, light, big, right = Said()
	local size = big and BIG or TITLE
	UI.TitleFace(strip.title, size)
	-- Some looks set a font and colors. The colors only replace our default ones, not ones that mean something.
	local letters = UI.LookLetters()
	if letters then
		strip.title:SetFont(letters.file, size, "")
		strip.under:SetFont(letters.file, UNDER, "")
		if ink == C.text then ink = letters.title end
		if underInk == C.head then underInk = letters.under end
	end
	strip.title:SetText(title)
	strip.under:SetText(under)
	UI.Ink(strip.title, ink)
	UI.Ink(strip.under, underInk)
	strip.title:SetWordWrap(false)
	strip.title:SetJustifyV("TOP")
	strip.title:SetWidth(0)
	strip.under:SetWidth(0)
	local beside, taken = right ~= "", 0
	strip.right:SetShown(beside)
	if beside then
		UI.TitleFace(strip.right, size)
		strip.right:SetText(right)
		UI.Ink(strip.right, ink)
		taken = Px(BESIDE, ppu) + Steady(strip.right, 0)
	end
	local titleWide = Steady(strip.title, WIDEST) + taken
	local words = math.max(titleWide, Steady(strip.under, 0))
	-- A title that's too long and has nothing under it, like an error, gets a smaller font, and then two lines.
	local lines = 1
	if words > WIDEST and under == "" and not big and not beside then
		size = SMALL
		UI.TitleFace(strip.title, size)
		strip.title:SetWidth(0)
		words = Steady(strip.title, WIDEST)
		if words > WIDEST then
			lines = 2
			strip.title:SetWordWrap(true)
			words = math.min(WIDEST, math.max(LEAST, words * 0.6 + 16))
		end
	end
	words = math.ceil(math.min(WIDEST, math.max(LEAST, words)) * ppu) / ppu
	-- For beat.Under. titleWide is nil when it can't be used.
	beat.titleWide, beat.words, beat.ppu = under ~= "" and not big and titleWide or nil, words, ppu
	strip.title:SetWidth(words - taken)
	strip.under:SetWidth(words)
	-- Center both lines on the plate together, by the height of their capitals.
	local x = Px(R + INSET, ppu)
	local titleShare, titleCap = LineOf(strip.title, size)
	local underShare, underCap = LineOf(strip.under, UNDER)
	local titleCaps, underCaps = titleCap * size + (lines - 1) * size * LEADING, (under ~= "") and underCap * UNDER or 0
	local block = titleCaps + (under ~= "" and BETWEEN + underCaps or 0)
	local base = math.floor(((TALL - block) / 2 - LIFT + titleCap * size) * ppu + 0.5) / ppu
	-- An outlined font starts a little further right (Theme.Lead). Moving it left lines both rows up.
	Seat(strip.title, size, titleShare, x - Theme.Lead(strip.title), base)
	if lines > 1 then strip.title:SetHeight(size * LEADING * lines + 2) end
	if beside then
		strip.right:SetHeight(size)
		strip.right:ClearAllPoints()
		strip.right:SetPoint("TOPRIGHT", strip, "TOPLEFT", x + words, -(base - size * titleShare))
	end
	Seat(strip.under, UNDER, underShare, x, math.floor((base + BETWEEN + underCaps) * ppu + 0.5) / ppu)
	strip.under:SetShown(under ~= "")
	-- How thick the look's border is on the top, right and bottom. Lights and fills stay inside it.
	local _, it, ir, ib = Make.FillIn(plaque)
	it, ir, ib = Px(it, ppu), Px(ir, ppu), Px(ib, ppu)
	local hair = Px(UI.LookArt.FILL_IN, ppu)
	local endIn, lit = Px(END, ppu) - hair + ir, -math.max(0, it - hair)
	strip.light:ClearAllPoints()
	strip.light:SetPoint("TOPLEFT", strip, "TOPLEFT", Px(R, ppu), lit)
	strip.light:SetPoint("TOPRIGHT", strip, "TOPLEFT", x + words + Px(6, ppu), lit)
	UI.Tint(strip.light, light or Theme.Accent, 0.85)
	-- The notices, with a thin line before them, and the alarm last. `at` adds up the width from the left.
	local gap, sep = Px(GAP, ppu), Px(SEP, ppu)
	local at = x + words
	local items, wide, alarm = beat.items, beat.wide, nil
	for i = #items, 1, -1 do items[i] = nil end
	for _, id in ipairs(order) do
		if notices[id].fill and not alarm then alarm = id else items[#items + 1] = id end
	end
	-- Measure them all first (`run` is their total width), then place each one `off` from the plate's right end.
	local high = Px(TALL, ppu)
	strip.mask:SetHeight(high)
	local run = 0
	for _, b in pairs(cells) do b.used = false end
	for i, id in ipairs(items) do
		local b = cells[id] or Cell(id)
		cells[id] = b
		b.used = true
		wide[i] = Dress(b, notices[id], ppu)
		run = run + wide[i] + (i < #items and gap or 0)
	end
	local alarmWide = 0
	if alarm then
		cells[alarm] = cells[alarm] or Cell(alarm)
		cells[alarm].used = true
		alarmWide = Dress(cells[alarm], notices[alarm], ppu)
	end
	-- From the plate's right end to the last notice.
	local tail = endIn
	if alarm then tail = alarmWide + endIn + Px(END, ppu) - Px(4, ppu) end
	strip.sep:SetShown(#items > 0)
	if #items > 0 then
		strip.sep:ClearAllPoints()
		strip.sep:SetPoint("TOPLEFT", strip, "TOPRIGHT", -(tail + run + sep), -Px(8, ppu))
		strip.sep:SetPoint("BOTTOMLEFT", strip, "BOTTOMRIGHT", -(tail + run + sep), Px(8, ppu))
		at = at + 2 * sep + run
	end
	local off = tail + run
	for i, id in ipairs(items) do
		local b, w = cells[id], wide[i]
		off = off - w
		b.off = off   -- for Leave
		b:SetAlpha(1)
		b:ClearAllPoints()
		b:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -off, 0)
		b:SetSize(w, high)
		b.glyph:ClearAllPoints()
		b.glyph:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.words:ClearAllPoints()
		b.words:SetPoint("LEFT", b.glyph, "RIGHT", Px(SPACE, ppu), 0)
		b.light:ClearAllPoints()
		b.light:SetPoint("TOPLEFT", strip, "TOPRIGHT", -(off + w + Px(3, ppu)), lit)
		b.light:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -(off - Px(3, ppu)), lit)
		local reach = Px(GLYPH * 2.4, ppu)
		b.glow:SetSize(reach, reach)
		b.glow:ClearAllPoints()
		b.glow:SetPoint("CENTER", b.glyph, "CENTER")
		b:Show()
		b.light:Show()
		b.hatch:Hide()
		off = off - (i < #items and gap or 0)
	end
	local width = at + endIn
	if alarm then
		local b, w = cells[alarm], alarmWide
		local start = at + Px(END, ppu) - Px(4, ppu)
		width = start + w + endIn
		local ring = Px(RING, ppu)
		b:ClearAllPoints()
		b:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -endIn, 0)
		b:SetSize(w, high)
		b.ring:ClearAllPoints()
		b.ring:SetPoint("CENTER", b, "LEFT", ring / 2, 0)
		b.glyph:ClearAllPoints()
		b.glyph:SetPoint("CENTER", b.ring, "CENTER")
		b.words:ClearAllPoints()
		b.words:SetPoint("LEFT", b, "LEFT", ring + Px(SPACE, ppu), 0)
		-- The color runs from behind the ring to the plate's end.
		b.hatch:ClearAllPoints()
		b.hatch:SetPoint("TOPLEFT", b, "TOPLEFT", ring / 2, -it)
		b.hatch:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -ir, ib)
		b.light:ClearAllPoints()
		b.light:SetPoint("TOPLEFT", b, "TOPLEFT", ring - Px(4, ppu), -it)
		b.light:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -ir, -it)
		local reach = Px(GLYPH * 2.4, ppu)
		b.glow:SetSize(reach, reach)
		b.glow:ClearAllPoints()
		b.glow:SetPoint("CENTER", b.ring, "CENTER")
		b:Show()
		b.light:Show()
	end
	for _, b in pairs(cells) do
		if not b.used then
			b:Hide()
			b.light:Hide()
			b.hatch:Hide()
		end
	end
	-- The plate is as wide as the column's widest piece (Shy.Top.Width), and an even number of pixels, so its middle is on
	-- one. A bar (`fill`) is only as wide as its text, so it looks like a meter, unless something is in the drawer.
	local voice = speaking and voices[speaking]
	local bar = voice ~= nil and voice.fill ~= nil and not headline and not Shy.Top.Hanging()
	local hung = list ~= nil and list:IsShown()
	-- Only while the list is open, because Shy.Top.Bay also sets the drawer up for the look.
	local left, right, lip
	if hung then
		left, right, lip = Shy.Top.Bay()
		width = math.max(width, list.need + left + right)
	end
	Shy.Top.Want(box, bar and 0 or width)
	local own = width
	if not bar then width = math.max(width, Shy.Top.Width()) end
	width = math.ceil(width * ppu / 2) * 2 / ppu
	-- On a bar, `right` is anchored to the right end, so it moves with it while the width glides.
	if voice ~= nil and voice.fill ~= nil and beside then
		strip.right:ClearAllPoints()
		strip.right:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -(own - x - words), -(base - size * titleShare))
	end
	Look(plaque)
	strip:SetHeight(high)
	-- The box has half a circle's width on each side of the plate, so the plate is centered. It grows in the direction you
	-- chose (Shy.Top.HeadAlign).
	local targetW, targetH = width + 2 * Px(R, ppu), Px(CIRCLE, ppu)
	Shy.Top.ResizeAnchored(box, targetW, targetH, Shy.Top.HeadAlign(box), false)
	Aim(width)
	Snap()
	-- The list goes inside the drawer, below the plate, or above it when the column is upside down (Shy.Top.Up).
	if hung then
		list:ClearAllPoints()
		if Shy.Top.Up() then
			list:SetPoint("BOTTOMLEFT", strip, "TOPLEFT", left, lip)
			list:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT", -right, lip)
		else
			list:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", left, -lip)
			list:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT", -right, -lip)
		end
	end
end

-- Sets only the lower line, which changes often (a distance). Returns false if the plate's width would change, and then
-- the caller has to call Lay. If only digits changed, it doesn't even measure.
function beat.Under(under, was)
	if issecretvalue(under) or issecretvalue(was) or under == "" or was == "" then return false end
	local fs = strip.under
	if beat.Shaped(under, was) then
		fs:SetText(under)
		return true
	end
	if not beat.titleWide then return false end
	fs:SetWidth(0)
	fs:SetText(under)
	local ppu = beat.ppu
	local words = math.max(beat.titleWide, Steady(fs, 0))
	words = math.ceil(math.min(WIDEST, math.max(LEAST, words)) * ppu) / ppu
	fs:SetWidth(beat.words)
	return words == beat.words
end

function Show()
	if not box then return end
	HUD.Update(box)
	Lay()
end

-- Slides out the notices whose `hold` is over, and clears them.
local leaving = false        -- whether any notice is sliding out
local function Leave(now)
	leaving = false
	local done
	for id, def in pairs(notices) do
		if def.leaving then
			local u = Quiet() and 1 or math.min(1, (now - def.leaving) / LEAVE)
			local b = cells[id]
			if u >= 1 then
				done = done or {}
				done[#done + 1] = id
			else
				leaving = true
				if b and b.off then
					b:ClearAllPoints()
					b:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -b.off, RISE * u * u)
					b:SetAlpha(1 - u)
					b.light:SetAlpha(REST * (1 - u))
				end
			end
		end
	end
	for _, id in ipairs(done or {}) do
		local gone = notices[id].gone
		N.Clear(id)
		if gone then gone() end
	end
end

-- Checks every `hold`. The mouse on the head or an open list gives a notice GRACE more seconds.
local function Expire(now)
	local held
	for _, def in pairs(notices) do
		if def.untilAt and not def.leaving and now >= def.untilAt then
			if held == nil then held = (list ~= nil and list:IsShown()) or strip:IsMouseOver() or medal:IsMouseOver() end
			if held then
				def.untilAt = now + GRACE
			else
				def.leaving = now
				leaving = true
			end
		end
	end
end

-- `busy`: Step runs every frame and works out k (how visible the comet is) and lit (the flare). Put shows them.
function BUSY.Put(k, lit, now)
	local m = medal
	local b = m.busy
	if k > 0 or lit > 0 then
		if not b:IsShown() then b:Show() end
		b.comet:SetAlpha(k)
		local breath = 0.5 + 0.5 * math.sin(2 * math.pi * now / BUSY.breath)
		b.glow:SetAlpha(k * (0.2 + 0.3 * breath) + lit * 0.8)
		b.ring:SetAlpha(lit)
	elseif b:IsShown() then
		b:Hide()
		b.glow:SetAlpha(0)
	end
	if k == BUSY.k and BUSY.says == BUSY.said then return end
	BUSY.k, BUSY.said = k, BUSY.says
	-- The XP arc is on the same ring as the comet.
	m.track:SetAlpha(1 - k)
	m.arc:SetAlpha(1 - k)
	-- While a new voice fades in (inside.at), Tick sets these.
	if not m.inside.at then
		m.inside:SetAlpha(1 - (1 - BUSY.inside) * k)
		strip.under:SetAlpha(BUSY.says and 1 or 1 - (1 - BUSY.guess) * k)
	end
end
function BUSY.Step(now, elapsed)
	local def = speaking and voices[speaking]
	local busy = def ~= nil and def.busy ~= nil and not headline and Value(def.busy, def)
	local on = busy and true or false
	-- A string: `under` says what's happening, so it isn't dimmed.
	BUSY.says = type(busy) == "string" or nil
	local state = BUSY.state
	if on then
		if state == nil then
			BUSY.state, BUSY.at = "wait", now
		elseif state == "flare" then
			BUSY.state, BUSY.at = "spin", now
		end
		if BUSY.state == "wait" and now - BUSY.at >= BUSY.wait then
			BUSY.state, BUSY.at = "spin", now
			local r, g, b = Hue(def.color or Theme.Accent)
			UI.Tint(medal.busy.arc, { r, g, b })
			UI.Tint(medal.busy.glow, { r, g, b })
			UI.Tint(medal.busy.ring, { Theme.Hot(r, g, b) })
		end
	elseif state == "wait" then
		BUSY.state = nil
	elseif state == "spin" then
		BUSY.state, BUSY.at = "flare", now
	end
	state = BUSY.state
	local want = state == "spin" and 1 or 0
	local k = BUSY.k
	if Quiet() then
		k = want
	elseif k ~= want then
		k = want > k and math.min(1, k + elapsed / BUSY.fade) or math.max(0, k - elapsed / BUSY.fade)
	end
	local lit = 0
	if state == "flare" then
		local u = (now - BUSY.at) / BUSY.flare
		if u >= 1 then
			BUSY.state = nil
		elseif not Quiet() then
			lit = math.sin(math.pi * u)
		end
	end
	BUSY.Put(k, lit, now)
end

local function Tick(elapsed)
	-- beat.Stir, called by anything below, sets it back to false.
	beat.still = true
	local now = GetTime()
	if leaving then Leave(now) end
	local u = GLIDE > 0 and math.min(1, (now - glide.at) / GLIDE) or 1
	local w = glide.from + (glide.to - glide.from) * Ease(u)
	if w ~= glide.w then
		glide.w = w
		strip:SetWidth(math.max(w, 1))
	end
	-- A new voice fades in.
	local inside = medal.inside
	if inside.at then
		local a = math.min(1, (now - inside.at) / SPEAK)
		inside:SetAlpha(a)
		medal.over:SetAlpha(a)
		strip.title:SetAlpha(a)
		strip.under:SetAlpha(a)
		strip.right:SetAlpha(a)
		if a >= 1 then inside.at = nil end
	end
	BUSY.Step(now, elapsed)
	local voice = speaking and voices[speaking]
	if voice and voice.pulse then
		local u = (now % PULSE) / PULSE
		local b = u < SWELL and math.sin(math.pi * u / SWELL) or 0
		medal.glow:SetAlpha(0.35 + 0.65 * b)
		strip.light:SetAlpha(0.6 + 0.4 * b)
	end
	local moving = leaving or u < 1 or inside.at ~= nil or BUSY.state ~= nil or BUSY.k > 0 or (voice ~= nil and voice.pulse == true)
	if now >= beat.due then
		beat.due = now + EVERY
		Expire(now)
		if leaving then moving = true end
		if Current() ~= speaking then
			Speak()
		else
			Begin()
			local def = speaking and voices[speaking]
			-- Call the voice's functions, and lay the plate out again only if the text changed.
			if def and not headline and (type(def.title) == "function" or type(def.under) == "function") then
				local title, under = Value(def.title, def) or "", Value(def.under, def) or ""
				local was = strip.under:GetText() or ""
				local sameTitle = Same(title, strip.title:GetText())
				if not (sameTitle and Same(under, was)) and not (sameTitle and beat.Under(under, was)) then Lay() end
			end
		end
	end
	for _, b in pairs(cells) do
		if b.lit then
			local t = (now - b.lit) / FLARE
			if t >= 1 then
				b.lit = nil
				b.glow:SetAlpha(b.hot and 0.3 or 0)
				b.light:SetAlpha(b.hot and HOT or REST)
			else
				moving = true
				local flare = math.sin(t * math.pi)
				b.glow:SetAlpha(0.6 * flare)
				b.light:SetAlpha(REST + (1 - REST) * flare)
			end
		end
	end
	if moving then beat.still = false end
end

-- Whether the current voice has functions that must be called on a timer.
local function Polled()
	local def = speaking and voices[speaking]
	return def ~= nil and not def.told and not headline
		and (type(def.title) == "function" or type(def.under) == "function" or type(def.busy) == "function")
end

local function Ring()
	-- C_Timer.After can't be cancelled, so older timers still fire. They find wakeAt changed and do nothing.
	if GetTime() >= beat.wakeAt - 0.01 then
		beat.wakeAt = math.huge
		beat.driver:Wake()
	end
end

-- The driver's function. Returns true to run again next frame. Otherwise it sets a timer for when the next `hold` runs
-- out, or for the next call of the voice's functions.
local function Run(elapsed)
	Tick(elapsed)
	if not beat.still then return true end
	local now, soonest = GetTime(), math.huge
	for _, def in pairs(notices) do
		if def.untilAt and not def.leaving and def.untilAt < soonest then soonest = def.untilAt end
	end
	for _, def in pairs(voices) do
		if def.untilAt and def.untilAt < soonest then soonest = def.untilAt end
	end
	if Unseen() and beat.due < soonest then soonest = beat.due end
	if Polled() then
		local read = Shy.Moving() and beat.due or beat.due - EVERY + RESTING
		if read < soonest then soonest = read end
	end
	if soonest < beat.wakeAt then
		beat.wakeAt = soonest
		C_Timer.After(math.max(0, soonest - now), Ring)
	end
	return false
end

-- The default voice: your level, your area and your zone

local function Caps(text)
	if text == nil or issecretvalue(text) then return text end
	return text:upper()
end

-- told: zone events call Lay (see Build), so it needs no timer.
local LEVEL = {
	priority = 0, arc = true, told = true,
	title = function()
		local area = GetMinimapZoneText()
		if area == nil or (not issecretvalue(area) and area == "") then return GetZoneText() end
		return area
	end,
	under = function()
		local zone, area = GetZoneText(), GetMinimapZoneText()
		if not issecretvalue(zone) and not issecretvalue(area) and zone == area then return "" end
		return Caps(zone) or ""
	end,
}

local function Level()
	LEVEL.level = tostring(UnitLevel("player"))
	if speaking == "level" and medal then
		medal.level:SetText(LEVEL.level)
		Theme.Centre(medal.level, medal.inside)
		Arc(true)
	end
end

-- A picture of the head, for previews and pickers. It doesn't take the mouse.
--   Shy.Notices.Picture(parent, {
--       seat = function(frame, over) end,    -- as for Voice. Without it, it shows your level.
--       title, under, color, titleColor, underColor,
--       widest = 300,                        -- the text's maximum width
--   }) -> frame
--   frame:Say(title, under, underColor)      -- changes the text and the width
--   frame.circle, frame.title, frame.under
function N.Picture(parent, def)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(CIRCLE)
	f:EnableMouse(false)
	local widest = def.widest or WIDEST
	local p = Plaque(f, true)
	Shape(f, p, PLATE_Y, CIRCLE, true, TALL)
	Look(p)
	local light = f:CreateTexture(nil, "ARTWORK")
	UI.Mipped(light, MEDIA .. "HoverLight")
	light:SetHeight(LIGHT)
	UI.Tint(light, def.color or Theme.Accent, 0.85)
	f.title = Words(f, UI.TitleFont(TITLE))
	f.title:SetJustifyV("TOP")
	f.under = Words(f, UI.NameFont(UNDER))
	UI.Ink(f.title, def.titleColor or C.text)
	f.circle = CreateFrame("Frame", nil, f)
	f.circle:SetSize(CIRCLE, CIRCLE)
	f.circle:SetPoint("CENTER", f, "LEFT", CIRCLE, 0)
	f.circle:EnableMouse(false)
	local face = f.circle:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(face, MEDIA .. "Dial")
	face:SetSize(FACE, FACE)
	face:SetPoint("CENTER")
	UI.Tint(face, Theme.skin.metal)
	UI.Concentric(face)
	local rim = CreateFrame("Frame", nil, f.circle)
	rim:SetAllPoints()
	rim:SetFrameLevel(f.circle:GetFrameLevel() + 2)
	UI.LookRing(face, CIRCLE, rim)
	if def.seat then
		local over = CreateFrame("Frame", nil, f.circle)
		over:SetAllPoints()
		over:SetFrameLevel(rim:GetFrameLevel() + 2)
		def.seat(f.circle, over)
	else
		local level = Words(f.circle, UI.TitleFont(UI.TYPE.badge))
		level:SetText(tostring(UnitLevel("player") or 1))
		UI.Ink(level, C.text)
		Theme.Centre(level, f.circle)
	end

	-- The same layout as Lay.
	local x = R + INSET
	function f:Say(title, under, underColor)
		under = under or ""
		self.title:SetWidth(0)
		self.under:SetWidth(0)
		self.title:SetText(title or "")
		self.under:SetText(under)
		UI.Ink(self.under, underColor or C.head)
		local words = math.max(Width(self.title, 0), Width(self.under, 0))
		words = math.min(widest, math.max(LEAST, math.ceil((words + FIT) / STEP) * STEP))
		self.title:SetWidth(words)
		self.under:SetWidth(words)
		local titleShare, titleCap = LineOf(self.title, TITLE)
		local underShare, underCap = LineOf(self.under, UNDER)
		local titleCaps, underCaps = titleCap * TITLE, (under ~= "") and underCap * UNDER or 0
		local block = titleCaps + (under ~= "" and BETWEEN + underCaps or 0)
		local base = (TALL - block) / 2 - LIFT + titleCaps
		self.title:SetHeight(TITLE)
		self.title:ClearAllPoints()
		self.title:SetPoint("TOPLEFT", self, "TOPLEFT", CIRCLE + x - Theme.Lead(self.title), -(PLATE_Y + base - TITLE * titleShare))
		self.under:SetHeight(UNDER)
		self.under:ClearAllPoints()
		self.under:SetPoint("TOPLEFT", self, "TOPLEFT", CIRCLE + x, -(PLATE_Y + base + BETWEEN + underCaps - UNDER * underShare))
		self.under:SetShown(under ~= "")
		light:ClearAllPoints()
		light:SetPoint("TOPLEFT", self, "TOPLEFT", CIRCLE + R, -PLATE_Y)
		light:SetPoint("TOPRIGHT", self, "TOPLEFT", CIRCLE + x + words + 6, -PLATE_Y)
		self:SetWidth(CIRCLE + x + words + END)
	end
	f:Say(def.title or "", def.under, def.underColor)
	return f
end

local function Sample(parent)
	return N.Picture(parent, { title = GetZoneText() or "Your zone", under = "52.3, 41.8", color = C.good })
end

-- The list

local rowPool, labelPool = {}, {}
local CELL = Make.CELL

-- Returns heading i of the list, creating it if needed. It has the notice's icon, title, click and an × to dismiss it.
local function Label(i)
	local l = labelPool[i]
	if l then return l end
	l = Make.Heading(list)
	l.hit = CreateFrame("Button", nil, l)
	l.hit:SetAllPoints()
	l.hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	l.lit = l.hit:CreateTexture(nil, "BACKGROUND", nil, 1)
	l.lit:SetAllPoints()
	l.lit:SetColorTexture(1, 1, 1, CELL.HOT)
	l.lit:Hide()
	l.hit:SetScript("OnEnter", function() l.lit:SetShown(l.clicks == true) end)
	l.hit:SetScript("OnLeave", function() l.lit:Hide() end)
	l.hit:SetScript("OnClick", function(self, button)
		local def = notices[l.id]
		if not def then return end
		if button == "RightButton" then
			Menu(self, l.id)
		elseif def.click then
			N.Close()
			def.click(self)
		end
	end)
	l.cross = CreateFrame("Button", nil, l)
	l.cross:SetSize(CROSS, CROSS)
	l.cross:SetPoint("RIGHT", l, "RIGHT", -2, 0)
	l.cross:SetFrameLevel(l.hit:GetFrameLevel() + 1)
	l.cross.glyph = l.cross:CreateTexture(nil, "OVERLAY")
	UI.Mipped(l.cross.glyph, UI.CLOSE_GLYPH)
	l.cross.glyph:SetSize(CROSS_GLYPH, CROSS_GLYPH)
	l.cross.glyph:SetPoint("CENTER")
	UI.Tint(l.cross.glyph, C.dim)
	l.cross:SetScript("OnEnter", function(self) UI.Tint(self.glyph, C.hot) end)
	l.cross:SetScript("OnLeave", function(self) UI.Tint(self.glyph, C.dim) end)
	l.cross:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		N.Dismiss(l.id)
	end)
	labelPool[i] = l
	return l
end

-- Fills a heading. Returns the width it needs. The title is centered, so the × counts twice.
local function DressLabel(l, id, def)
	l.id = id
	l.clicks = def.click ~= nil
	l.lit:Hide()
	local need = l:Set({ sign = def.glyph, file = not def.glyph and (def.icon or BUG_ART) or nil,
		title = def.title, color = def.color }) or LIST_MOST
	local dismiss = def.dismiss ~= false
	l.cross:SetShown(dismiss)
	UI.Tint(l.cross.glyph, C.dim)
	l.right:ClearAllPoints()
	l.right:SetPoint("LEFT", l.words, "RIGHT", 6, 0)
	if dismiss then
		l.right:SetPoint("RIGHT", l.cross, "LEFT", 0, 0)
		return need + 2 * CROSS
	end
	l.right:SetPoint("RIGHT", l, "RIGHT", -CELL.PAD, 0)
	return need
end

local function RowTip(r)
	local row = r.row
	if not row then return end
	if row.link or row.spell then
		GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
		if row.link then GameTooltip:SetHyperlink(row.link) else GameTooltip:SetSpellByID(row.spell) end
		GameTooltip:Show()
	end
end

-- Returns row i of the list, creating it if needed.
local function Row(i)
	local r = rowPool[i]
	if r then return r end
	r = Make.Cell(list, "Button")
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r:SetScript("OnEnter", function(self)
		self:Hot(true)
		RowTip(self)
	end)
	r:SetScript("OnLeave", function(self)
		self:Hot(false)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	r:SetScript("OnClick", function(self, button)
		local row, def = self.row, notices[self.id]
		if not row then return end
		if button == "RightButton" then
			if def then Menu(self, self.id) end
		elseif IsModifiedClick("CHATLINK") then
			local link = row.link or (row.spell and C_Spell.GetSpellLink(row.spell))
			if link then ChatFrameUtil.InsertLink(link) end
		elseif row.click then
			N.Close()
			row.click(row)
		end
	end)
	rowPool[i] = r
	return r
end

-- Fills a row. Returns the width it needs.
local function DressRow(r, row, def)
	r.row = row
	r:Hot(false)
	local marked = row.icon ~= nil and row.quality and row.quality >= 2 and row.color
	return r:Set({ icon = row.icon, mark = marked and row.color or nil, sign = row.glyph or def.glyph or "note",
		color = row.tint or def.color or C.text, name = row.text or "", nameColor = row.color or C.text,
		right = row.right or "", rightColor = row.rightColor or C.head, indent = row.indent }) or LIST_MOST
end

-- The last row, "Dismiss all".
local function Foot()
	if list.foot then return list.foot end
	local f = Make.Cell(list, "Button")
	f:RegisterForClicks("LeftButtonUp")
	f:SetScript("OnEnter", function(self) self:Hot(true) end)
	f:SetScript("OnLeave", function(self) self:Hot(false) end)
	f:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		N.DismissAll()
	end)
	list.foot = f
	return f
end

-- Fills the list and sets list.need, the width its text needs. Returns false if there are no notices.
local function Lines()
	wipe(laid)
	local sections, dismissable = {}, 0
	for _, id in ipairs(order) do
		local def = notices[id]
		sections[#sections + 1] = { id = id, def = def, rows = Rows(def) or {} }
		if def.dismiss ~= false then dismissable = dismissable + 1 end
	end
	if #sections == 0 then return false end
	local need, y, nRow, nLabel = LIST_LEAST, 0, 0, 0
	local function Stand(f)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
		f:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -y)
		f:Rule(true)
		f:Show()
		y = y + f.tall + CELL.RULE
	end
	for _, section in ipairs(sections) do
		local def = section.def
		nLabel = nLabel + 1
		local l = Label(nLabel)
		need = math.max(need, DressLabel(l, section.id, def))
		Stand(l)
		local entry = { id = section.id, label = (def.title or ""), rows = {} }
		for _, row in ipairs(section.rows) do
			nRow = nRow + 1
			local r = Row(nRow)
			r.id = section.id
			need = math.max(need, DressRow(r, row, def))
			Stand(r)
			entry.rows[#entry.rows + 1] = row
		end
		laid[#laid + 1] = entry
	end
	for i = nRow + 1, #rowPool do rowPool[i]:Hide() rowPool[i].row = nil end
	for i = nLabel + 1, #labelPool do
		labelPool[i]:Hide()
		labelPool[i].id = nil
	end
	local foot = (dismissable > 1 or list.foot) and Foot()
	if dismissable > 1 then
		foot:Hot(false)
		need = math.max(need, foot:Set({ tab = false, said = "Dismiss all", saidColor = C.head }) or 0)
		Stand(foot)
	elseif foot then
		foot:Hide()
	end
	list.need = 2 * math.ceil(math.min(LIST_MOST, need) / 2)
	list:SetHeight(math.max(1, y - CELL.RULE))
	return true
end

-- Call it after the list changed: the plate may need another width, and the column has to make room.
local function Hung()
	Lay()
	Shy.Top.Apply()
end

local function Close()
	if not list or not list:IsShown() then return end
	list:Hide()
	opened = nil
	wipe(laid)
	for _, b in pairs(cells) do
		b.open = nil
		if not b.hot and not b.lit then b.light:SetAlpha(REST) end
	end
	Hung()
end

-- Fades the list in.
local function Watch(self, elapsed)
	self.shown = math.min(1, self.shown + elapsed / OPEN)
	self:SetAlpha(self.shown)
	if self.shown >= 1 then self:SetScript("OnUpdate", nil) end
end

-- Closes the list on a click outside the head, but not on a click in a menu.
local function Away(self)
	if not self:IsShown() then return end
	if UI.MenuOwner() ~= nil then return end
	if self:IsMouseOver() or strip:IsMouseOver() or medal:IsMouseOver() then return end
	Close()
end

local function Open(id)
	if not box or not notices[id] then return end
	if not list then
		list = CreateFrame("Frame", nil, box)
		list:SetHeight(1)
		list:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		list:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		list:SetScript("OnEvent", Shy.Clocked("notices: a press off the list", Away))
		list:Hide()
	end
	list:SetFrameLevel(strip:GetFrameLevel() + 20)
	if not Lines() then
		Close()
		return
	end
	opened = id
	for cid, b in pairs(cells) do
		b.open = cid == id or nil
		b.light:SetAlpha(b.open and HOT or REST)
	end
	for _, b in pairs(cells) do UI.TipHide(b, true) end
	if not list:IsShown() then
		list.shown = Quiet() and 1 or 0
		list:SetAlpha(list.shown)
		if list.shown < 1 then list:SetScript("OnUpdate", Watch) end
	end
	list:Show()
	Hung()
end

function Toggle(id)
	if list and list:IsShown() and opened == id then Close() else Open(id) end
end

-- Updates the list if it's open, and closes it when it's empty.
local function Refresh()
	if not list or not list:IsShown() then return end
	if Lines() then Hung() else Close() end
end

-- Passes clicks and hovers on the circle and the plate to the current voice.
local function Mouse(frame)
	frame:EnableMouse(true)
	HUD.Manage(box, frame, false)
	frame:SetScript("OnMouseUp", function(self, button)
		if HUD.WasDragged(box) then return end
		local def = speaking and voices[speaking]
		if not def then return end
		if button == "RightButton" and def.menu then
			-- If the voice added nothing, the title is removed again, and no menu opens.
			UI.ContextMenu(self, function(root)
				local title = Value(def.title, def)
				if type(title) == "string" and not issecretvalue(title) and title ~= "" then root:CreateTitle(title) end
				def.menu(root)
				if root:Count() == 0 then wipe(root.list) end
			end)
		elseif button == "LeftButton" and def.click then
			def.click(self)
		end
	end)
	frame:SetScript("OnEnter", function(self)
		local def = speaking and voices[speaking]
		if def and def.hover and not HUD.InHand() then def.hover(self) end
	end)
	frame:SetScript("OnLeave", function(self) UI.TipHide(self) end)
end

-- Whether any addon you can turn off is on. If none is, the head only shows while there's a notice, so the game looks
-- untouched.
local function Parts()
	for _, part in ipairs(Shy.Features()) do
		if part.on and part.loaded and not part.always then return true end
	end
	return false
end

-- Whether the head shows. With `headRest` off it stays away while all it has to say is your level and zone.
local function Wanted()
	if next(notices) ~= nil then return true end
	if not parts then return false end
	return Rests() or headline ~= nil or (speaking ~= nil and speaking ~= "level")
end

local function Build()
	if box then return end
	parts = Parts()
	box = HUD.Create({
		id = "shy.notices", title = "Notices",
		width = 200, height = CIRCLE,
		point = { "TOP", "TOP", 0, -4 }, group = "screen",
		host = true,
		shown = Wanted,
		extent = function() return span end,
		grip = false,
		-- foot, crown: from the box's top to the plate's bottom and top, where the drawer is attached. hangs: what goes first
		-- in the drawer.
		top = { order = 5, sample = Sample, wrap = true, head = true,
			foot = function() return box:GetHeight() - PLATE_Y - strip:GetHeight() end,
			crown = function() return PLATE_Y end,
			hangs = function() return list end },
	})
	-- Other pieces can dock under it anywhere between the plate and the bottom of the drawer.
	box.dockSlack = true
	-- strip clips its children, so the text appears as the plate gets wider. The plaque needs a separate frame (housing),
	-- or its shadow would be clipped too.
	strip = CreateFrame("Frame", nil, box)
	strip:SetPoint("TOP", 0, -PLATE_Y)
	strip:SetSize(1, TALL)
	strip:SetClipsChildren(true)
	housing = CreateFrame("Frame", nil, box)
	housing:SetAllPoints(strip)
	housing:SetFrameLevel(strip:GetFrameLevel() - 1)
	plaque = Plaque(housing, true)
	Shape(housing, plaque, 0, 0, true, TALL)
	-- The bar for a voice's `fill`, between the plaque and the text. The drain uses its frame level and the next one, so the
	-- text goes higher than that: on the same level the draw order would be random.
	strip.drain = Make.Drain(housing, true)
	Make.Fill(plaque, strip.drain)
	strip.drain:SetFrameLevel(housing:GetFrameLevel() + 1)
	strip.drain:Hide()
	strip:SetFrameLevel(housing:GetFrameLevel() + 4)
	strip.mask = Make.PlateMask(strip, true)
	strip.mask:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
	strip.light = strip:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(strip.light, MEDIA .. "HoverLight")
	strip.light:SetHeight(LIGHT)
	UI.LookLight(strip.light)
	strip.title = Words(strip, UI.TitleFont(TITLE))
	strip.under = Words(strip, UI.NameFont(UNDER))
	strip.right = Words(strip, UI.TitleFont(TITLE))
	strip.right:SetJustifyH("RIGHT")
	strip.right:Hide()
	strip.sep = strip:CreateTexture(nil, "ARTWORK")
	strip.sep:SetColorTexture(1, 1, 1, 1)
	strip.sep:SetWidth(1)
	UI.Tint(strip.sep, Theme.skin.metal, 0.35)
	if Shy.Chrome then
		Shy.Chrome.Bind(box, housing, "header", function(ch)
			local bg = ch and ch.headBg or 1
			if plaque and plaque.floor and UI.ScaleChrome then UI.ScaleChrome(plaque.floor, bg) end
			if strip and strip.light and UI.ScaleChrome then UI.ScaleChrome(strip.light, bg) end
		end)
	end
	Mouse(strip)
	medal = Medal()
	medal:SetPoint("CENTER", strip, "LEFT", 0, 0)
	span = CreateFrame("Frame", nil, box)
	span:SetPoint("TOPLEFT", medal, "TOPLEFT")
	span:SetPoint("BOTTOMLEFT", medal, "BOTTOMLEFT")
	span:SetPoint("RIGHT", strip, "RIGHT")
	medal:SetFrameLevel(strip:GetFrameLevel() + 6)
	Mouse(medal)
	beat.driver = Shy.Driver(strip, "notices: the head's frame", Run)
	-- The timer may still be set to the slower pace for standing still.
	Shy:On("SHY_MOVING", function(moving)
		if moving and Polled() then beat.driver:Wake() end
	end)
	local snapping = false
	local function Again()
		if snapping then return end
		snapping = true
		Snap()
		snapping = false
	end
	hooksecurefunc(box, "SetPoint", Shy.Clocked("notices: the head moved", Again))
	local laidAt
	hooksecurefunc(box, "SetScale", function(_, scale)
		if scale == laidAt then return end
		laidAt = scale
		Lay()
	end)
	box:SetScript("OnShow", Snap)
	box:HookScript("OnHide", Close)
	-- Hides the tooltip when you start dragging the head.
	Shy:On("SHY_HUD_MOVING", function(moving)
		if moving == box then UI.TipHide(nil, true) end
	end)
	local events = CreateFrame("Frame")
	-- Not PLAYER_LEVEL_UP, because UnitLevel still returns the old level then.
	for _, event in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_LEVEL_CHANGED", "PLAYER_XP_UPDATE",
		"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_LEVEL_CHANGED" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_ENTERING_WORLD" then Level() end
		-- XP only changes the arc, which Level has just updated.
		if event == "PLAYER_XP_UPDATE" then return end
		Lay()
	end)
	Shy:On("SHY_HUD_LAYOUT", function()
		Close()
		Show()
	end)
	-- After a theme change. Shy.Top updates the plaque.
	local function Redress()
		medal:Arc()
		local was = speaking
		Speak()
		if speaking == was then
			local def = speaking and voices[speaking]
			if def then Fill(medal, speaking, def) end
			Lay()
		end
		Refresh()
	end
	Shy:On("SHY_THEME", function()
		if not Shy.WhenSeen(box, "theme", Redress) then Redress() end
	end)
	Shy:On("SHY_TOP_WIDTH", function() Lay() end)
	Shy:On("SHY_TOP_HUNG", function() Lay() end)     -- something went into the drawer, or it's empty now
	Shy:On("SHY_TOP_TURNED", function() Lay() end)   -- the column was turned upside down, or back
	Shy:On("SHY_FONT", function()
		if medal.level:IsShown() then Theme.Centre(medal.level, medal.inside) end
		Lay()
	end)
	Level()
	N.Voice("level", LEVEL)
	Show()
	Shy.Top.Apply()
	Shy:Fire("SHY_HEAD")
end

function N.Post(id, def)
	local old = notices[id]
	local copy = {}
	for k, v in pairs(def) do copy[k] = v end
	-- The copy has no `leaving`, so a notice that was sliding out comes back.
	if copy.hold then copy.untilAt = GetTime() + copy.hold end
	notices[id] = copy
	Sort()
	Show()
	-- Flash if it's new or its count went up, but not in combat.
	local cell = cells[id]
	local more = old and type(def.count) == "number" and type(old.count) == "number" and def.count > old.count
	if cell and (not old or more) and not Quiet() then cell.lit = GetTime() end
	beat.Stir()
	Refresh()
	Shy:Fire("SHY_NOTICES", #order)
end

function N.Clear(id)
	if not notices[id] then return end
	notices[id] = nil
	Sort()
	local cell = cells[id]
	if cell then UI.TipHide(cell, true) end
	Show()
	Refresh()
	Shy:Fire("SHY_NOTICES", #order)
end

-- If `dismiss` posts a new notice with the same id, that one stays.
function N.Dismiss(id)
	local def = notices[id]
	if not def or def.dismiss == false then return end
	if type(def.dismiss) == "function" then def.dismiss() end
	if notices[id] ~= def then return end
	N.Clear(id)
	if def.gone then def.gone() end
end

function N.DismissAll()
	local ids = {}
	for i, id in ipairs(order) do ids[i] = id end
	for _, id in ipairs(ids) do N.Dismiss(id) end
end

function N.Get(id)
	return notices[id]
end

function N.List()
	return order
end

N.Open, N.Close = Open, Close

-- Call it after changing `headRest`.
function N.Rest()
	if box then Show() end
end

function N.Voice(id, def)
	if def then
		if def.hold then def.untilAt = not def.seen and GetTime() + def.hold or nil end
		voices[id] = def
	else
		voices[id] = nil
	end
	if not medal then return end
	beat.Stir()
	-- An update of the current voice doesn't fade in.
	if id == speaking and def then
		Fill(medal, id, def)
		Lay()
		Begin()
		return
	end
	Speak()
end

function N.Said(id)
	if not medal or id ~= speaking then return end
	beat.due = 0
	beat.Stir()
end

function N.Share(id, share)
	local def = voices[id]
	if not def then return end
	def.share = share
	if medal and id == speaking and def.fill then strip.drain:Share(share or 1) end
end

function N.Speaking()
	return speaking
end

-- Works before the head exists. The 4 is for text the game cuts although it measures as fitting.
local ruler
function N.Fits(under)
	if type(under) ~= "string" or issecretvalue(under) then return true end
	if not ruler then
		ruler = Words(UIParent, UI.NameFont(UNDER))
		ruler:Hide()
	end
	ruler:SetText(under)
	local w = Width(ruler, 0)
	return w <= WIDEST - 4
end

function N.Plate()
	return strip
end

-- Call it every frame to fade it: only the alpha is set if the text is the same.
function N.Headline(def)
	if not def then
		if not headline then return end
		headline = nil
		strip.title:SetAlpha(1)
		strip.under:SetAlpha(1)
		if not Rests() then HUD.Update(box) end
		if list and list:IsShown() then Hung() else Lay() end
		return
	end
	local was = headline
	if not (was and Same(was.name, def.name) and Same(was.land, def.land) and Same(was.area, def.area) and was.color == def.color) then
		headline = { name = def.name, land = def.land, area = def.area, color = def.color }
		if box and not was and not Rests() then HUD.Update(box) end
		if list and list:IsShown() then Hung() else Lay() end
	end
	if strip then
		strip.title:SetAlpha(def.alpha or 1)
		strip.under:SetAlpha((def.alpha or 1) * (def.side or 1))
	end
end

function N.Headlined()
	return headline
end

function N.IsOpen()
	return list ~= nil and list:IsShown()
end

function N.Shown()
	return laid
end

-- Errors
--
-- Unread errors are an alarm at the plate's end. A new one is also a voice for a few seconds.
local told = 0   -- how many unread errors there were last time
-- An error's first line, without the path in front of the file's name.
local function Gist(entry)
	local first = (entry.message or ""):match("^[^\n]*") or ""
	local file, line, rest = first:match("([%w_%-%.]+%.lua):(%d+):%s*(.*)")
	if file then return file .. ":" .. line .. "  " .. rest end
	return first
end

-- The notice, and in `voice` the voice. Errors changes their text.
local BUGS = {
	order = 90, icon = BUG_ART, color = C.bad, fill = CRIMSON,
	says = "Click opens the errors. Right-click to copy or clear them.",
	note = function()
		local times = 0
		for _, entry in ipairs(Shy.Errors.List()) do times = times + entry.count end
		return times == 1 and "Once" or (times .. " times in all")
	end,
	click = function() Shy.Errors.Open() end,
	-- Marks them read. They stay in the list of errors.
	dismiss = function()
		local E = Shy.Errors
		for _, entry in ipairs(E.List()) do
			if entry.fresh and entry.key then E.Read(entry.key) end
		end
	end,
	dismissText = "Mark them read",
	menu = function(root)
		local E = Shy.Errors
		root:CreateButton("Open the errors", function() E.Open() end):SetPrimary()
		if E.CopyAll then root:CreateButton("Copy the report", function() E.CopyAll() end) end
		local clear = root:CreateButton("Clear the errors", function() E.Clear() end)
		clear:SetDanger()
		clear:SetConfirm("Clear them?")
		root:CreateCheckbox("Game's error window", function() return E.Popup() end, function() E.SetPopup(not E.Popup()) end)
	end,
	voice = { priority = 20, hold = 3, glyph = BUG, color = CRIMSON, click = function() Shy.Errors.Open() end },
}

-- The last error. If two happened at the same time, the later one in the list.
local function Newest(list)
	local newest, at = nil, -1
	for _, entry in ipairs(list) do
		local last = entry.last or 0
		if last >= at then newest, at = entry, last end
	end
	return newest
end

local function Errors()
	local E = Shy.Errors
	if not E or Shy.Bare() then return end   -- before setup there's no head, only /shy errors
	local fresh = E.Fresh()
	if fresh == 0 then
		told = 0
		N.Clear("errors")
		return
	end
	local up = notices.errors
	if up and up.count == fresh and told == fresh then return end
	BUGS.count = fresh
	BUGS.title = fresh == 1 and "A new error" or (fresh .. " new errors")
	N.Post("errors", BUGS)
	if fresh > told and not Quiet() then
		local newest, voice = Newest(E.List()), BUGS.voice
		voice.count = tostring(fresh)
		voice.title = newest and Gist(newest) or "A new error"
		voice.under = newest and newest.addon and Caps(newest.addon) or ""
		N.Voice("error", voice)
	end
	told = fresh
end

Shy:On("SHY_ERRORS", Errors)
local function Recount()
	if not box then return end
	local now = Parts()
	if now == parts then return end
	parts = now
	Show()
end
Shy:On("SHY_JOINED", Recount)
Shy:On("SHY_SLEPT", Recount)
Shy.OnStarted(function()
	Build()
	Errors()
end)
