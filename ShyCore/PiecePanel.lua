-- A picked piece's panel: everything about one piece, beside it.
--
-- It is one piece's. A click picks a piece and opens nothing: the panel opens on a right click, a double click or
-- the piece's Settings (the core decides, and calls HUD.OnOpen), and closes as another piece or none is picked
-- (HUD.OnShut). It fades in, and is put away while a piece is in your hand: back where it was once you let go,
-- unless the piece now lies there. Top to bottom, always in this order, each only where it applies:
--   its name and a cross
--   where it stands   two numbers you can type, named for the edge or middle of the screen it holds
--   how big it is     Wide and Tall, typed; Size, for a piece that scales
--   what it is stuck to, how far along that side, and Let go
--   Match size, Center, and Reset its place or its size
--   Settings          its own: On, the game's settings for one of the game's, ours marked for it, what its owner lays
--   When it shows
--   Reset, its menu, More settings
--
-- The numbers are whole units. Enter takes one, Esc lets it go, Tab goes to the next. A size is given the way a
-- handle gives it (HUD.SizeTo): a piece that only scales takes the nearest and the rail says so.
--
-- The settings are drawn from what the piece's owner tells:
--   a piece of the game's   every setting the game's own Edit Mode has for it, read from the game's table
--                           (Theirs.lua). A change waits for Done like a move, and shows as you press it: the game
--                           lays its own pieces out, never us. Revert puts it back and Undo steps it. On a preset
--                           nothing can be changed, and the panel says why and what to do
--   a piece of ours         the few settings of its addon marked for it (a row told with `piece = "<its id>"`, or a
--                           list of ids), when it shows (the row the kit tells for it), and a door to the rest in
--                           the Settings room. These are the same settings: changed here they change there, at
--                           once, and the room's own Undo steps them. Only where a piece stands and how big it is
--                           wait for Done
--   both                    a piece of the game's that an addon of ours dresses lists the game's settings, then the
--                           ones of ours marked for it
--
-- A row is one line: its name at the left, never cut, and its field at the right. Every field in the panel is one
-- width, so they stand in a column on its right edge; a name too long for that has its field under it. The column
-- widens for the longest choice, so what is chosen is never cut. A choice too long for the column goes under its
-- name, the whole row wide. A switch is a box with its words. A setting changed
-- from its default has a small arrow after its name that puts it back. One that waits for Done is written in gold.
-- Taller than the screen, the rows go on in a second column.
--
--   Shy.HUD.Panel.Open(box)                the piece picked and its panel asked for (HUD.WantPanel)
--   Shy.HUD.Panel.Close()                  closed, its piece still picked
--   Shy.HUD.Panel.Wanted() -> bool         whether it is open (put away for a move, it still is)
--   Shy.HUD.Panel.Rows(box) -> { row }     the settings the panel lists for a piece, in order:
--                                          row.key, .label, .kind ("toggle", "slider", "choice"), .get(), .set(v),
--                                          .changed(), .reset(), .unsaved(), .enabled() -> bool, why;
--                                          a slider's .min, .max, .step, .format; a choice's .items
--   Shy.HUD.Panel.Refresh()                the open panel written again (a setting changed somewhere else)
--   Shy.HUD.Panel.Reset(box)               its place and its size, both, as it starts
--   Shy.HUD.Panel.NewLayout                set by whoever can make a layout of a preset: function(box). The panel
--                                          offers it on a preset
--   box.panel = function(panel, Put, group, width)   a piece's owner lays its own controls among its settings
local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local core = Shy.core
local Act = HUD.Act
local C = UI.colors
local Settings = Shy.Settings
local floor, abs, max = math.floor, math.abs, math.max

-- WIDE, PAD: the panel and its margin. TOP: under its head. STEP: between two rows. ROW, OVER: a row, and a name over
-- its field. GAP: a name to its field. LEAST, MOST: a field's width. FIELD, NUM: a number's. HALF: between two on a row. SECT: a heading's rule, the
-- room over it and its height. IN: a dropdown's words from its left edge, as the kit lays them. ROOM: kept clear of
-- the screen's top and bottom. FADE: seconds it takes to come up.
local P = { WIDE = 300, PAD = 12, TOP = 10, STEP = 2, ROW = 26, OVER = 18, GAP = 8, LEAST = 110, MOST = 170, NOTE = 12, BUTTON = 22,
	IN = 9, ROOM = 16, FADE = UI.MOTION.quick,
	BACK = 14, BACK_GAP = 4, FIELD = 46, NUM = 38, HALF = 6, KNOB = 38, CHECK = 20, SECT = { over = 6, tall = 22, rule = 0.7 },
	SETTINGS = "Settings", APPEARANCE = "Background & borders", SHOWS = "When it shows", SHOWN = "Show", ON_SAVE = "You'll see this when you press Done.",
	PRESET = "The game's presets can't be changed. Make a layout of your own first.",
	SIZES = " sizes this one", NEW = "New layout", MORE = "More settings", RESET = "Reset", MENU = "Menu",
	MATCH = "Match size", LET_GO = "Let go", SIZE = "Size", CENTER = "Center", BACK_TO = "Reset", NONE = {},
	EDGE = { LEFT = "From left", RIGHT = "From right", TOP = "From top", BOTTOM = "From bottom", CENTER = "From middle" } }
local Panel = { P = P }
HUD.Panel = Panel

local panel, group, piece
local away = false   -- put away for a piece in hand

local open = false   -- asked for on the picked piece (the core says when: HUD.OnOpen, HUD.OnShut)
function Panel.Wanted() return open end
local stood = {}   -- where it stands for the piece it is on: .piece, .x, .top

local function Whole(v) return floor(v + 0.5) end
local function Theirs() return HUD.Theirs end
local function Say(...)
	if HUD.Bar and HUD.Bar.Say then HUD.Bar.Say(...) end
end

-- Whether the piece is one the game's Edit Mode has settings or a place for.
local function Game(box)
	return box.foreign ~= nil and box.foreign.system ~= nil and Theirs() ~= nil
end

---------------------------------------------------------------------------
-- The rows
---------------------------------------------------------------------------

-- A mark names a piece by its id, or several by a list of them.
local function Marked(e, id)
	local mark = e.piece
	if type(mark) ~= "table" then return mark == id end
	for _, each in ipairs(mark) do
		if each == id then return true end
	end
	return false
end
Panel.Marked = Marked

local KINDS = { toggle = true, slider = true, choice = true }

-- A setting of an addon's, as a row.
local function Ours(m, label)
	local e = m.e
	local row = { key = e.key or e.id, label = label or m.label, kind = m.kind, entry = m }
	-- (A choice kept as one that follows something shows the choice that gives now, as the room does.)
	function row.get()
		local value = Settings.Get(m)
		if e.shows then return e.shows(value) end
		return value
	end
	function row.set(value) Settings.Set(m, value) end
	function row.changed() return Settings.Changed(m) end
	function row.reset() Settings.Reset(m) end
	function row.unsaved() return false end
	function row.enabled()
		if e.enabled then return e.enabled() end
		return true
	end
	if m.kind == "slider" then
		row.min, row.max, row.step, row.format = e.min, e.max, e.step or 1, e.format
	elseif m.kind == "choice" then
		row.items = type(e.items) == "function" and e.items() or e.items
	end
	return row
end

-- The settings told for each piece, by the piece's id, in the order told. The whole list is read once, and again
-- only when the settings are told anew (Settings.Groups() is then another table). Each is { m, addon, slot }:
-- slot 1 is the piece's "when it shows" choice, 2 its strength when away, nil a setting marked for it.
local marks = { by = {} }
local function MarkedFor(id)
	local groups = Settings.Groups()
	if marks.groups ~= groups then
		local by = {}
		marks.groups, marks.by = groups, by
		local function Put(piece, m, addon, slot)
			local list = by[piece]
			if not list then
				list = {}
				by[piece] = list
			end
			list[#list + 1] = { m = m, addon = addon, slot = slot }
		end
		for _, each in ipairs(groups) do
			for _, m in ipairs(each.entries or {}) do
				local e = m.e
				if e and KINDS[m.kind] then
					local mark = e.piece
					if type(mark) == "table" then
						for _, piece in ipairs(mark) do Put(piece, m, each.addon) end
					elseif mark then
						Put(mark, m, each.addon)
					elseif type(e.id) == "string" then
						local kind, piece = e.id:match("^(%a+):(.+)$")
						if kind == "shows" then Put(piece, m, each.addon, 1) elseif kind == "rest" then Put(piece, m, each.addon, 2) end
					end
				end
			end
		end
	end
	return marks.by[id]
end

-- Our rows for a piece, and the addon that told them (the first to). The two on when it shows come last (row.shows).
local function OursRows(box)
	local rows, shows, teller = {}, {}, nil
	for _, at in ipairs(MarkedFor(box.id) or P.NONE) do
		local m = at.m
		if Settings.Shown(m) then
			if at.slot == 1 then
				shows[1] = Ours(m, P.SHOWN)
			elseif at.slot == 2 then
				shows[2] = Ours(m)
			else
				rows[#rows + 1] = Ours(m)
			end
			teller = teller or at.addon
		end
	end
	for i = 1, 2 do
		if shows[i] then
			shows[i].shows = true
			rows[#rows + 1] = shows[i]
		end
	end
	return rows, teller
end
Panel.Ours = OursRows

-- The door to the rest in the Settings room: the piece's own addon if it tells any settings, or for a piece of the
-- game's the addon that told a row for it.
local function Door(box)
	if box.foreign then
		local _, teller = OursRows(box)
		return teller
	end
	for _, each in ipairs(Settings.Groups()) do
		local addon = each.addon
		if addon and addon.name == box.addon then
			return addon, each
		end
	end
end
Panel.Door = Door

-- The game's rows first (row.game), then ours: a piece of the game's may have a setting of ours marked for it too.
function Panel.Rows(box)
	if not box then return {} end
	local rows = {}
	if Game(box) then
		rows = Theirs().Rows(box)
		local fixed = Theirs().Fixed()
		-- (A size of the game's on a piece ours sizes changes nothing you'd see: the row says so, with no control.)
		local _, sized = Panel.Decides(box)
		local sizes = sized and Theirs().Sizes and Theirs().Sizes(box.foreign.system) or nil
		for _, row in ipairs(rows) do
			row.game = true
			local info = row.info
			local setting = info and info.isCompositeNumberSetting and info.compositeNumberHundredsSetting or row.key
			if sizes and sizes[setting] then
				row.instead = Shy.Brand.Plain() .. P.SIZES
				row.enabled = function() return false end
			else
				row.enabled = function() return not fixed end
			end
		end
	end
	local ours = OursRows(box)
	local shows = {}
	for _, row in ipairs(ours) do
		if row.shows then shows[#shows + 1] = row else rows[#rows + 1] = row end
	end
	local backgrounds = Panel.Backgrounds(box)
	if backgrounds then rows[#rows + 1] = backgrounds end
	if Shy.Chrome and Shy.Chrome.Rows then
		for _, row in ipairs(Shy.Chrome.Rows(box)) do rows[#rows + 1] = row end
	end
	for _, row in ipairs(shows) do rows[#rows + 1] = row end
	return rows
end

-- A docked group's backgrounds, joined or each its own, kept for the group in this layout (Housings.SetStyle). The
-- same choice the group's menu offers.
P.STYLES = { { value = "preset", text = "Preset's" }, { value = "joined", text = "Joined" }, { value = "separate", text = "Separate" } }
function Panel.Backgrounds(box)
	local H = Shy.Housings
	if not (H and H.Styled and H.Styled(box)) then return nil end
	local row = { key = "groups", label = "Backgrounds", kind = "choice", items = P.STYLES }
	function row.get() return H.StyleSet(box) or "preset" end
	function row.set(value)
		H.SetStyle(box, value ~= "preset" and value or nil)
		Panel.Refresh()
	end
	function row.changed() return H.StyleSet(box) ~= nil end
	function row.reset() row.set("preset") end
	function row.unsaved() return false end
	function row.enabled() return true end
	return row
end

-- What ours decides of a game piece: its place (an addon of ours seats it), its size (ours gives it one).
function Panel.Decides(box)
	if not (box and box.foreign) then return false, false end
	if HUD.Decides then return HUD.Decides(box) end
	return HUD.Seated ~= nil and HUD.Seated(box), false
end

-- A piece stuck to another, in words ("Under Meter"), and how far along that side it stands.
local SIDES = { TOP = "Over", BOTTOM = "Under", LEFT = "Left of", RIGHT = "Right of" }
function Panel.Stuck(box)
	if not (box and HUD.Stuck) then return nil end
	local host, side, _, offset = HUD.Stuck(box)
	if not host then return nil end
	return (SIDES[side] or "By") .. " " .. (host.title or ""), Whole(offset or 0)
end

---------------------------------------------------------------------------
-- A row's widgets
---------------------------------------------------------------------------

local made = {}    -- piece id .. "/" .. key -> its row
local notes = {}   -- words -> a line of them

-- Whether the row can be changed, and why not where its owner says.
local function Usable(row)
	local spec = row.spec
	if not spec then return false end
	if not spec.enabled then return true end
	local ok, why = spec.enabled()
	return ok ~= false, why
end

-- How wide a choice's field must be to show its longest choice whole: the words in the font its button wears, the
-- caret after them and the room at each end.
local ruler
local function Longest(spec)
	if not ruler then
		ruler = UI.Words(CreateFrame("Frame"), GameFontHighlight, C.text, { wrap = false })
		ruler:GetParent():Hide()
	end
	local most = 0
	for _, item in ipairs(spec.items or {}) do
		ruler:SetText(item.text or "")
		most = max(most, math.ceil(ruler:GetUnboundedStringWidth() or 0))
	end
	local caret = HUD.Bar.CARET
	return most + caret.gap + caret.size + 2 * P.IN
end
Panel.Longest = Longest

-- A dropdown's button by the rail's rule: its words, then its caret in their ink, the same room at each end.
local function Drop(drop, width)
	local b, caret = drop.button, HUD.Bar.CARET
	b.text:SetWidth(width - caret.gap - caret.size - 2 * P.IN)
	b.caret:ClearAllPoints()
	b.caret:SetPoint("RIGHT", -P.IN, caret.y)
	HUD.Bar.CaretInk(b)
	return drop
end

local function Control(row, spec, width)
	local function Get() return row.spec.get() end
	local function Can() return (Usable(row)) end
	if spec.kind == "toggle" then
		-- (The kit's switch at the row's right end, as the panel's own On has it: the row's name is its words.)
		return UI.Switch(row, spec.label or "", function() return Get() == true end, function(on) row.spec.set(on) end, { enabled = Can })
	elseif spec.kind == "slider" then
		-- (It takes its value as the knob is let go: nothing is laid out under a knob in the hand.)
		local says = UI.SliderSays(spec.min, spec.max, spec.step, spec.format)
		return UI.Slider(row, nil, spec.min, spec.max, spec.step,
			function()
				if row.asked ~= nil then return row.asked end
				local v = Get()
				if v == nil then return row.spec.min end
				return v
			end,
			function(v)
				row.asked = v
				if row.spec.live then row.spec.live(v) end
			end,
			{ bare = true, width = width, says = says, format = spec.format, wheel = false, enabled = Can,
				settle = function(v)
					row.asked = nil
					if v ~= Get() or row.spec.live then row.spec.set(v) end
				end })
	end
	return Drop(UI.Dropdown(row, nil, spec.items or {}, Get, function(v) row.spec.set(v) end, { width = width, enabled = Can }), width)
end

-- A row: its name at the left, as wide as its words (never cut), the arrow that puts it back after them, and its
-- control at the right (a switch's too).
local function Make(parent, spec)
	local row = CreateFrame("Frame", nil, parent)
	row.spec = spec
	row.controls = {}   -- by the width each was made at
	row.label = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	local back = CreateFrame("Button", nil, row)
	back:SetSize(P.BACK, P.BACK)
	back.glyph = back:CreateTexture(nil, "ARTWORK")
	back.glyph:SetPoint("CENTER")
	UI.GlyphArt(back.glyph, "reset")
	back.glyph:SetSize(12, 12)
	UI.Tint(back.glyph, Shy.Theme.Accent)
	back:SetScript("OnEnter", function(self)
		UI.Tint(self.glyph, C.head)
		UI.Tip(self, "Back to default")
	end)
	back:SetScript("OnLeave", function(self)
		UI.Tint(self.glyph, Shy.Theme.Accent)
		UI.TipHide(self)
	end)
	back:SetScript("OnClick", function()
		if Usable(row) then row.spec.reset() end
	end)
	row.back = back
	-- Why it can't be changed, where its owner says: named as you point at the row.
	row:SetScript("OnEnter", function(self)
		if self.why then UI.Tip(self, self.why) end
	end)
	row:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	return row
end

-- What a field's name takes of its row: its words, the arrow after them and the gap to its control.
local function Need(row)
	local spec = row.spec
	row.label:SetText(spec.label or "")
	return math.ceil(row.label:GetStringWidth() or 0) + P.BACK_GAP + P.BACK + P.GAP
end

-- The least a row's field takes: P.LEAST, a switch's width, or what a choice's longest choice needs (the row's
-- width at the most).
local function Room(row, width)
	if row.spec.kind == "toggle" then return UI.SWITCH.W end
	if row.spec.kind ~= "choice" then return P.LEAST end
	return max(P.LEAST, math.min(Longest(row.spec), width))
end

-- One width for every field in the panel, so their left edges line up. It's at least P.MOST, wider for a long choice,
-- but never more than the longest name leaves. A name that leaves its field too little has its control under it and
-- isn't counted.
local function Column(rows, width)
	local most, widest = width, P.MOST
	for _, row in ipairs(rows) do
		local left = width - row.need
		if left >= row.room then
			most = math.min(most, left)
			widest = max(widest, row.room)
		end
	end
	return math.min(most, widest)
end

-- The row as its setting stands now, laid out `width` wide with its field `column` wide. Returns its height.
local function Look(row, width, column)
	local spec = row.spec
	local instead = spec.instead
	local toggle = spec.kind == "toggle" and not instead
	local need = row.need or 0
	-- A setting that would change nothing has no control: the row says who decides it instead.
	if instead and not row.says then
		row.says = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.says:SetJustifyH("RIGHT")
		row.says:SetWordWrap(false)
	end
	if row.says then
		row.says:SetText(instead or "")
		row.says:SetShown(instead ~= nil)
	end
	local room = instead and math.ceil(row.says:GetUnboundedStringWidth() or 0) or row.room or P.LEAST
	-- (A choice too wide for the column goes under its name, so the column's edge stays straight. A switch keeps
	-- to the right end: under its name only where the name leaves it no room.)
	local under = width - need < room or (not toggle and not instead and room > column)
	local wide = under and width or instead and max(column, room) or column
	-- (A switch is one width: made once.)
	local key = toggle and "switch" or wide
	for _, other in pairs(row.controls) do other:Hide() end
	local control = row.controls[key]
	if not control and not instead then
		control = Control(row, spec, wide)
		row.controls[key] = control
	end
	row.control, row.under, row.wide = control, under, toggle and UI.SWITCH.W or wide
	local tall = under and (P.OVER + P.ROW) or P.ROW
	row:SetSize(width, tall)
	local right = row.says and instead and row.says or control
	row.label:ClearAllPoints()
	row.back:ClearAllPoints()
	if right then right:ClearAllPoints() end
	if under then
		row.label:SetPoint("LEFT", row, "TOPLEFT", 0, -P.OVER / 2)
		right:SetPoint("BOTTOMRIGHT", 0, (P.ROW - right:GetHeight()) / 2)
		row.back:SetPoint("LEFT", row.label, "RIGHT", P.BACK_GAP, 0)
	else
		row.label:SetPoint("LEFT")
		right:SetPoint("RIGHT")
		row.back:SetPoint("LEFT", row.label, "RIGHT", P.BACK_GAP, 0)
	end
	local usable, why = Usable(row)
	local ink = (spec.unsaved and spec.unsaved() and C.alert) or C.text
	if control then
		control:SetShown(not instead)
		if spec.kind == "choice" and control.SetItems then control:SetItems(spec.items or {}) end
		row.asked = nil
		if control.Refresh then control:Refresh() end
	end
	UI.Ink(row.label, not usable and C.dim or ink)
	row.back:SetShown(usable and spec.changed ~= nil and spec.changed() == true)
	row.why = not usable and not instead and why or nil
	row:EnableMouse(row.why ~= nil)
	return tall
end

-- Whether a row laid out so shows its whole name: its words within what its row leaves them. (What a check asks.)
function Panel.Whole(row, width)
	local spec = row.spec
	local words = math.ceil(row.label:GetStringWidth() or 0) + P.BACK_GAP + P.BACK
	if row.under then return words <= width end
	local right = spec.instead and math.ceil(row.says:GetStringWidth() or 0) or row.wide
	return words + P.GAP + right <= width
end

local function Note(parent, words, width, color)
	local note = notes[words]
	if not note then
		note = CreateFrame("Frame", nil, parent)
		note.words = UI.Text(note, words, UI.TYPE.note, false, C.dim)
		note.words:SetPoint("TOPLEFT")
		note.words:SetJustifyH("LEFT")
		note.words:SetWordWrap(true)
		notes[words] = note
	end
	note:SetParent(parent)
	note.words:SetWidth(width)
	UI.Ink(note.words, color or C.dim)
	local tall = math.max(P.NOTE, math.ceil(note.words:GetStringHeight() or P.NOTE))
	note:SetSize(width, tall)
	return note, tall
end

-- A button of the panel's, as wide as its words unless told.
local buttons = {}
local function Button(parent, key, text, width, fn)
	local b = buttons[key]
	if not b then
		b = UI.Button(parent, text, width, function() fn() end)
		b:SetHeight(P.BUTTON)
		buttons[key] = b
		if not width then HUD.Bar.Fit(b, text) end
	end
	if width then b:SetWidth(width) end
	return b
end

---------------------------------------------------------------------------
-- Where it stands and how big it is, typed
---------------------------------------------------------------------------

-- Which edge or middle of the screen a piece is nearest, each way, and how far its own edge or middle stands
-- from it: across ("LEFT", "RIGHT", "CENTER") and x, up ("BOTTOM", "TOP", "CENTER") and y, then its face's
-- width and height. Inward from an edge; from the middle, right and up.
local function Stands(box)
	local l, b, w, h = Act.Rect(Act.Face(box))
	if not l then return nil end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local cx, cy = l + w / 2, b + h / 2
	local across = cx < sw / 3 and "LEFT" or cx > sw * 2 / 3 and "RIGHT" or "CENTER"
	local up = cy < sh / 3 and "BOTTOM" or cy > sh * 2 / 3 and "TOP" or "CENTER"
	local x = across == "LEFT" and l or across == "RIGHT" and sw - (l + w) or cx - sw / 2
	local y = up == "BOTTOM" and b or up == "TOP" and sh - (b + h) or cy - sh / 2
	return across, x, up, y, w, h
end
Panel.Stands = Stands

-- Why a piece can't be placed or sized by number now, in a few words; nil where it can.
local function Refused(box, sizing)
	if Act.Busy(box) then return "Not in a fight" end
	if sizing and not (HUD.SizeHow and HUD.SizeHow(box)) then
		return box.editMode and "Sized in Edit Mode" or box.ownSize and "Size it in its settings" or "It has one size"
	end
	return nil
end
Panel.Refused = Refused

-- A typed place: the face's edge or middle that far from the screen's, the other way kept. A piece stuck to
-- another comes off it: a place of its own is what was asked for.
local function PlaceAt(box, way, value)
	local across, x, up, y, w, h = Stands(box)
	if not across or Refused(box) then return end
	if way == "x" then x = value else y = value end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local left = across == "LEFT" and x or across == "RIGHT" and sw - x - w or sw / 2 + x - w / 2
	local bottom = up == "BOTTOM" and y or up == "TOP" and sh - y - h or sh / 2 + y - h / 2
	local fl, fb = Act.Rect(Act.Face(box))
	Act.Undock(box)
	local bl, bb = Act.Rect(box)
	if not bl then return end
	Act.Place(box, bl + left - fl, bb + bottom - fb)
	Act.Remember(box)
end

local function SizeAt(box, way, value)
	if Refused(box, true) or value < 1 then return end
	local _, _, _, _, w, h = Stands(box)
	local nw, nh, how = HUD.SizeTo(box, way == "w" and value or nil, way == "h" and value or nil)
	if not nw then return end
	if HUD.Undo then HUD.Undo.Note(box, "sized") end
	local got, other, was = way == "w" and nw or nh, way == "w" and nh or nw, way == "w" and h or w
	if how == "scale" and abs(other - was) >= 1 then
		Say("It only scales: " .. Whole(nw) .. " by " .. Whole(nh))
	elseif abs(got - value) >= 1 then
		Say("Closest it goes: " .. Whole(nw) .. " by " .. Whole(nh))
	else
		Say(nil)
	end
end

-- The four fields: each a name and a number, half a row wide. `read(box)` -> its number now; `write(box, number)`.
local fields = {}
Panel.fields = fields
local function Field(way, read, write, sizing)
	local f = { way = way, sizing = sizing }
	f.frame = CreateFrame("Frame", nil, panel)
	f.frame:SetHeight(P.ROW)
	f.label = UI.Text(f.frame, "", UI.TYPE.body, false, C.text)
	f.label:SetPoint("LEFT")
	f.label:SetJustifyH("LEFT")
	f.label:SetWordWrap(false)
	f.input = UI.Input(f.frame, nil,
		function()
			local value = piece and read(piece)
			return value and tostring(Whole(value)) or ""
		end,
		function(text)
			local value = tonumber(text)
			-- (Only the piece it was typed for: another picked meanwhile is not sized by a number left behind.)
			if piece and piece == f.box and value then write(piece, Whole(value)) end
			Panel.Numbers()
		end,
		{ width = P.NUM, maxLetters = 5, enabled = function()
			return piece ~= nil and Refused(piece, sizing) == nil
		end })
	f.input:SetHeight(P.BUTTON)
	f.input.box:SetHeight(P.BUTTON)
	f.input.box:SetTextInsets(4, 4, 0, 0)
	f.input.box:SetJustifyH("CENTER")
	f.input:SetPoint("RIGHT")
	f.input.box:HookScript("OnEditFocusGained", function(self)
		f.box = piece
		self:HighlightText()
	end)
	f.input.box:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
	-- Tab takes the number and goes to the next field that can be typed in (Shift: the one before).
	f.input.box:SetScript("OnTabPressed", function()
		local n, by = #fields, IsShiftKeyDown() and -1 or 1
		for i = 1, n - 1 do
			local to = fields[(f.index - 1 + by * i) % n + 1]
			if to.frame:IsVisible() and not to.input.dimmed then
				to.input.box:SetFocus()
				return
			end
		end
	end)
	f.index = #fields + 1
	fields[f.index] = f
	return f
end

-- The numbers read again from the piece (a field in hand keeps what is being typed), each named for what it is
-- read from.
function Panel.Numbers()
	if not (panel and panel:IsShown() and piece) then return end
	local across, _, up = Stands(piece)
	for _, f in ipairs(fields) do
		f.label:SetText(f.way == "x" and P.EDGE[across or "CENTER"] or f.way == "y" and P.EDGE[up or "CENTER"] or f.way == "w" and "Width" or "Height")
		f.input:Refresh()
	end
	if panel.match then panel.match:Refresh() end
end

-- A field in hand is let go of: what was there before stands again.
local function LetGo()
	for _, f in ipairs(fields) do
		if f.input.box:HasFocus() then
			f.box = nil
			f.input.box:SetText(f.input.box.was or "")
			f.input.box:ClearFocus()
		end
	end
end

-- Its place, its size, or both, as it starts: one step, which Undo takes back. `what`: "place", "size" or nil.
function Panel.Reset(box, what)
	if not box or Refused(box) then return end
	if what ~= "size" then
		local theirs = Theirs()
		if Game(box) and not Panel.Decides(box) and not theirs.Fixed() then
			theirs.ResetPlace(box)
		elseif not (box.editMode and box.generic) then
			Act.ResetPosition(box)
			-- (A piece the layout docks goes back to that dock.)
			local docks = HUD.Docks
			if docks and docks.ResetPiece then docks.ResetPiece(box) end
		end
	end
	if what ~= "place" then Act.ResetScale(box) end
	if HUD.Undo then HUD.Undo.Note(box, "reset") end
	Panel.Refresh()
	-- (What a piece keeps of its own as it starts goes back too: an info bar's plugins.)
	Shy:Fire("SHY_HUD_RESET", box, what)
end

-- Brought to the middle of the screen one way, off what it was stuck to.
function Panel.Center(box, across)
	if not box or Refused(box) then return end
	Act.Undock(box)
	Act.Center(box, across)
	if HUD.Undo then HUD.Undo.Note(box, "moved") end
	Panel.Refresh()
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

-- The picked piece's size in percent of the one it starts at, and the one its knob stands at while it is held (the
-- piece takes it when the knob is let go).
local asked
local function Size()
	return piece and Whole(piece:GetScale() / Act.Base(piece) * 100) or 100
end

local WAYS = { "w", "h", "wh" }

local function Build()
	local wide = P.WIDE - 2 * P.PAD
	panel = CreateFrame("Frame", "ShyLayoutPiece", UIParent)
	panel:SetWidth(P.WIDE)
	panel:SetFrameStrata("DIALOG")
	panel:SetFrameLevel(300)   -- over Edit Mode's own settings
	if Shy.Layers then Shy.Layers.Put(panel, "dialog", 300) end
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	panel:Hide()
	panel.head = UI.Head(panel, { title = "", close = function() Panel.Close() end })
	panel.title = panel.head.title
	panel.extras = {}   -- widgets a piece's own `panel` function laid out last time
	panel.parts = {}    -- box -> its "On" box, for the pieces of another that can be switched off (HUD.Lead)
	panel.heads = {}    -- a heading's words -> it
	group = UI.Group()

	-- Two numbers a row: where it stands, then how big it is.
	Field("x", function(box) return (select(2, Stands(box))) end, function(box, v) PlaceAt(box, "x", v) end)
	Field("y", function(box) return (select(4, Stands(box))) end, function(box, v) PlaceAt(box, "y", v) end)
	Field("w", function(box) return (select(5, Stands(box))) end, function(box, v) SizeAt(box, "w", v) end, true)
	Field("h", function(box) return (select(6, Stands(box))) end, function(box, v) SizeAt(box, "h", v) end, true)
	panel.pairs = {}
	for i = 1, 2 do
		local pair = CreateFrame("Frame", nil, panel)
		pair:SetSize(wide, P.ROW)
		local half = (wide - 2 * P.HALF) / 2
		local one, two = fields[i * 2 - 1], fields[i * 2]
		one.frame:SetParent(pair)
		two.frame:SetParent(pair)
		one.frame:SetWidth(half)
		two.frame:SetWidth(half)
		one.frame:SetPoint("LEFT")
		two.frame:SetPoint("RIGHT")
		panel.pairs[i] = pair
	end

	-- The piece takes its size as the knob is let go: sized under a knob in the hand, it was laid out again at
	-- every step and this panel, which stands beside it, moved with the knob still held. Meanwhile an outline
	-- shows the size it would take.
	panel.size = group:Slider(panel, P.SIZE, 50, 200, 5,
		function() return asked or Size() end,
		function(v)
			asked = v
			if piece then Act.Outline(piece, Act.Base(piece) * v / 100) end
		end,
		{ width = wide, format = function(v) return v .. "%" end, settle = function(v)
			asked = nil
			Act.Outline(nil)
			if piece and v ~= Size() then Act.SetScale(piece, Act.Base(piece) * v / 100) end
		end })

	-- Stuck to another piece: where, how far along that side as a number you can type, and Let go.
	local stuck = CreateFrame("Frame", nil, panel)
	stuck:SetSize(wide, P.ROW)
	stuck.label = UI.Text(stuck, "", UI.TYPE.body, false, C.text)
	stuck.label:SetPoint("LEFT")
	stuck.label:SetJustifyH("LEFT")
	stuck.label:SetWordWrap(false)
	stuck.field = UI.Input(stuck, nil,
		function() return tostring(stuck.along or 0) end,
		function(text)
			local n = tonumber(text)
			if n and piece and HUD.StickAt then HUD.StickAt(piece, n) end
			Panel.Refresh()
		end, { width = P.FIELD, maxLetters = 5 })
	stuck.field:SetHeight(P.BUTTON)
	stuck.field.box:SetHeight(P.BUTTON)
	stuck.field.box:SetTextInsets(4, 4, 0, 0)
	stuck.field.box:SetJustifyH("CENTER")
	stuck.field:SetPoint("RIGHT")
	stuck.free = Button(stuck, "free", P.LET_GO, nil, function()
		if not piece then return end
		HUD.Dock(piece, false)
		if HUD.Undo then HUD.Undo.Note(piece, "moved") end
		Panel.Refresh()
	end)
	stuck.free:SetPoint("RIGHT", stuck.field, "LEFT", -P.GAP, 0)
	Panel.stuck = stuck

	-- Match size: one way or both, then a click on the piece to match.
	local match = CreateFrame("Frame", nil, panel)
	match:SetSize(wide, P.ROW)
	match.label = UI.Text(match, P.MATCH, UI.TYPE.body, false, C.text)
	match.label:SetPoint("LEFT")
	match.ways = UI.Segmented(match, { "Width", "Height", "Both" },
		function()
			local from, what = nil, nil
			if HUD.Match then from, what = HUD.Match.Now() end
			if not from then return false end
			return what == "w" and 1 or what == "h" and 2 or 3
		end,
		function(index)
			local tool = HUD.Match
			if not (tool and piece) then return end
			local from, what = tool.Now()
			if from and what == WAYS[index] then
				tool.End()
			elseif Refused(piece, true) then
				Say(Refused(piece, true), true)
				match.ways:Refresh()
			else
				tool.Begin(piece, WAYS[index])
			end
		end,
		{ width = P.MOST, height = P.BUTTON, again = function() return true end })
	match.ways:SetPoint("RIGHT")
	function match:Refresh() self.ways:Refresh() end
	panel.match = match
	Panel.match = match.ways

	-- A piece that can be switched off (its box's `switch`): on or off.
	panel.on = group:SwitchRow(panel, "On",
		function() return piece ~= nil and piece.switch ~= nil and piece.switch.get() == true end,
		function(on)
			if not (piece and piece.switch) then return end
			piece.switch.set(on)
			HUD.Switched(piece)
			if HUD.Undo then HUD.Undo.Note(piece) end
		end,
		{ desc = "When off, it's hidden in play and shows grey here.", width = wide, height = P.CHECK, size = UI.TYPE.body })
	-- Center and Reset: a word and its ways, each way a button.
	local function Ways(label, ways, act)
		local row = CreateFrame("Frame", nil, panel)
		row:SetSize(wide, P.ROW)
		row.label = UI.Text(row, label, UI.TYPE.body, false, C.text)
		row.label:SetPoint("LEFT")
		row.ways = UI.Segmented(row, ways, function() return false end,
			function(index)
				if piece then act(piece, index) end
				row.ways:Refresh()
			end,
			{ width = P.MOST, height = P.BUTTON, again = function() return true end })
		row.ways:SetPoint("RIGHT")
		return row
	end
	panel.center = Ways(P.CENTER, { "Across", "Up and down" }, function(box, index) Panel.Center(box, index == 1) end)
	panel.back = Ways(P.BACK_TO, { "Place", "Size" }, function(box, index) Panel.Reset(box, index == 1 and "place" or "size") end)

	-- The foot: Reset and its menu from the left, More settings at the right edge.
	local foot = CreateFrame("Frame", nil, panel)
	foot:SetSize(wide, P.BUTTON)
	panel.reset = Button(foot, "reset", P.RESET, nil, function() Panel.Reset(piece) end)
	panel.reset:SetPoint("LEFT")
	panel.more = Button(foot, "menu", P.MENU, nil, function()
		if piece then Act.Menu(piece, panel.more) end
	end)
	panel.more:SetPoint("LEFT", panel.reset, "RIGHT", P.GAP, 0)
	panel.door = Button(foot, "door", P.MORE, nil, function()
		local to = piece and Door(piece)
		if not to then return end
		-- (Leaving asks first when something waits: the room opens once Edit Mode has closed.)
		local function Open() Settings.Show(to) end
		if HUD.IsAlongside() or not (HUD.Bar and HUD.Bar.Leave) then
			Open()
		else
			HUD.Bar.Leave(Open)
		end
	end)
	panel.door:SetPoint("RIGHT")
	panel.foot = foot
end

-- A quiet heading: a rule, and a word or two under it.
local function Heading(words)
	local head = panel.heads[words]
	if not head then
		head = CreateFrame("Frame", nil, panel)
		head:SetSize(P.WIDE - 2 * P.PAD, P.SECT.tall)
		head.rule = head:CreateTexture(nil, "ARTWORK")
		head.rule:SetColorTexture(1, 1, 1, 1)
		head.rule:SetHeight(1)
		head.rule:SetPoint("TOPLEFT")
		head.rule:SetPoint("TOPRIGHT")
		UI.Paint(head.rule, C.border, P.SECT.rule)
		head.words = UI.Text(head, words, UI.TYPE.body, true, C.dim)
		head.words:SetPoint("BOTTOMLEFT", 0, 4)
		panel.heads[words] = head
	end
	return head
end

local shown = {}   -- the settings' rows in the panel now
Panel.shown, Panel.notes, Panel.buttons = shown, notes, buttons

-- The piece's settings: the game's rows, then ours, made on `parent` and each stood by put(widget, height).
-- before() is told as the rows on when it shows begin.
local function Lay(box, parent, put, width, before)
	wipe(shown)
	local game = Game(box)
	local rows = Panel.Rows(box)
	local theirs = Theirs()
	local fixed = game and theirs.Fixed()
	local last = 0   -- the last of the game's rows
	for i, spec in ipairs(rows) do
		if spec.game then last = i end
	end
	if fixed and last > 0 then
		put(Note(parent, P.PRESET, width, C.alert))
		-- (Whoever keeps the layouts makes one of this preset: the rail's own way, unless another is given.)
		local new = Panel.NewLayout or (Shy.Layouts and HUD.Bar and HUD.Bar.OwnLayout)
		if new then
			put(Button(parent, "new", P.NEW, width, function()
				local make = Panel.NewLayout or HUD.Bar.OwnLayout
				make(piece)
			end), P.BUTTON)
		end
	end
	local needs = {}
	for i, spec in ipairs(rows) do
		local id = box.id .. "/" .. tostring(spec.key)
		local row = made[id]
		if row and row.kind ~= spec.kind then row = nil end
		if not row then
			row = Make(parent, spec)
			row.kind = spec.kind
			made[id] = row
		end
		row:SetParent(parent)
		row.spec = spec
		row.need = Need(row)
		row.room = Room(row, width)
		-- (A switch stands at the right end whatever the column: it sets no field's width.)
		if not spec.instead and spec.kind ~= "toggle" then needs[#needs + 1] = row end
		shown[i] = row
	end
	local column = Column(needs, width)
	local chromeBegun, showsBegun = false, false
	for i, row in ipairs(shown) do
		if row.spec.chrome and not chromeBegun then
			chromeBegun = true
			if before then before("chrome") end
		elseif row.spec.shows and not showsBegun then
			showsBegun = true
			if before then before("shows") end
		end
		put(row, Look(row, width, column))
		-- One quiet line, only when true: a setting of the game's waits for Done.
		if i == last and not fixed and theirs.Unsaved(box) > 0 then put(Note(parent, P.ON_SAVE, width)) end
	end
end
Panel.Lay = Lay

-- Where the panel stands for a piece: beside it, on open ground. Each side is tried, the side with more room
-- first, kept on the screen, and the one that covers the least of what is up is taken: the other pieces, the named
-- places waiting for theirs, and the rail (never the piece itself, where any side clears it). Returns the panel's
-- left and top in UIParent's units, and the side; nil where the piece can't be measured.
local SPOT = { GAP = 12 }
local function Covered(box, left, bottom, width, height)
	local area = 0
	local function Over(l, b, w, h)
		local across = math.min(left + width, l + w) - math.max(left, l)
		local up = math.min(bottom + height, b + h) - math.max(bottom, b)
		if across > 0 and up > 0 then area = area + across * up end
	end
	HUD.Each(function(other)
		if other == box or other.window or not Act.Showing(other) then return end
		local l, b, w, h = Act.Rect(Act.Face(other))
		if l then Over(l, b, w, h) end
	end)
	local bar = HUD.Bar
	if bar and bar.at and bar.Size and bar.frame:IsShown() then
		local w, h = bar.Size()
		Over(bar.at[1] - w / 2, bar.at[2] - h, w, h)
	end
	return area
end
-- (Whether a rect lies over the piece's face.)
local function OnPiece(box, left, top, width, height)
	local l, b, w, h = Act.Rect(Act.Face(box))
	if not l then return false end
	local across = math.min(left + width, l + w) - math.max(left, l)
	local up = math.min(top, b + h) - math.max(top - height, b)
	return across > 0.5 and up > 0.5
end
-- `near`: where it stood ({ x, top }): of two sides as open, the nearer to it.
function Panel.Spot(box, width, height, near)
	local l, b, w, h = Act.Rect(Act.Face(box))
	if not l then return nil end
	local sw, sh, gap = UIParent:GetWidth(), UIParent:GetHeight(), SPOT.GAP
	local top = b + h
	local right, left = { l + w + gap, top, "RIGHT" }, { l - gap - width, top, "LEFT" }
	local above, below = { l, top + gap + height, "TOP" }, { l, b - gap, "BOTTOM" }
	local sides = l + w / 2 < sw / 2 and { right, left, above, below } or { left, right, above, below }
	local scale = UIParent:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	cx, cy = cx / scale, cy / scale
	local best, least, far
	for _, side in ipairs(sides) do
		local x = math.max(0, math.min(side[1], sw - width))
		local y = math.max(height, math.min(side[2], sh))
		local over = Covered(box, x, y - height, width, height)
		-- (Pushed back onto the piece by the screen's edge: the worst of all. Under the mouse: next to it.)
		if OnPiece(box, x, y, width, height) then over = over + 2 * sw * sh end
		if cx >= x and cx <= x + width and cy >= y - height and cy <= y then over = over + sw * sh end
		local off = near and (x - near.x) ^ 2 + (y - near.top) ^ 2 or 0
		if not least or over < least or (over == least and off < far) then best, least, far = { x, y, side[3] }, over, off end
	end
	return best[1], best[2], best[3]
end

-- It stays where it stood for this piece, kept on the screen, unless the piece now lies there: then, and for
-- another piece, it stands beside the piece anew. Returns whether it stands somewhere new.
local function Stand()
	local width, height = panel:GetWidth(), panel:GetHeight()
	local x, top
	if stood.piece == piece and stood.x then
		x = math.max(0, math.min(stood.x, UIParent:GetWidth() - width))
		top = math.max(height, math.min(stood.top, UIParent:GetHeight()))
		if OnPiece(piece, x, top, width, height) then x, top = nil, nil end
	end
	local anew = x == nil
	if anew then x, top = Panel.Spot(piece, width, height, stood.piece == piece and stood.x and stood or nil) end
	panel:ClearAllPoints()
	if x then
		panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, top)
	else
		panel:SetPoint("CENTER")
	end
	stood.piece, stood.x, stood.top = piece, x, top
	return anew
end

-- A row of the panel's own: its name at the left and `last` at its right edge, `right` wide with what stands before
-- it. Its name goes over them where the two can't share the line. Returns the row's height.
local function Shared(row, last, right, width)
	local under = math.ceil(row.label:GetUnboundedStringWidth() or 0) + P.GAP + right > width
	if row.under ~= under then
		row.under = under
		row.label:ClearAllPoints()
		last:ClearAllPoints()
		if under then
			row.label:SetPoint("LEFT", row, "TOPLEFT", 0, -P.OVER / 2)
			last:SetPoint("BOTTOMRIGHT", 0, (P.ROW - last:GetHeight()) / 2)
		else
			row.label:SetPoint("LEFT")
			last:SetPoint("RIGHT")
		end
	end
	local tall = under and (P.OVER + P.ROW) or P.ROW
	row:SetHeight(tall)
	return tall
end

-- The panel laid out for `piece`: only what applies to it, in the one order. Its rows go down one column; where
-- that would pass the screen's height they go on in the next, and the panel is that much wider.
local function Fill()
	local box = piece
	local body = UI.Body(panel)
	local _, top, _, bottom = UI.BodyIn(panel)
	local wide = P.WIDE - 2 * P.PAD
	local first = -(max(UI.HEAD_STRIP, panel.head:GetHeight() - top) + P.TOP)
	local x, y = P.PAD, first
	local columns, deepest = 1, 0
	-- (How far down a column may go: the screen's height less the room kept clear, the look's edge and the foot.)
	local most = UIParent:GetHeight() - 2 * P.ROOM - top - bottom - (P.SECT.over + P.BUTTON + P.PAD)
	local heading
	local function Put(widget, height, gap)
		local need = height + (heading and P.SECT.over + P.SECT.tall or 0)
		if y < first and need - y > most then
			deepest = max(deepest, -y)
			columns = columns + 1
			x, y = x + P.WIDE, first
		end
		if heading then
			local head = Heading(heading)
			heading = nil
			y = y - P.SECT.over
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
			head:Show()
			y = y - P.SECT.tall
		end
		widget:ClearAllPoints()
		widget:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
		widget:Show()
		y = y - height - (gap or P.STEP)
	end
	local function Before(words) heading = words end

	panel.title:SetText(box.title or "")
	if asked then   -- a size the last piece's knob was left at: this piece never asked for it
		asked = nil
		Act.Outline(nil)
	end
	for _, head in pairs(panel.heads) do head:Hide() end
	for _, row in pairs(made) do row:Hide() end
	for _, note in pairs(notes) do note:Hide() end
	for key, button in pairs(buttons) do
		if key == "new" then button:Hide() end
	end
	for _, check in pairs(panel.parts) do check:Hide() end
	for _, widget in ipairs(panel.extras) do widget:Hide() end
	wipe(panel.extras)

	-- Where it stands, and how big it is.
	-- (One that only scales has no width of its own to type: its Size says it whole.)
	-- (A piece that places itself off another, its `place`, has no number of its own to type or centre.)
	local placed = Stands(box) ~= nil and not box.placeFn
	local how = placed and HUD.SizeHow ~= nil and HUD.SizeHow(box) or nil
	local sized = how ~= nil
	local typed = sized and how ~= "scale"
	panel.pairs[1]:SetShown(placed)
	panel.pairs[2]:SetShown(typed)
	if placed then Put(panel.pairs[1], P.ROW) end
	if typed then Put(panel.pairs[2], P.ROW) end
	-- (A piece with sizes of its own, ownSize, lays its own among its settings.)
	local scales = Act.Scalable(box) and not box.ownSize
	panel.size:SetShown(scales)
	if scales then Put(panel.size, P.KNOB) end

	local where, along = Panel.Stuck(box)
	Panel.stuck:SetShown(where ~= nil)
	if where then
		Panel.stuck.along = along
		Panel.stuck.label:SetText(where)
		Panel.stuck.field:Refresh()
		Put(Panel.stuck, Shared(Panel.stuck, Panel.stuck.field, P.FIELD + P.GAP + Panel.stuck.free:GetWidth(), wide))
	end

	local matches = sized and HUD.Match ~= nil
	panel.match:SetShown(matches)
	if matches then Put(panel.match, Shared(panel.match, panel.match.ways, panel.match.ways:GetWidth(), wide)) end
	-- (Placed by number, it can be centred; one of the game's that Edit Mode holds fixed can't.)
	panel.center:SetShown(placed)
	if placed then Put(panel.center, Shared(panel.center, panel.center.ways, panel.center.ways:GetWidth(), wide)) end
	Put(panel.back, Shared(panel.back, panel.back.ways, panel.back.ways:GetWidth(), wide))

	-- Its settings: On, the pieces it leads that can be switched off, the game's and ours, what its owner lays.
	Before(P.SETTINGS)
	panel.on:SetShown(box.switch ~= nil)
	if box.switch then Put(panel.on, P.CHECK) end
	HUD.Each(function(part)
		if part.leader ~= box or not part.switch then return end
		local check = panel.parts[part]
		if not check then
			check = group:SwitchRow(panel, part.title,
				function() return part.switch.get() == true end,
				function(on)
					part.switch.set(on)
					HUD.Switched(part)
					if HUD.Undo then HUD.Undo.Note(part) end
				end,
				{ desc = part.switch.hint, width = wide, height = P.CHECK, size = UI.TYPE.body })
			panel.parts[part] = check
		end
		Put(check, P.CHECK)
	end)
	local function Extra(widget, height)
		panel.extras[#panel.extras + 1] = widget
		Put(widget, height, 6)
	end
	-- (The opacity and "when it shows" rows come last: what its owner lays stands before them.)
	local chromeRows, late, phase = {}, {}, nil
	Lay(box, panel, function(widget, height)
		if phase == "shows" then
			late[#late + 1] = { widget, height }
		elseif phase == "chrome" then
			chromeRows[#chromeRows + 1] = { widget, height }
		else
			Put(widget, height)
		end
	end, wide, function(kind) phase = kind or "shows" end)
	if box.panel then box.panel(panel, Extra, group, wide) end
	HUD.Each(function(part)
		if part.leader == box and part.panel then part.panel(panel, Extra, group, wide) end
	end)
	if #chromeRows > 0 then
		Before(P.APPEARANCE)
		for _, each in ipairs(chromeRows) do Put(each[1], each[2]) end
	end
	if #late > 0 then
		Before(P.SHOWS)
		for _, each in ipairs(late) do Put(each[1], each[2]) end
	end
	heading = nil

	-- The foot.
	local menu, door = box.menu ~= nil, Door(box) ~= nil
	panel.more:SetShown(menu)
	panel.door:SetShown(door)
	panel.reset:SetUsable(Refused(box) == nil)
	-- (Under the deepest column, across the first.)
	y = -max(deepest, -y) - P.SECT.over
	panel.foot:ClearAllPoints()
	panel.foot:SetPoint("TOPLEFT", body, "TOPLEFT", P.PAD, y)
	panel.foot:Show()
	y = y - P.BUTTON

	Panel.columns = columns
	UI.BodyFit(panel, P.WIDE * columns, -y + P.PAD)
	group:Refresh()
	Panel.Numbers()
	return Stand()
end

local function Up()
	return panel ~= nil and panel:IsShown() and piece ~= nil
end

-- The panel up for the picked piece: filled, and where it belongs. It fades in as it comes up and as it goes to
-- stand somewhere else; it never pops.
local function Bring()
	if not panel then Build() end
	local was = panel:IsShown()
	panel:Show()
	if Fill() or not was then UI.FadeIn(panel, P.FADE) end
end

-- The panel closes. Its piece stays picked.
function HUD.OnShut()
	open, away = false, false
	if panel then
		LetGo()
		panel:Hide()
	end
end

-- Picked: no more. A pick opens nothing, and the panel is never up for a piece that isn't the picked one.
function HUD.OnSelect(box)
	if box == piece then return end
	if panel then LetGo() end
	piece = box
	Panel.piece = box
	if open or (panel and panel:IsShown()) then HUD.OnShut() end
end

-- The panel is asked for on the picked piece (the core decides: a right click, a double click, its Settings).
function HUD.OnOpen(box)
	box = box or piece
	if not box then return end
	if box ~= piece then
		if panel then LetGo() end
		piece = box
		Panel.piece = box
	end
	open, away = true, false
	Bring()
end

-- Asked for from here, and closed from here (its cross): the core is told, and it calls back.
function Panel.Open(box)
	if box and box ~= Act.Selected() then Act.Select(box) end
	HUD.WantPanel(true)
end
function Panel.Close()
	HUD.WantPanel(false)
	if open then HUD.OnShut() end
end

function Panel.Refresh()
	if Up() then Fill() end
end

-- A switch's setting changed elsewhere (its addon's options): the panel's "On" follows.
Shy:On("SHY_SWITCH", function(id)
	if not Up() then return end
	local box = id and HUD.Find(id)
	if id == nil or piece.id == id or (box and box.leader == piece) then group:Refresh() end
end)

Shy:On("SHY_HUD_MOVING", function()
	if panel and panel:IsShown() then
		away = true
		panel:Hide()
	end
end)

Shy:On("SHY_HUD_MOVED", function(box)
	if away and open and piece and not HUD.InHand() then
		away = false
		Bring()
		return
	end
	if Up() and box == piece then
		group:Refresh()
		Panel.Numbers()
		Stand()
	end
end)

Shy:On("SHY_HUD_MATCH", function()
	if Up() then panel.match:Refresh() end
end)

-- Edit Mode opened or closed: the panel starts closed, and where it stood is forgotten.
Shy:On("SHY_HUD_LAYOUT", function(on)
	open, away = false, false
	stood.piece, stood.x, stood.top = nil, nil, nil
	if panel then
		if not on then LetGo() end
		panel:Hide()
	end
end)

-- Anything that changes a setting somewhere else: the panel is written again, once, a frame on.
local soon = false
local function Soon()
	if soon or not Up() then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		Panel.Refresh()
	end)
end
Shy:On("SHY_HUD_THEIRS", Soon)
Shy:On("SHY_SETTING", Soon)
Shy:On("SHY_HUD_PENDING", Soon)
Shy:On("SHY_HUD_UNDO", Soon)
