-- Shy.Notices: the head of the column at the top's middle. One row: a steel circle at the left end of a
-- plate. The circle is the head's voice (your level by default, a guide's arrow while it points, and for a
-- moment whatever just happened); the plate says what that is; the notices live at the plate's right end,
-- the errors' alarm running into its point. It fits what it says: the plate glides wider or narrower and
-- its words stand on the same baselines whatever is written.
--
--   Shy.Notices.Post(id, {
--       order = 10,                         -- lower stands further left
--       icon = "Interface\\...\\Glyph",     -- white art, tinted with `color`
--       glyph = "note",                     -- or one of Shy.Hover.GLYPHS in its place
--       color = Shy.UI.colors.bad,          -- a palette table, { r, g, b } or a function
--       fill = { r, g, b },                 -- optional: an alarm. Its sign stands in a ring and its stretch of
--                                           -- the plate is the hatch in this color, running into its point
--       count = 3,                          -- or text = "Full": what stands after the sign
--       title = "Errors",                   -- the hover's head, and its heading in the list
--       says = "Click opens ...",           -- the hover's line: what a click and a right-click do (or a function)
--       note = "12 in all",                 -- optional: the hover's note (or a function)
--       sections = { { rows = { ... } } },  -- optional: Shy.Hover's sections under the line (or a function)
--       rows = { ... },                     -- optional: what it is about, one row each (or a function), under its
--                                           -- heading in the list
--       click = function(button) end,       -- left click; without one a click opens the list (see "The list")
--       menu = function(root) end,          -- right click: entries written as UI.ContextMenu's, Dismiss after them
--       dismiss = function() end,           -- optional: what dismissing it does (marks it read); it goes either way.
--                                           -- false: it can't be dismissed (it says so itself)
--       dismissText = "Mark all read",      -- optional: the words for that, "Dismiss" without
--       hold = 12,                          -- optional: it stands this many seconds after it was last posted, then
--                                           -- slides up out of the plate and is cleared (the mouse on the head, or
--                                           -- its list open, keeps it meanwhile); without it, it stays until cleared
--       gone = function() end,              -- optional: it left without its owner clearing it (time up, or
--                                           -- dismissed): its owner forgets what it counted
--   })                                      -- posted again, it replaces the notice; a higher count lights it once
--   Shy.Notices.Clear(id)                   -- its owner takes it down
--   Shy.Notices.Dismiss(id)                 -- the player does: its `dismiss`, then it goes
--   Shy.Notices.DismissAll()                -- every one that can be
--   Shy.Notices.Get(id)                     -- the notice as posted, or nil
--   Shy.Notices.List()                      -- ids, in the order they stand
--   Shy.Notices.Open(id) / Close() / IsOpen()   -- the list
--   Shy.Notices.Shown()                     -- the list as laid: { { id, label = text, rows = { row, ... } }, ... }
--
--   Shy.Notices.Voice(id, {                 -- the circle and the plate's words, while this is the voice up
--       priority = 10,                      -- the highest speaks (your level, the head's own, is 0)
--       hold = 3,                           -- optional: it speaks this many seconds, then goes by itself
--       seat = function(frame, over) end,   -- optional: draws its own in the circle, on a frame of the
--                                           -- circle's size made for it once (shown only while it speaks);
--                                           -- over: one of the same size above the ring and the level's arc,
--                                           -- for a mark that stands on the rim
--       icon = file, glyph = name | file,   -- or a picture (round) or a sign in the circle, in the arrow's
--                                           -- make: ring, weave, the light in its middle and the sign in the
--                                           -- voice's color's light. A head sign (Shy.Top.Make.SIGNS: news, go,
--                                           -- talk, full, level, alert, bug) fills the face; a hover glyph's
--                                           -- name or a file drawn for 24 units stands at that size
--       lamp = color,                       -- optional: the circle in this color's light instead
--       fill = color, share = 0.6,          -- optional: the plate is this color's weave, drained to `share`;
--                                           -- a bar, as long as its own words, never a line's said before it
--       pulse = true,                       -- optional: the circle's glow and the plate's light beat
--       color = { r, g, b },                -- the sign's, its glow's and the plate's light
--       count = "2",                        -- optional: small under the sign
--       arc = true,                         -- your level's progress round the circle while it speaks
--       title = "...", titleColor = color,  -- the plate's words (a function returning text is read four times a
--       under = "...", underColor = color,  -- second while you move, twice while you stand)
--       told = true,                        -- optional: its functions are read only when its owner says they
--                                           -- changed (Shy.Notices.Said), never on a timer
--       right = "38s",                      -- optional: at the end of the title's line, in its make (a time left)
--       busy = true,                        -- optional (or a function, read as the words are): what it says is still being
--                                           -- worked out. A comet of its light runs round the circle's ring, a glow
--                                           -- breathes behind it, and what is in the circle and the line under the
--                                           -- title go quiet, as a guess. Once done, the whole ring flares and all
--                                           -- comes back. Done within a moment, nothing shows. A line in place of
--                                           -- true ("Finding the path"): the voice's `under` says what is worked
--                                           -- out, and that line stays clear
--       click = function(button) end,       -- optional: a click on the circle or the plate
--       menu = function(root) end,          -- optional: its right click
--       hover = function(owner) end,        -- optional: its hover
--   })                                      -- posted again it is updated in place; nil puts it away
--   Shy.Notices.Share(id, share)            -- a voice's weave at another share, its words as they stand: nothing
--                                           -- is laid again (for what counts many times a second)
--   Shy.Notices.Said(id)                    -- a voice's functions say something else now: read at the next frame
--   Shy.Notices.Speaking()                  -- the id of the voice up now
--   Shy.Notices.Plate()                     -- the head's plate (a frame), for what floats beside it
--   Shy.Notices.Fits(under)                 -- whether a line, as a voice's `under`, fits the plate's words
--                                           -- whole (past WIDEST the game cuts it short)
--   Shy.Notices.Headline(def)               -- { name, land, area, color, alpha, side }: a zone's name takes
--                                           -- the plate's words for a while (larger); nil gives them back
--
--   A row: { icon = file, glyph = name, tint = color (a glyph's), text, color (its words; an item's
--   quality), quality, right = "x2", rightColor, indent = 1, link = hyperlink, spell = spellID,
--   click = function(row) end }.
--   Hovered, a row with a link or a spell shows the game's own tooltip for it (the item's or spell's card);
--   Shift-click puts it in the chat line; right-click is its notice's menu; a click runs its `click`,
--   the list closing first.
--
-- Bus: SHY_NOTICES (how many) when a notice is posted or cleared; SHY_HEAD once the head is made (what
-- floats beside it, Shy.Top.Graveyard, is seated then).
--
-- The look is the column's own (Shy.Top.Make): the plaque on its soft shadow at the hovers' strength,
-- pointed at its right end and begun under the circle; a light along its top; the steel ring; the weave.
-- The box is as wide as the plate and the circle's half either side, so the plate stands on the axis and the
-- circle hangs off its left end. Every measure is a whole number of screen pixels at the box's size. In a
-- fight nothing glides or fades: the head is put as it should be at once.
--
-- The list: a click on a notice with no click of its own opens every notice in the head's drawer (Shy.Top), cells
-- of its tray as the game's messages are. Each stands under a heading in its color, a × at its end that dismisses
-- it; with two or more a last cell dismisses them all. A heading's click is its notice's, its right-click the menu.
-- The list stays until a click on that notice again or anywhere off the head, or until nothing is left in it.
-- Every notice can be dismissed: from its menu or its ×. None waits on its time running out.

local Shy = Shy
local HUD, UI, B, Theme = Shy.HUD, Shy.UI, Shy.Brand, Shy.Theme
local C = UI.colors
local MEDIA = Shy.MEDIA

local N = {}
Shy.Notices = N

-- The head
local CIRCLE = 46           -- the circle across: the box's height
local FACE = 56             -- Dial's art, drawn 46 across in a 56 canvas
local TALL = 40             -- the plate, centred on the circle: room round its two lines inside any look's line
local PLATE_Y = (CIRCLE - TALL) / 2
local R = CIRCLE / 2
local INSET = 6             -- from the circle's edge to the words
local LIFT = 1              -- the words' block over the plate's middle: its line's shadow falls under it
local LIGHT = 12            -- the light along the plate's top
local END = 12              -- from the last words or sign to the plate's end
local TITLE, UNDER, BIG = UI.TYPE.title, UI.TYPE.small, UI.TYPE.figure
local SMALL, LEADING = UI.TYPE.body, 1.2  -- the words of a long line with nothing under them: their size, and a line's step as a share of it
local WIDEST = 300          -- the most room the plate's words take; longer are cut short
local LEAST = 120           -- the plate's words never narrower
-- Baselines. The game makes a line as tall as its size and puts the baseline at the face's ascender share of it;
-- capitals stand their own share of the size over it (Theme.FontLine, from the face each line is set in: LineOf).
-- The two lines are a block centred on the plate.
local BETWEEN = 5           -- from the title's baseline to the top of the line under it
local BESIDE = 12           -- from the title to what stands at the end of its line, at the least
-- Notices at the right end
local GLYPH, SPACE, FONT = 12, 4, UI.TYPE.body
local GAP = 14              -- between two notices
local SEP = 9               -- from the words to the hairline before the notices, and from it on
local RING, RING_FACE = 24, 29
-- The arc: SpinnerTrack (128 texels) at its own two texels a unit; its ring, 0.727 of it across, then lies
-- on the circle's steel ring, which lights along the share of your level done.
local ARC = 64
-- A sign in the circle is in the arrow's make, whatever it says (a word of news, an error, breath running
-- out), so the circle reads the same from one voice to the next: the head's own signs fill its face
-- (Shy.Top.Make.Sign: HeadSigns, drawn for 44 units), anything else stands at SIGN (Hover's large glyphs are
-- drawn for it). The light in its middle is the arrow's: BEAM of the circle across, at BEAM_ALPHA; a count
-- under an emblem stands on the ring, COUNT_AT right of and under the middle.
local SIGN = Shy.Top.Make.SIGN
local BEAM, BEAM_ALPHA = 0.8, 0.35
local COUNT_AT = 15
-- A picture in the circle fills its face (41 across, inside the ring's dark line), an icon's square frame
-- cut away on each side so its art fills the round.
local PICTURE, ZOOM = 40, 0.08
-- Motion
local GLIDE, FADE, SPEAK = 0.18, 0.15, 0.15
local FLARE = 0.7           -- seconds a new notice's light takes, up and down
local PULSE, SWELL = 1.1, 0.4   -- a beating voice: seconds a beat, and the share of it its swell takes
local REST, HOT = 0.7, 1    -- a light's alpha at rest and under the mouse
local EVERY, RESTING = 0.25, 0.5   -- seconds between readings of a voice's words while you move, and while you stand
-- A voice's `busy` in the circle: the spinner's comet at the arc's size, so it runs on the steel ring. Seconds
-- before it shows, to come and go, a turn, a breath of the glow behind it, and the flare once done; what is in the
-- circle and the line under the title meanwhile (their alpha). state: nil, "wait", "spin" or "flare"; at: when it
-- came to that; k: how far in it stands (0 to 1), as last put.
local BUSY = { wait = 0.3, fade = 0.3, turn = 1.4, breath = 2.2, flare = 0.7, inside = 0.55, guess = 0.5, at = 0, k = 0, lit = 0 }
-- A notice whose time is up: seconds its slide up out of the plate takes, how far it rises (the plate cuts it off
-- at its top), and how much longer the mouse on the head keeps it.
local LEAVE, RISE, GRACE = 0.3, 14, 2
local BUG = "bug"                               -- the errors' sign in the circle (a head sign)
local BUG_ART = MEDIA .. "GlyphBug"            -- ... and as a notice
local CRIMSON = Theme.COMBO[#Theme.COMBO]
local WHITE = { 1, 1, 1 }
-- The list: the least and the most its rows' words are given; seconds it takes to come up; a heading's ×, and the
-- cross drawn in it
local LIST_LEAST, LIST_MOST = 200, 300
local OPEN = 0.12
local CROSS, CROSS_GLYPH = 16, 8

local notices, order = {}, {}
local parts = false          -- a part of the family is on (Parts): the head stands
local box, housing, plaque, strip, medal
local cells = {}             -- id -> its button
local voices = {}            -- id -> def
local speaking               -- the id of the voice up now
local glide = { from = 0, to = 0, at = 0, w = 0 }   -- the plate's width, gliding (see "The plate")
-- The head's frames (Tick), run by a driver while something of it moves. due: when it next reads what it says;
-- still: nothing of it moves (no glide, fade, comet, beat or light), so the driver rests until a time runs out or a
-- voice's words are read again (wakeAt, one timer for the soonest).
local beat = { due = 0, still = false, wakeAt = math.huge, items = {}, wide = {} }
local headline               -- { name, land, area, color } while a zone's name has the plate's words
local list, opened
local laid = {}

local function Quiet() return InCombatLockdown() end

-- Something of the head is set moving, or a time changed: its frames run again.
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

-- Screen pixels per box unit, and a measure put on whole pixels (one at least: UI.Px).
local function PerPixel()
	local _, high = GetPhysicalScreenSize()
	return high / UIParent:GetHeight() * (box and box:GetScale() or 1)
end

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

-- Where a string's words stand on their line, by the face it is set in now: base, cap (Theme.FontLine).
local function LineOf(fs, size)
	local file = fs:GetFont()
	if issecretvalue(file) or type(file) ~= "string" then return Theme.FontLine(size) end
	return Theme.FontLine(size, file)
end

-- A width the string needs, or `none` where the game keeps it secret.
local function Width(fs, none)
	local w = fs:GetStringWidth()
	if w == nil or issecretvalue(w) then return none end
	return w
end

-- The same words with every digit a 0 (pictures and atlases in them kept as they are), so a number that
-- changes as you walk ("56.6, 67.3") measures the same each time.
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

-- How wide the plate's words stand: measured with their digits as 0s, given FIT, then up to a whole STEP,
-- so the plate (and every row of the column laid at its width) stays put while a number in it counts.
-- FIT: the game cuts a line short with an ellipsis when its box is no wider than its own measure (the
-- shadow and the pixel grid take a little), so a line is always given this much past it.
local STEP, FIT = 8, 4
local function Steady(fs, none)
	local text = fs:GetText()
	if text == nil or issecretvalue(text) then return Width(fs, none) end
	fs.ruler = fs.ruler or fs:GetParent():CreateFontString(nil, "BACKGROUND")
	local ruler = fs.ruler
	ruler:Hide()
	local object = fs:GetFontObject()
	ruler:SetFontObject(object)
	-- (A look that letters our words its own way sets their face, not their font object: measure in that face. A
	-- family's face is only one of its alphabets', maybe a narrower one: the family itself measures right.)
	local file, height, flags = fs:GetFont()
	local ownFile, ownHeight, ownFlags
	if type(object) == "table" and object.GetFont then ownFile, ownHeight, ownFlags = object:GetFont() end
	if file and not (file == ownFile and height == ownHeight and (flags or "") == (ownFlags or "")) then
		ruler:SetFont(file, height, flags or "")
	end
	ruler:SetText(Zeroed(text))
	local w = Width(ruler, none)
	-- (Never narrower than the words as they stand now.)
	if w then w = math.max(w, Width(fs, 0)) end
	return w and math.ceil((w + FIT) / STEP) * STEP or w
end

-- Words that can't be compared (the game keeps them secret) are taken as new.
local function Same(a, b)
	if issecretvalue(a) or issecretvalue(b) then return false end
	return a == b
end

-- Whether two lines are the same but for their digits (Zeroed alike), told with no string made: as long, every
-- byte the same or a digit in both, a picture's code the same whole. (A field: the main chunk keeps its locals few.)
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
			-- "|T" or "|A" opens a picture's code, "|t" or "|a" closes it.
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

-- Puts a line of `size` so its baseline is `base` under the plate's top, starting `x` in from its left.
local function Seat(fs, size, share, x, base)
	fs:SetHeight(size)
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", strip, "TOPLEFT", x, -(base - size * share))
end

-- The notices at the plate's right end

local Toggle

-- A notice's right-click: its title, its owner's entries, then the way to dismiss it, apart and last. The menu
-- hangs from what was clicked: the notice on the plate, or its heading or a row in the list.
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

-- One notice's button: a sign (in a ring for an alarm), a count; its stretch of the light and of the hatch.
local function Cell(id)
	local b = CreateFrame("Button", nil, strip)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.light = strip:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.light, MEDIA .. "HoverLight")
	b.light:SetHeight(LIGHT)
	b.light:SetAlpha(REST)
	UI.LookLight(b.light)   -- (put away in a look that lights nothing of ours: the game's own)
	-- (Over the plate's own textures, its weave among them: its ring, sign and count stand on the weave.)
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
		-- (The list says it all while it is open; nothing pops up while the column is in hand.)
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

-- How wide a notice stands: its sign (or ring) and the words after it.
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
	-- (An alarm's count stands on its weave: white, as the alert's words are.)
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

-- The circle's own pieces: the steel ring, the level's arc, and what a voice puts in it.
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
	-- The level's arc: the spinner's faint ring as its track, and a paused swipe of it lit to the share done.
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
	-- What a voice puts in it: everything over the face, faded in together as a voice begins.
	m.inside = CreateFrame("Frame", nil, m)
	m.inside:SetAllPoints()
	m.inside:SetFrameLevel(m.arc:GetFrameLevel() + 2)
	-- (Its letters on the circle's middle: seated by Theme.Centre whenever they or what they wear change.)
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
	-- Under a sign, the arrow's make: the bars' weave as a disc of the face's size (PICTURE) on the dark face,
	-- and a soft light in its middle.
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
	-- The look's border round the circle, over whatever a voice seats in it (a seat draws its own rim).
	m.rim = CreateFrame("Frame", nil, m)
	m.rim:SetAllPoints()
	m.rim:SetFrameLevel(m.inside:GetFrameLevel() + 2)
	m.look = UI.LookRing(m.face, CIRCLE, m.rim)
	-- The level's arc runs along the circle's rim: over the look's ring where the look has one, so it still reads.
	local arcLevel = m.arc:GetFrameLevel()
	function m:Arc()
		self.arc:SetFrameLevel(UI.LookRingArt(Theme.Look(), CIRCLE) and self.rim:GetFrameLevel() + 1 or arcLevel)
	end
	m:Arc()
	-- Over the rim and the arc both: what a seat stands on the ring (its `over`), faded in with the inside.
	m.over = CreateFrame("Frame", nil, m)
	m.over:SetAllPoints()
	m.over:SetFrameLevel(m.rim:GetFrameLevel() + 2)
	m.overs = {}
	-- A voice's busy (BUSY): a comet on the ring, over the look's rim as the arc is; the ring lit whole for the
	-- flare; a glow behind the circle.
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
	-- (Both started together, of one length: the spark stays on the head.)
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

-- Your level's progress round the circle: a paused swipe lit to the share done (none at the top level).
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
	-- (A swipe over a thousand seconds, the share of them gone, held there.)
	m.arc:SetCooldown(GetTime() - share * 1000, 1000)
	m.arc:Pause()
end

-- The voices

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

-- What the circle holds for this voice.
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
	-- The plate's weave: a voice's fill, drained to its share.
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
		-- Every sign in the arrow's make: the ring, the weave and the light in its middle in the voice's
		-- color's light (or the `lamp` it names), the sign in it too. One make for news, an error, an alarm.
		local light = Make.Light(def.lamp or def.color or Theme.Accent)
		local size = Make.Sign(m.sign, def.glyph)
		m.sign:SetSize(size, size)
		m.sign:ClearAllPoints()
		m.sign:SetPoint("CENTER", 0, (def.count and size == SIGN) and 6 or 0)
		UI.Tint(m.sign, light)
		m.sign:Show()
		UI.Tint(m.face, light)
		-- (A meaning's color is the rim's to carry: the look's ring stands down for it.)
		local meant = def.lamp or def.color
		m.look:Plain(meant == nil or meant == Theme.Accent or meant == C.hot)
		Shy.Skin.WeaveTint(m.weave, light)
		m.weave:Show()
		UI.Tint(m.beam, light, BEAM_ALPHA)
		m.beam:Show()
		-- (An emblem fills the face: the count stands on the ring at its lower right.)
		if size ~= SIGN then
			Theme.Centre(m.count, m.inside, COUNT_AT, -COUNT_AT)
		end
	end
	UI.Tint(m.glow, def.color or Theme.Accent)
	m.glow:SetAlpha(def.icon and 0.45 or 0)
	Arc(def.arc == true)
end

-- The voice up now takes the circle and, unless a headline has them, the plate's words.
local function Speak(force)
	if not medal then return end
	local id = Current()
	local def = id and voices[id]
	if id ~= speaking or force then
		-- (Another voice: nothing of the last one's busy stays.)
		if id ~= speaking then
			BUSY.state = nil
			BUSY.Put(0, 0, GetTime())
		end
		speaking = id
		beat.Stir()
		if def then Fill(medal, id, def) end
		medal.inside.at = Quiet() and nil or GetTime()
		medal.inside:SetAlpha(Quiet() and 1 or 0)
		medal.over:SetAlpha(Quiet() and 1 or 0)
		if Lay then Lay() end
	end
end

-- The plate's words now: a headline's, else the voice's (and what stands at the end of its title's line).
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

-- The plate's words and notices laid out, the box sized to them: the plate as wide as its words (never
-- under LEAST, never over WIDEST for the words) and its notices, on whole pixels, an even count of them so
-- its middle is on one. Everything in the plate is set from its left end (the words) or its right end (the
-- notices and the alarm), so it stands still while the width glides, and a plate laid wider than its own
-- words need (the column's width, cells in its drawer) keeps its notices together at its end.

local function Ease(u) return 1 - (1 - u) ^ 3 end

local function Settle()
	glide.w, glide.from = glide.to, glide.to
	strip:SetWidth(glide.w)
end

-- Laid at the width it already has or is gliding to: the glide is not restarted, so the frame stays at rest.
local function Aim(width)
	if width == glide.to then
		if glide.w ~= width and (Quiet() or not box:IsShown()) then Settle() end
		return
	end
	glide.from, glide.to, glide.at = glide.w, width, GetTime()
	beat.Stir()
	if Quiet() or not box:IsShown() or glide.w <= 1 then Settle() end
end

-- The box sits where the column puts it, which is seldom on a pixel: the plate is set off a fraction so
-- its top and its middle are.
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
	-- (A look that letters our words its own way, the game's: its face, a name in its gold and the line in white,
	-- where the words say nothing by their color.)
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
	-- What stands at the end of the title's line (a time left): in the title's make and ink, the title given
	-- the room before it.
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
	-- Words too long for the plate with nothing under them (an error, a server's line) step down a size
	-- and, if still too long, stand on two lines: the game would cut them short with an ellipsis.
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
	-- (What a line under a one-line title, said anew, is measured against: Under.)
	beat.titleWide, beat.words, beat.ppu = under ~= "" and not big and titleWide or nil, words, ppu
	-- (Cut short past WIDEST: the game ends a line too long with an ellipsis.)
	strip.title:SetWidth(words - taken)
	strip.under:SetWidth(words)
	-- The two lines as a block centred on the plate, each on its baseline.
	local x = Px(R + INSET, ppu)
	local titleShare, titleCap = LineOf(strip.title, size)
	local underShare, underCap = LineOf(strip.under, UNDER)
	local titleCaps, underCaps = titleCap * size + (lines - 1) * size * LEADING, (under ~= "") and underCap * UNDER or 0
	local block = titleCaps + (under ~= "" and BETWEEN + underCaps or 0)
	local base = math.floor(((TALL - block) / 2 - LIFT + titleCap * size) * ppu + 0.5) / ppu
	-- (An outlined title's letters begin its lead in from its left: set that much to the left, they begin where the
	-- plain line under them does.)
	Seat(strip.title, size, titleShare, x - Theme.Lead(strip.title), base)
	if lines > 1 then strip.title:SetHeight(size * LEADING * lines + 2) end
	-- (On the title's baseline, ending where the words do: it stands still as it counts and as the plate glides.)
	if beside then
		strip.right:SetHeight(size)
		strip.right:ClearAllPoints()
		strip.right:SetPoint("TOPRIGHT", strip, "TOPLEFT", x + words, -(base - size * titleShare))
	end
	Seat(strip.under, UNDER, underShare, x, math.floor((base + BETWEEN + underCaps) * ppu + 0.5) / ppu)
	strip.under:SetShown(under ~= "")
	-- The plate's frame on each side in the look worn (Top.Make.FillIn): what lies over the plate stands inside it,
	-- its end keeps END's room from the frame's inner face and its lights hang from that face, as they do from the
	-- forged make's hairline.
	local _, it, ir, ib = Make.FillIn(plaque)
	it, ir, ib = Px(it, ppu), Px(ir, ppu), Px(ib, ppu)
	local hair = Px(UI.LookArt.FILL_IN, ppu)
	local endIn, lit = Px(END, ppu) - hair + ir, -math.max(0, it - hair)
	strip.light:ClearAllPoints()
	strip.light:SetPoint("TOPLEFT", strip, "TOPLEFT", Px(R, ppu), lit)
	strip.light:SetPoint("TOPRIGHT", strip, "TOPLEFT", x + words + Px(6, ppu), lit)
	UI.Tint(strip.light, light or Theme.Accent, 0.85)
	-- The notices at the plate's right end, a hairline before them; the alarm last, at its end.
	local gap, sep = Px(GAP, ppu), Px(SEP, ppu)
	local at = x + words
	-- (Filled in place each time: nothing made.)
	local items, wide, alarm = beat.items, beat.wide, nil
	for i = #items, 1, -1 do items[i] = nil end
	for _, id in ipairs(order) do
		if notices[id].fill and not alarm then alarm = id else items[#items + 1] = id end
	end
	-- The notices stand at the plate's right end (before the alarm), set from that end as the alarm is: however wide
	-- the plate is laid (the column's width, what hangs in its drawer), they keep together there, the words at its
	-- left and the plate's own room between. How wide each stands is measured first; then each is put `off` in from
	-- the plate's right end, the last nearest it.
	local high = Px(TALL, ppu)
	strip.mask:SetHeight(high)   -- (the weave's mask as tall as the plate: the frame alone says where it ends)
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
	-- (From the plate's right end to the last notice's: the end's room; with an alarm, which is the plate's end
	-- itself, its stretch and the room before it.)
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
		b.off = off   -- (where it stands, for its slide up as it leaves)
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
		-- The weave from behind the ring to the plate's end: the plate's end cap, flush inside the plate's own frame
		-- as every fill of a plaque is (the frame stands round it whole, in every look), its light along its top
		-- inside the frame too.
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
	-- As wide as the column's widest plate (Shy.Top.Width), so every plate under it ends where it does; an
	-- even count of pixels, so the middle of the plate is on a pixel too. A voice with a weave (breath running
	-- out) is a bar, and a bar is as long as its own words: it takes neither a long line's width said just
	-- before it nor the column's, and asks the column for none, so it reads as a meter and not as a plate
	-- left over, never the length of the note said before it.
	-- With cells hanging in its drawer it is as wide as they need all the same: the drawer is the plate's.
	local voice = speaking and voices[speaking]
	local bar = voice ~= nil and voice.fill ~= nil and not headline and not Shy.Top.Hanging()
	local hung = list ~= nil and list:IsShown()
	-- (The drawer's bay is asked only with the list in it: asking dresses the drawer for the look.)
	local left, right, lip
	if hung then
		left, right, lip = Shy.Top.Bay()
		width = math.max(width, list.need + left + right)
	end
	Shy.Top.Want(box, bar and 0 or width)
	local own = width
	if not bar then width = math.max(width, Shy.Top.Width()) end
	width = math.ceil(width * ppu / 2) * 2 / ppu
	-- A voice with a weave (breath running out): what stands at the end of its line (the time left) hangs from the
	-- bar's right end, right-aligned, so it rides the end as the plate glides wider or narrower (the drawer under it)
	-- and a count growing shorter keeps its last digit where it was.
	if voice ~= nil and voice.fill ~= nil and beside then
		strip.right:ClearAllPoints()
		strip.right:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -(own - x - words), -(base - size * titleShare))
	end
	Look(plaque)
	strip:SetHeight(high)
	-- (The box: the plate and the circle's half either side, so the plate stands on the axis; anchored by the
	-- user's chosen horizontal growth direction, defaulting to center outwards.)
	local targetW, targetH = width + 2 * Px(R, ppu), Px(CIRCLE, ppu)
	if Shy.Top and Shy.Top.ResizeAnchored then
		Shy.Top.ResizeAnchored(box, targetW, targetH, Shy.Top.HeadAlign(box), false)
	else
		HUD.Resize(box, targetW, targetH)
	end
	Aim(width)
	Snap()
	-- The list in the drawer's bay: from its inner face to its inner face under the plate (the column turned, over it),
	-- flowing with the plate.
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

-- Only the line under the title is said anew (how far, where you are): its words set, and true when the plate
-- stands as wide for them, so nothing else is laid. Only a number changed: as wide (Steady measures the words with
-- every digit a 0), and nothing is measured. Else, measured as Lay would.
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

-- Shown while anything is posted or a voice speaks (your level always does); faded in as it comes.
function Show()
	if not box then return end
	HUD.Update(box)
	Lay()
end

-- A notice posted with `hold` leaves by itself: once its time is up it slides up out of the plate, fading, and is
-- cleared (at once in a fight); the rest close up to the plate's end.
local leaving = false        -- some notice is on its way out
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

-- Whose time is up: it leaves, unless the mouse is on the head or the list is open, which keep it a little longer.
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

-- A voice's busy, each frame: read, then the circle as it stands. (Fields, not locals: the file's main chunk
-- keeps its locals few.)
function BUSY.Put(k, lit, now)
	local m = medal
	local b = m.busy
	if k > 0 or lit > 0 then
		if not b:IsShown() then b:Show() end
		b.comet:SetAlpha(k)
		-- (The glow behind breathes while it turns: its swell and its fall.)
		local breath = 0.5 + 0.5 * math.sin(2 * math.pi * now / BUSY.breath)
		b.glow:SetAlpha(k * (0.2 + 0.3 * breath) + lit * 0.8)
		b.ring:SetAlpha(lit)
	elseif b:IsShown() then
		b:Hide()
		b.glow:SetAlpha(0)
	end
	if k == BUSY.k and BUSY.says == BUSY.said then return end
	BUSY.k, BUSY.said = k, BUSY.says
	-- (The level's arc steps aside for the comet on the same ring.)
	m.track:SetAlpha(1 - k)
	m.arc:SetAlpha(1 - k)
	-- (After a new voice's fade, which sets these. A line that says what is worked out is no guess: it stays.)
	if not m.inside.at then
		m.inside:SetAlpha(1 - (1 - BUSY.inside) * k)
		strip.under:SetAlpha(BUSY.says and 1 or 1 - (1 - BUSY.guess) * k)
	end
end
function BUSY.Step(now, elapsed)
	local def = speaking and voices[speaking]
	local busy = def ~= nil and def.busy ~= nil and not headline and Value(def.busy, def)
	local on = busy and true or false
	-- (A line in place of true: what is being worked out, which the voice's line under the title says.)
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
			-- (In the voice's light, as its sign and the plate's light are.)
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
	-- The comet comes in while it turns and goes as the ring flares; the flare swells and falls.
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
	-- (Still, unless something moves below or is set moving meanwhile: a voice changed, the plate laid wider.)
	beat.still = true
	local now = GetTime()
	if leaving then Leave(now) end
	local u = GLIDE > 0 and math.min(1, (now - glide.at) / GLIDE) or 1
	local w = glide.from + (glide.to - glide.from) * Ease(u)
	-- (Set only while it glides.)
	if w ~= glide.w then
		glide.w = w
		strip:SetWidth(math.max(w, 1))
	end
	-- A new voice fades in; one whose time is up goes.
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
	-- A voice that beats: its glow and light swell at the start of each beat.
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
			local def = speaking and voices[speaking]
			-- Words that are read each time (where you are) are laid again only when they change.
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

-- A voice whose words are functions read on a timer (none that says itself when they change).
local function Polled()
	local def = speaking and voices[speaking]
	return def ~= nil and not def.told and not headline
		and (type(def.title) == "function" or type(def.under) == "function" or type(def.busy) == "function")
end

local function Ring()
	-- (A timer overtaken by a sooner one finds nothing due, and does nothing.)
	if GetTime() >= beat.wakeAt - 0.01 then
		beat.wakeAt = math.huge
		beat.driver:Wake()
	end
end

-- The head's driver: a frame of it while something moves; then off until the soonest of a time running out (a
-- notice's or a voice's hold) and the next reading of a voice's words.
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

-- Your level, and where you are: the head's own voice. The area and the zone, no coordinates: the guide says
-- where to go.

local function Caps(text)
	if text == nil or issecretvalue(text) then return text end
	return text:upper()
end

-- (Told: the zone's events lay the plate again, so its words are never read on a timer.)
local LEVEL = {
	priority = 0, arc = true, told = true,
	title = function()
		local area = GetMinimapZoneText()
		if area == nil or (not issecretvalue(area) and area == "") then return GetZoneText() end
		return area
	end,
	under = function()
		local zone, area = GetZoneText(), GetMinimapZoneText()
		-- (In a place with one name the zone's isn't said twice.)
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

-- A picture of the head speaking one voice, for drawings of the screen and for pickers: the plate with
-- the voice's words on their baselines as Lay seats them, the light along its top in the voice's color,
-- and the circle at its left end with what the voice puts there. Nothing of it takes the mouse.
--   Shy.Notices.Picture(parent, { seat = function(frame, over) end,   -- draws the circle's inside (as Voice takes it);
--                                                               -- without it your level stands there
--       title, under, color, underColor, widest }) -> frame     -- widest: the most room the words take (WIDEST)
--   frame:Say(title, under, underColor)   -- the words again; the plate fits them (LEAST to widest)
--   frame.circle (the frame `seat` drew on), frame.title, frame.under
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
	-- The circle: the steel ring on its face, and the voice's own drawing inside it.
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

	-- The words seated as Lay seats the head's: a block of the two lines centred on the plate, each on
	-- its baseline; the plate as wide as the longer, in whole STEPs so a counting number holds it still.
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

-- A picture of the head for drawings of the screen: your level and where you are.
local function Sample(parent)
	return N.Picture(parent, { title = GetZoneText() or "Your zone", under = "52.3, 41.8", color = C.good })
end

-- The list
-- It hangs in the head's drawer (Shy.Top): cells of the tray, from the drawer's inner face to its inner face, the
-- first under the plate's foot (over its top, the column turned). The column lays the drawer round it and stands what
-- else hangs there past it.

local rowPool, labelPool = {}, {}
local CELL = Make.CELL

-- A notice's heading: its sign and title in its color, a hairline fading out either side, and a × at its right end
-- that dismisses it. Its click is its notice's own (the list closing first), its right-click the notice's menu.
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

-- Dresses a heading for notice `id`; returns the width it needs. Its words stay on the tray's middle, so the ×
-- takes its room on both sides.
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

-- A row: a cell of the tray (its picture in the tab's slot, or a sign on the tab), lit under the mouse.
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

-- Dresses a row for `row` of notice `def`; returns the width it needs.
local function DressRow(r, row, def)
	r.row = row
	r:Hot(false)
	local marked = row.icon ~= nil and row.quality and row.quality >= 2 and row.color
	return r:Set({ icon = row.icon, mark = marked and row.color or nil, sign = row.glyph or def.glyph or "note",
		color = row.tint or def.color or C.text, name = row.text or "", nameColor = row.color or C.text,
		right = row.right or "", rightColor = row.rightColor or C.head, indent = row.indent }) or LIST_MOST
end

-- The list's last cell, with two or more to dismiss: one click dismisses them all.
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

-- Every notice, its heading then its rows, one right on the next across the list's whole width (they flow with it
-- as the plate glides), then the foot. list.need: the width its words need.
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

-- The plate is laid for it (as wide as its rows need) and the column stood again: the drawer round it, what hangs
-- under it moved.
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

-- It comes up over a moment, and is still after.
local function Watch(self, elapsed)
	self.shown = math.min(1, self.shown + elapsed / OPEN)
	self:SetAlpha(self.shown)
	if self.shown >= 1 then self:SetScript("OnUpdate", nil) end
end

-- What a click opened stays until a click lets it go: a press anywhere off the head and its list closes it. A press
-- on a menu one of its notices opened is the menu's (it closes itself).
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

-- Posted or cleared while the list is open: it is laid again, or goes with the last of its rows.
local function Refresh()
	if not list or not list:IsShown() then return end
	if Lines() then Hung() else Close() end
end

-- The head's own mouse: the voice up now has the circle's and the words' click, menu and hover.
local function Mouse(frame)
	frame:EnableMouse(true)
	HUD.Manage(box, frame, false)
	frame:SetScript("OnMouseUp", function(self, button)
		if HUD.WasDragged(box) then return end
		local def = speaking and voices[speaking]
		if not def then return end
		if button == "RightButton" and def.menu then
			-- Headed by what the voice says. With no row of the voice's own there is no menu.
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

-- Whether a part of the family is on (one you turn on: not the ones always there). Read again as one comes or goes.
local function Parts()
	for _, part in ipairs(Shy.Features()) do
		if part.on and part.loaded and not part.always then return true end
	end
	return false
end

local function Build()
	if box then return end
	parts = Parts()
	box = HUD.Create({
		id = "shy.notices", title = "Notices",
		width = 200, height = CIRCLE,
		point = { "TOP", "TOP", 0, -4 }, group = "screen",
		host = true,
		-- (With nothing of the family on, the game as it is: it comes only to say something.)
		shown = function() return parts or next(notices) ~= nil end,
		grip = false,
		-- The column's head: what hangs under it hangs in its drawer, from its plate's foot (the circle's foot
		-- stands that much lower), or turned over it from its plate's top; its own list hangs there first.
		top = { order = 5, sample = Sample, wrap = true, head = true,
			foot = function() return box:GetHeight() - PLATE_Y - strip:GetHeight() end,
			crown = function() return PLATE_Y end,
			hangs = function() return list end },
	})
	-- Notifications can re-dock anywhere from the bottom of the column cover up to the Notices header itself.
	box.dockSlack = true
	-- The plaque on a frame of its own, so its shadow is never cut; the words and notices on one that cuts
	-- what stands past its edges, so they come into sight as the plate glides wider.
	strip = CreateFrame("Frame", nil, box)
	strip:SetPoint("TOP", 0, -PLATE_Y)
	strip:SetSize(1, TALL)
	strip:SetClipsChildren(true)
	housing = CreateFrame("Frame", nil, box)
	housing:SetAllPoints(strip)
	housing:SetFrameLevel(strip:GetFrameLevel() - 1)
	plaque = Plaque(housing, true)
	Shape(housing, plaque, 0, 0, true, TALL)
	-- A voice's weave (`fill`): over the plaque, under the words (the drain's window is a level over it, so
	-- the words stand two over that: at one level the game drew either first).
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
	medal:SetFrameLevel(strip:GetFrameLevel() + 6)
	Mouse(medal)
	beat.driver = Shy.Driver(strip, "notices: the head's frame", Run)
	-- (Set off walking: a voice whose words are read is read at the walking pace.)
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
	-- Picked up (by the head or any piece of the column it leads): the hover it had up goes at once, and none
	-- comes while it is dragged (Mouse).
	Shy:On("SHY_HUD_MOVING", function(moving)
		if moving == box then UI.TipHide(nil, true) end
	end)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE",
		"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_LEVEL_UP" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_ENTERING_WORLD" then Level() end
		-- Experience (every kill) moves the circle's arc alone, which Level draws: the plate's words don't change.
		if event == "PLAYER_XP_UPDATE" then return end
		Lay()
	end)
	Shy:On("SHY_HUD_LAYOUT", function()
		Close()
		Show()
	end)
	-- A theme change: the circle and the plate in its colors and look, as the head shows (Top dresses the plaque).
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
	-- The column's width changed (a row under the head wants more, or less): laid at it.
	Shy:On("SHY_TOP_WIDTH", function() Lay() end)
	-- Something hangs in the drawer, or nothing does any more: a bar is as wide as the drawer needs meanwhile.
	Shy:On("SHY_TOP_HUNG", function() Lay() end)
	-- The column turned over the head (or back): its list hangs the other way.
	Shy:On("SHY_TOP_TURNED", function() Lay() end)
	-- The words changed font: measured again, the level's among them.
	Shy:On("SHY_FONT", function()
		if medal.level:IsShown() then Theme.Centre(medal.level, medal.inside) end
		Lay()
	end)
	Level()
	N.Voice("level", LEVEL)
	Show()
	-- (Up from the start: the column makes room for it now, not when something else moves it.)
	Shy.Top.Apply()
	Shy:Fire("SHY_HEAD")
end

function N.Post(id, def)
	local old = notices[id]
	local copy = {}
	for k, v in pairs(def) do copy[k] = v end
	-- (Posted again, its time begins again; one on its way out is back.)
	if copy.hold then copy.untilAt = GetTime() + copy.hold end
	notices[id] = copy
	Sort()
	Show()
	-- New, or more than there was: the notice lights once, out of a fight.
	local cell = cells[id]
	local more = old and type(def.count) == "number" and type(old.count) == "number" and def.count > old.count
	if cell and (not old or more) and not Quiet() then cell.lit = GetTime() end
	-- (Its time, if it has one, is counted from now.)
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

-- The player sends it away: its owner's `dismiss` runs, and it goes even if that left it up. An owner that posted it
-- afresh meanwhile keeps the new one.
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

function N.Voice(id, def)
	if def then
		if def.hold then def.untilAt = GetTime() + def.hold end
		voices[id] = def
	else
		voices[id] = nil
	end
	if not medal then return end
	-- (Its time, if it has one, is counted from now.)
	beat.Stir()
	-- (The same voice posted again: its words and circle are laid afresh, with no fade.)
	if id == speaking and def then
		Fill(medal, id, def)
		Lay()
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

-- Whether a line, as a voice's `under`, fits the plate's words whole: measured in the line's own font, on
-- a ruler of its own (the plate needn't be up), a little under WIDEST, as the game's measure and the
-- font's can differ by a hair.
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

-- The head's plate (its frame, as wide as the plate glides to), for what floats beside it.
function N.Plate()
	return strip
end

-- The headline: def = { name, land, area, color, alpha, side } takes the plate's words (alpha: their
-- strength as it comes and goes); nil gives them back to the voice.
function N.Headline(def)
	if not def then
		if not headline then return end
		headline = nil
		strip.title:SetAlpha(1)
		strip.under:SetAlpha(1)
		Lay()
		return
	end
	local was = headline
	if not (was and Same(was.name, def.name) and Same(was.land, def.land) and Same(was.area, def.area) and was.color == def.color) then
		headline = { name = def.name, land = def.land, area = def.area, color = def.color }
		Close()
		Lay()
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

-- The errors the bag caught and nobody has read yet: an alarm at the plate's point; a new one also takes
-- the circle for a moment, the bug and how many, its gist on the plate.
local told = 0
local function Gist(entry)
	local first = (entry.message or ""):match("^[^\n]*") or ""
	local file, line, rest = first:match("([%w_%-%.]+%.lua):(%d+):%s*(.*)")
	if file then return file .. ":" .. line .. "  " .. rest end
	return first
end

-- The notice and the voice, made once: each new count changes their words alone.
local BUGS = {
	order = 90, icon = BUG_ART, color = C.bad, fill = CRIMSON,
	says = "Click opens the errors. Right-click to copy or clear them.",
	note = function()
		local times = 0
		for _, entry in ipairs(Shy.Errors.List()) do times = times + entry.count end
		return times == 1 and "Once" or (times .. " times in all")
	end,
	click = function() Shy.Errors.Open() end,
	-- (Dismissed, they are read: still in the bag, no longer new.)
	dismiss = function()
		local E = Shy.Errors
		for _, entry in ipairs(E.List()) do
			if entry.fresh and entry.key then E.Read(entry.key) end
		end
	end,
	dismissText = "Mark them read",
	menu = function(root)
		local E = Shy.Errors
		-- (Opening them is what a click does: the main row. Clearing is marked and asks twice.)
		root:CreateButton("Open the errors", function() E.Open() end):SetPrimary()
		if E.CopyAll then root:CreateButton("Copy the report", function() E.CopyAll() end) end
		local clear = root:CreateButton("Clear the errors", function() E.Clear() end)
		clear:SetDanger()
		clear:SetConfirm("Clear them?")
		root:CreateCheckbox("Game's error window", function() return E.Popup() end, function() E.SetPopup(not E.Popup()) end)
	end,
	voice = { priority = 20, hold = 3, glyph = BUG, color = CRIMSON, click = function() Shy.Errors.Open() end },
}

-- The error caught last: the latest, and of two at once the one put in the bag later.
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
	if not E or Shy.Bare() then return end   -- (no head before setup: /shy errors has them)
	local fresh = E.Fresh()
	if fresh == 0 then
		told = 0
		N.Clear("errors")
		return
	end
	-- (The same count up and said already: nothing new.)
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
-- (The head is the core's own piece at the top: only once setup has started.)
Shy.OnStarted(function()
	Build()
	Errors()
end)
