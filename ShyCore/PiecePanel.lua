-- The panel beside a selected piece in Edit Mode: its position, size and settings.
--
-- HUD.lua decides when it opens (right click, double click, the piece's Settings button) and calls HUD.OnOpen, OnShut
-- and OnSelect here. It hides during a drag and comes back after. From top to bottom, each only where it applies:
--   the piece's name and a close button
--   for a part of a group (HUD.SetPart): Separate, the way to the group's panel, and Put all back
--   its position and size as numbers, and a Size slider if it scales. Not for a joined part
--   the piece it's stuck to, how far along that side, and Let go
--   Match size, Center, and Reset for the place or the size
--   for a group, its parts: a click on a name opens that part's panel, the arrows change the order, the switch shows it
--   Settings, Background & borders, When it shows
--   Reset, Menu, More settings
--
-- A piece of the game's lists every setting the game's Edit Mode has for it (Theirs.lua). Those wait for Done, shown in
-- gold, and can't be changed on one of the game's presets. A piece of ours lists the settings its addon marked with
-- `piece = "<id>"` (or a list of ids). Those apply at once, as in the Settings window, and only its position and size
-- wait for Done. A piece of the game's can have both.
--
-- A row is a name on the left and a control on the right, all in one column (Column). A name or a choice too long for
-- that puts the control on a second line (`under`). Rows that don't fit the screen's height go on in another column.
--
--   Shy.HUD.Panel.Open(box)                selects a piece and opens its panel
--   Shy.HUD.Panel.Close()                  leaves the piece selected
--   Shy.HUD.Panel.Wanted() -> bool         whether it's open, or hidden only for a drag
--   Shy.HUD.Panel.Rows(box) -> { row }     the settings it lists for a piece, in order. A row has:
--                                          key, label, kind ("toggle", "slider", "choice"), get(), set(v), changed(),
--                                          reset(), unsaved(), enabled() -> bool, why. A slider has min, max, step and
--                                          format, a choice has items. `instead` is text to show in place of a control
--   Shy.HUD.Panel.Refresh()                call after a setting changed somewhere else
--   Shy.HUD.Panel.Reset(box, what)         resets "place", "size", or both
--   box.panel = function(panel, Put, group, width)   lets a piece's owner add controls: Put(widget, height)
local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local core = Shy.core
local Act = HUD.Act
local C = UI.colors
local Settings = Shy.Settings
local floor, abs, max = math.floor, math.abs, math.max

-- Sizes and text.
--   TOP          space under the header
--   STEP         space between rows
--   ROW, OVER    a row's height, and the extra height when its name is above the control
--   GAP          between a name and its control
--   LEAST, MOST  a control's narrowest width, and its normal one
--   FIELD, NUM   width of a number box, for the stuck row and for position and size
--   HALF         half the space between two boxes on a row
--   IN           a dropdown's text inset
--   EDGE, MIDDLE names of the position boxes: by the edge a number is measured from, or by the direction if it is measured
--                from the middle of the screen
--   ROOM         space kept free above and below the panel
--   SECT         a heading: the space above it, its height, its line's alpha
--   PART         a row of the Parts list: the width of an arrow, its glyph, and the gap between the controls
local P = { WIDE = 300, PAD = 12, TOP = 10, STEP = 2, ROW = 26, OVER = 18, GAP = 8, LEAST = 110, MOST = 170, NOTE = 12, BUTTON = 22,
	IN = 9, ROOM = 16, FADE = UI.MOTION.quick,
	BACK = 14, BACK_GAP = 4, FIELD = 46, NUM = 38, HALF = 6, KNOB = 38, CHECK = 20, SECT = { over = 6, tall = 22, rule = 0.7 },
	SETTINGS = "Settings", APPEARANCE = "Background & borders", SHOWS = "When it shows", SHOWN = "Show", ON_SAVE = "You'll see this when you press Done.",
	PRESET = "The game's presets can't be changed. Make a layout of your own first.",
	SIZES = "Sized by ", NEW = "New layout", MORE = "More settings", RESET = "Reset", MENU = "Menu",
	PARTS = "Parts", PART = { arrow = 20, glyph = 7, gap = 4 }, APART = "Separate", ALL_BACK = "Put all back", TO_GROUP = "All parts",
	WAITS = "These show when you press Done.", ON_PAD = "Use a mouse and keyboard to change the rest.",
	MATCH = "Match size", LET_GO = "Let go", SIZE = "Size", CENTER = "Center", BACK_TO = "Reset", NONE = {},
	EDGE = { LEFT = "From left", RIGHT = "From right", TOP = "From top", BOTTOM = "From bottom" },
	MIDDLE = { x = "Across", y = "Up and down" } }
local Panel = { P = P }
HUD.Panel = Panel

local panel, group, piece
local away = false   -- hidden during a drag
local open = false
function Panel.Wanted() return open end
local stood = {}   -- its last position: x and top, for `piece`

local function Whole(v) return floor(v + 0.5) end
local function Theirs() return HUD.Theirs end
local function Say(...)
	if HUD.Bar and HUD.Bar.Say then HUD.Bar.Say(...) end
end

-- Whether the game's Edit Mode handles this piece.
local function Game(box)
	return box.foreign ~= nil and box.foreign.system ~= nil and Theirs() ~= nil
end

-- Whether a part's game settings are left out. In gamepad mode, saving one would need a reload (HUD.SaveLayouts).
local function OnPad(box)
	return Game(box) and HUD.PartOf(box) ~= nil and HUD.PadHolds()
end

---------------------------------------------------------------------------
-- The rows
---------------------------------------------------------------------------

-- Whether a setting's `piece` names this piece.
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

-- Makes a row from an entry of Shy.Settings. `shows` is explained in Settings.lua.
local function Ours(m, label)
	local e = m.e
	local row = { key = e.key or e.id, label = label or m.label, kind = m.kind, entry = m }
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

-- Returns the settings for a piece: { { m, addon, slot } }, or nil. slot is 1 for when it shows ("shows:<id>"), 2 for
-- its opacity while resting ("rest:<id>"), nil for the rest. Settings.Groups() returns a new table when settings
-- change, so this is read again only then.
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

-- Returns the settings for a box, like MarkedFor. A game frame's id is "game.<frame name>" until an addon adopts the frame
-- under another id. Settings marked for the first id are added after those for the current one, each only once. When it
-- shows (slots 1 and 2) is read from the current id alone.
local function MarksOf(box)
	local list = MarkedFor(box.id)
	local name = box.foreign and box.foreign:GetName()
	local first = name and "game." .. name
	local more = first and first ~= box.id and MarkedFor(first)
	if not more then return list end
	local all, listed = {}, {}
	for _, at in ipairs(list or P.NONE) do
		all[#all + 1] = at
		listed[at.m] = true
	end
	for _, at in ipairs(more) do
		if not at.slot and not listed[at.m] then all[#all + 1] = at end
	end
	return all
end

-- Returns our rows for a piece, and the first addon that has one. The rows about when it shows come last (row.shows).
local function OursRows(box)
	local rows, shows, teller = {}, {}, nil
	for _, at in ipairs(MarksOf(box) or P.NONE) do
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

-- Returns the addon More settings opens: the piece's addon, or for a Blizzard frame the one with a row for it. nil
-- if there's none.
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

-- The game's rows (row.game), ours, backgrounds, borders and opacity, then when it shows.
function Panel.Rows(box)
	if not box then return {} end
	local rows = {}
	if Game(box) and not OnPad(box) then
		rows = Theirs().Rows(box)
		local fixed = Theirs().Fixed()
		-- When we size a piece, the game's size setting does nothing, so its row says so instead.
		local _, sized = Panel.Decides(box)
		local sizes = sized and Theirs().Sizes and Theirs().Sizes(box.foreign.system) or nil
		for _, row in ipairs(rows) do
			row.game = true
			local info = row.info
			local setting = info and info.isCompositeNumberSetting and info.compositeNumberHundredsSetting or row.key
			if sizes and sizes[setting] then
				row.instead = P.SIZES .. Shy.Brand.Plain()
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

-- The row for whether a docked group shares one background, or nil if this piece isn't in one.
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

-- Whether we place, and whether we size, a piece of the game's. The game's settings for that do nothing then.
function Panel.Decides(box)
	if not (box and box.foreign) then return false, false end
	return HUD.Decides(box)
end

-- Returns what a piece is stuck to in words ("Under Meter") and how far along that side, or nil.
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

local made = {}    -- piece id .. "/" .. key -> row
local notes = {}   -- text -> note

-- Returns whether a row can be changed, and maybe why not.
local function Usable(row)
	local spec = row.spec
	if not spec then return false end
	if not spec.enabled then return true end
	local ok, why = spec.enabled()
	return ok ~= false, why
end

-- Returns how wide a dropdown must be to show its longest choice.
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

-- Styles a dropdown like those on Edit Mode's bar.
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
		return UI.Switch(row, spec.label or "", function() return Get() == true end, function(on) row.spec.set(on) end, { enabled = Can })
	elseif spec.kind == "slider" then
		-- The value applies when you let go, because applying it can move this panel. Until then it's in row.asked.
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

-- Makes a row without its control (see Look).
local function Make(parent, spec)
	local row = CreateFrame("Frame", nil, parent)
	row.spec = spec
	row.controls = {}   -- by width, or "switch"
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
	row:SetScript("OnEnter", function(self)
		if self.why then UI.Tip(self, self.why) end
	end)
	row:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	return row
end

-- Returns the width a row's name takes, with its reset arrow and gap.
local function Need(row)
	local spec = row.spec
	row.label:SetText(spec.label or "")
	return math.ceil(row.label:GetStringWidth() or 0) + P.BACK_GAP + P.BACK + P.GAP
end

-- Returns the least width a row's control needs.
local function Room(row, width)
	if row.spec.kind == "toggle" then return UI.SWITCH.W end
	if row.spec.kind ~= "choice" then return P.LEAST end
	return max(P.LEAST, math.min(Longest(row.spec), width))
end

-- Returns one width for every control, so their left edges line up: P.MOST, or wider for a long choice, but no wider
-- than the longest name leaves room for. Rows that will put their control on a second line aren't counted.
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

-- Updates and lays out a row `width` wide with its control `column` wide. Returns its height.
local function Look(row, width, column)
	local spec = row.spec
	local instead = spec.instead
	local toggle = spec.kind == "toggle" and not instead
	local need = row.need or 0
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
	-- The control goes on a second line if the name leaves too little room, or if it's wider than the column.
	local under = width - need < room or (not toggle and not instead and room > column)
	local wide = under and width or instead and max(column, room) or column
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

-- Whether a laid out row shows its whole name.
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

-- Without a width, a button fits its text.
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
-- Position and size as numbers
---------------------------------------------------------------------------

-- Returns a piece's place as numbers: across, x, up, y, width, height. nil if it can't be measured.
-- across is the screen edge it's nearest ("LEFT", "RIGHT") or "CENTER", and x is the distance from there: inward from
-- an edge, to the right from the center. up and y are the same ("BOTTOM", "TOP", "CENTER"), with y up from the center.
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

-- Returns why a piece can't be moved now (or resized, with `sizing`), or nil if it can.
local function Refused(box, sizing)
	if Act.Busy(box) then return "Not in a fight" end
	if sizing and not (HUD.SizeHow and HUD.SizeHow(box)) then
		return box.editMode and "Sized in Edit Mode" or box.ownSize and "Size it in its settings" or "It has one size"
	end
	return nil
end
Panel.Refused = Refused

-- Moves a piece to a typed number. way: "x" or "y", measured as in Stands. This unsticks it from another piece.
local function PlaceAt(box, way, value)
	local across, x, up, y = Stands(box)
	if not across or Refused(box) then return end
	if way == "x" then x = value else y = value end
	Act.Undock(box)   -- before measuring: a piece as wide as its host gets its normal width back
	local fl, fb, w, h = Act.Rect(Act.Face(box))
	local bl, bb = Act.Rect(box)
	if not (fl and bl) then return end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local left = across == "LEFT" and x or across == "RIGHT" and sw - x - w or sw / 2 + x - w / 2
	local bottom = up == "BOTTOM" and y or up == "TOP" and sh - y - h or sh / 2 + y - h / 2
	Act.Place(box, bl + left - fl, bb + bottom - fb)
	Act.Remember(box)
end

-- way: "w" or "h". A piece that only scales changes both, and the message says what it became.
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

-- The four number boxes. read(box) returns the number, write(box, number) applies it.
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
			-- f.box is the piece selected when you started typing. Another may be selected by now.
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
	-- Losing focus applies the number.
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

-- Updates the numbers and their labels. A box you're typing in keeps its text.
function Panel.Numbers()
	if not (panel and panel:IsShown() and piece) then return end
	local across, _, up = Stands(piece)
	for _, f in ipairs(fields) do
		f.label:SetText(f.way == "x" and (P.EDGE[across] or P.MIDDLE.x) or f.way == "y" and (P.EDGE[up] or P.MIDDLE.y) or f.way == "w" and "Width" or "Height")
		f.input:Refresh()
	end
	if panel.match then panel.match:Refresh() end
end

-- Stops typing without applying the number.
local function LetGo()
	for _, f in ipairs(fields) do
		if f.input.box:HasFocus() then
			f.box = nil
			f.input.box:SetText(f.input.box.was or "")
			f.input.box:ClearFocus()
		end
	end
end

-- what: "place", "size" or nil for both. One undo step.
function Panel.Reset(box, what)
	if not box or Refused(box) then return end
	if what ~= "size" then
		local theirs, decides = Theirs(), Panel.Decides(box)
		if Game(box) and not decides and not theirs.Fixed() then
			theirs.ResetPlace(box)
		elseif decides or not (box.editMode and box.generic) then
			-- A game frame that Shy places, such as the bag bar in ShyDock's menu, goes back there.
			Act.ResetPosition(box)
			-- Docks it again if the layout does.
			local docks = HUD.Docks
			if docks and docks.ResetPiece then docks.ResetPiece(box) end
		end
	end
	if what ~= "place" then Act.ResetScale(box) end
	if HUD.Undo then HUD.Undo.Note(box, "reset") end
	Panel.Refresh()
	-- For owners with more to reset, such as an info bar's plugins.
	Shy:Fire("SHY_HUD_RESET", box, what)
end

-- Centers a piece, horizontally if `across`, vertically if not. This unsticks it.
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

-- The Size slider's value during a drag, in percent of the piece's normal size. It applies when you let go.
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
	panel:SetFrameLevel(300)   -- over Edit Mode's settings
	if Shy.Layers then Shy.Layers.Put(panel, "dialog", 300) end
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	panel:Hide()
	panel.head = UI.Head(panel, { title = "", close = function() Panel.Close() end })
	panel.title = panel.head.title
	panel.extras = {}   -- widgets from box.panel in the last Fill
	panel.parts = {}    -- box -> its switch, for pieces that belong to this one (HUD.Lead)
	panel.heads = {}    -- text -> heading
	group = UI.Group()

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

	-- An outline shows the new size during the drag. Applying it then would move this panel under the mouse.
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

	-- The row for the piece it's stuck to. stuck.along: how far along that side.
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

	-- Match size (Match.lua): pick one, then click the piece to copy from. A second click cancels.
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

	Panel.BuildParts(wide)

	panel.on = group:SwitchRow(panel, "On",
		function() return piece ~= nil and piece.switch ~= nil and piece.switch.get() == true end,
		function(on)
			if not (piece and piece.switch) then return end
			piece.switch.set(on)
			HUD.Switched(piece)
			if HUD.Undo then HUD.Undo.Note(piece) end
		end,
		{ desc = "When off, it's hidden in play and shows grey here.", width = wide, height = P.CHECK, size = UI.TYPE.body })
	-- A label and a few buttons. act(piece, index) runs on a click.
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
		-- Edit Mode closes first, and asks if there are unsaved changes.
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

---------------------------------------------------------------------------
-- A group and its parts
---------------------------------------------------------------------------

-- Whether any part of a group is out.
local function AnyOut(home)
	for _, part in ipairs(home.partSet.list()) do
		if select(2, HUD.PartOf(part)) then return true end
	end
	return false
end

-- Takes a part out or puts it back, as one undo step.
function Panel.Separate(box, on)
	local home, out = HUD.PartOf(box)
	if not home or out == on or Refused(box) then return end
	if on then home.partSet.take(box) else home.partSet.back(box) end
	if HUD.Undo then HUD.Undo.Note(box, on and "separated" or "put back") end
	Panel.Refresh()
end

-- Puts every part of a group back.
function Panel.AllBack(home)
	if not AnyOut(home) or Refused(home) then return end
	if HUD.Undo then
		HUD.Undo.Note(home, "put back the parts of")
		for _, part in ipairs(home.partSet.list()) do HUD.Undo.Note(part) end
	end
	home.partSet.all()
	Panel.Refresh()
end

-- The rows of the Parts list. They are used again for any group: row.box is the part shown now.
local partRows = {}
Panel.partRows = partRows
local function PartRow(i, wide)
	local row = partRows[i]
	if row then return row end
	local size = P.PART
	row = CreateFrame("Frame", nil, panel)
	row:SetSize(wide, P.ROW)
	row.switch = UI.Switch(row, "Show", function() return row.box ~= nil and row.box.switch ~= nil and row.box.switch.get() == true end,
		function(on)
			local box = row.box
			if not (box and box.switch) then return end
			box.switch.set(on)
			HUD.Switched(box)
			if HUD.Undo then HUD.Undo.Note(box) end
		end)
	row.switch:SetPoint("RIGHT")
	row.arrows = {}
	for n, step in ipairs({ 1, -1 }) do
		local b = UI.GlyphButton(row, Shy.Skin.GLYPH.chevron, size.arrow, function()
			local box = row.box
			local home = box and HUD.PartOf(box)
			if not (home and home.partSet.move and home.partSet.move(box, step)) then return end
			if HUD.Undo then
				HUD.Undo.Note(box, "moved")
				HUD.Undo.Note(home)
			end
			Panel.Refresh()
		end, { glyph = size.glyph, tip = { step == 1 and "Move down" or "Move up" } })
		UI.Usable(b)
		b.glyph:SetRotation(step == 1 and -math.pi / 2 or math.pi / 2)
		b:SetPoint("RIGHT", row.switch, "LEFT", -(P.GAP + (n - 1) * (size.arrow + size.gap)), 0)
		b.step = step
		row.arrows[n] = b
	end
	-- In the arrows' place for a part that is out: the order means nothing for it.
	row.out = UI.Text(row, P.APART, UI.TYPE.note, false, C.dim)
	row.out:SetPoint("RIGHT", row.switch, "LEFT", -P.GAP, 0)
	row.name = CreateFrame("Button", nil, row)
	row.name:SetPoint("TOPLEFT")
	row.name:SetPoint("BOTTOMLEFT")
	row.name:SetPoint("RIGHT", row.arrows[2], "LEFT", -P.GAP, 0)
	row.name.text = UI.Text(row.name, "", UI.TYPE.body, false, C.text)
	row.name.text:SetPoint("LEFT")
	row.name.text:SetWordWrap(false)
	row.name:SetScript("OnClick", function() if row.box then Panel.Open(row.box) end end)
	row.name:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
	row.name:SetScript("OnLeave", function(self) UI.Ink(self.text, C.text) end)
	partRows[i] = row
	return row
end

-- Shows a part in a row.
local function ShowPart(row, home, box)
	row.box = box
	local _, out = HUD.PartOf(box)
	row.name.text:SetText(box.title or "")
	row.switch:SetShown(box.switch ~= nil)
	row.switch:Refresh()
	row.out:SetShown(out == true)
	for _, b in ipairs(row.arrows) do
		b:SetShown(not out and home.partSet.move ~= nil)
		if b:IsShown() then b:SetUsable(home.partSet.move(box, b.step, true) == true) end
	end
end

-- Makes the rows for a part's panel: Separate, and the buttons to its group and to put all back.
function Panel.BuildParts(wide)
	panel.apart = group:SwitchRow(panel, P.APART,
		function() return piece ~= nil and select(2, HUD.PartOf(piece)) == true end,
		function(on) if piece then Panel.Separate(piece, on) end end,
		{ desc = "You can move and size it by itself.", width = wide, height = P.CHECK, size = UI.TYPE.body,
			enabled = function() return piece ~= nil and Refused(piece) == nil end })
	local row = CreateFrame("Frame", nil, panel)
	row:SetSize(wide, P.BUTTON)
	local half = (wide - P.GAP) / 2
	row.group = Button(row, "group", P.TO_GROUP, half, function()
		local home = piece and HUD.PartOf(piece)
		if home then Panel.Open(home) end
	end)
	row.group:SetPoint("LEFT")
	row.all = Button(row, "all", P.ALL_BACK, half, function()
		local home = piece and (HUD.PartOf(piece) or rawget(piece, "partSet") and piece)
		if home then Panel.AllBack(home) end
	end)
	row.all:SetPoint("RIGHT")
	panel.home = row
end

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

local shown = {}   -- the setting rows in the panel now
Panel.shown, Panel.notes, Panel.buttons = shown, notes, buttons

-- Makes the setting rows on `parent` and hands each to put(widget, height). before("chrome") and before("shows") are
-- called ahead of the first background and border row, and the first row about when it shows.
local function Lay(box, parent, put, width, before)
	wipe(shown)
	local game = Game(box)
	local rows = Panel.Rows(box)
	local theirs = Theirs()
	local fixed = game and theirs.Fixed()
	local last = 0   -- index of the last game row
	for i, spec in ipairs(rows) do
		if spec.game then last = i end
	end
	if OnPad(box) then put(Note(parent, P.ON_PAD, width)) end
	if fixed and last > 0 then
		put(Note(parent, P.PRESET, width, C.alert))
		if Shy.Layouts and HUD.Bar and HUD.Bar.OwnLayout then
			put(Button(parent, "new", P.NEW, width, function() HUD.Bar.OwnLayout(piece) end), P.BUTTON)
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
		-- A switch has a fixed width, so it doesn't count for the column.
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
		if i == last and not fixed then
			if HUD.PartOf(box) then
				put(Note(parent, P.WAITS, width))
			elseif theirs.Unsaved(box) > 0 then
				put(Note(parent, P.ON_SAVE, width))
			end
		end
	end
end
Panel.Lay = Lay

local SPOT = { GAP = 12 }
-- Returns how much area of other visible pieces and Edit Mode's bar a rectangle would cover.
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
local function OnPiece(box, left, top, width, height)
	local l, b, w, h = Act.Rect(Act.Face(box))
	if not l then return false end
	local across = math.min(left + width, l + w) - math.max(left, l)
	local up = math.min(top, b + h) - math.max(top - height, b)
	return across > 0.5 and up > 0.5
end
-- Finds a place for the panel beside a piece: the side where it covers the least, not over the piece and not under the
-- mouse if possible. On a tie it's the side nearest to `near` ({ x, top }, its last place), or the one with more room.
-- Returns its left, its top and the side, in UIParent units. nil if the piece can't be measured.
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
		-- These outweigh anything it could cover. The piece counts most.
		if OnPiece(box, x, y, width, height) then over = over + 2 * sw * sh end
		if cx >= x and cx <= x + width and cy >= y - height and cy <= y then over = over + sw * sh end
		local off = near and (x - near.x) ^ 2 + (y - near.top) ^ 2 or 0
		if not least or over < least or (over == least and off < far) then best, least, far = { x, y, side[3] }, over, off end
	end
	return best[1], best[2], best[3]
end

-- Places the panel. It keeps its last place for the same piece, unless the piece is there now. Returns whether it had
-- to find a new one.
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

-- Lays out one of the panel's fixed rows. last: the widget at its right edge. right: the width of all its controls. The
-- name goes above them if they don't fit on one line. Returns the row's height.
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

-- Lays out the whole panel for `piece` and places it. Returns what Stand returns.
local function Fill()
	local box = piece
	local body = UI.Body(panel)
	local _, top, _, bottom = UI.BodyIn(panel)
	local wide = P.WIDE - 2 * P.PAD
	local first = -(max(UI.HEAD_STRIP, panel.head:GetHeight() - top) + P.TOP)
	local x, y = P.PAD, first
	local columns, deepest = 1, 0
	-- How tall a column may get, leaving room for the footer.
	local most = UIParent:GetHeight() - 2 * P.ROOM - top - bottom - (P.SECT.over + P.BUTTON + P.PAD)
	local heading   -- added before the next widget, so an empty section has none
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
	if asked then   -- left from a drag on the previous piece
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

	-- A joined part has no place or size of the player's, so those rows are left out.
	local home, out = HUD.PartOf(box)
	local joined = home ~= nil and not out
	panel.apart:SetShown(home ~= nil)
	panel.home:SetShown(home ~= nil)
	if home then
		Put(panel.apart, P.CHECK)
		panel.home.group:Show()
		panel.home.all:SetWidth((wide - P.GAP) / 2)
		panel.home.all:SetUsable(AnyOut(home) and Refused(home) == nil)
		Put(panel.home, P.BUTTON, P.TOP)
	end

	-- A piece that places itself (placeFn) has no position to type. One that only scales has the slider instead of a
	-- width and height.
	local placed = not joined and Stands(box) ~= nil and not box.placeFn
	local how = placed and HUD.SizeHow ~= nil and HUD.SizeHow(box) or nil
	local sized = how ~= nil
	local typed = sized and how ~= "scale"
	panel.pairs[1]:SetShown(placed)
	panel.pairs[2]:SetShown(typed)
	if placed then Put(panel.pairs[1], P.ROW) end
	if typed then Put(panel.pairs[2], P.ROW) end
	-- ownSize: the piece's addon has size settings for it.
	local scales = not joined and Act.Scalable(box) and not box.ownSize
	panel.size:SetShown(scales)
	if scales then Put(panel.size, P.KNOB) end

	local where, along
	if not joined then where, along = Panel.Stuck(box) end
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
	panel.center:SetShown(placed)
	if placed then Put(panel.center, Shared(panel.center, panel.center.ways, panel.center.ways:GetWidth(), wide)) end
	panel.back:SetShown(not joined)
	if not joined then Put(panel.back, Shared(panel.back, panel.back.ways, panel.back.ways:GetWidth(), wide)) end

	-- The parts of a group, and the button that puts them all back.
	local parts = rawget(box, "partSet")
	for _, row in ipairs(partRows) do row:Hide() end
	if parts then
		Before(P.PARTS)
		for i, part in ipairs(parts.list()) do
			local row = PartRow(i, wide)
			ShowPart(row, box, part)
			Put(row, P.ROW)
		end
		panel.home.group:Hide()
		panel.home.all:SetWidth(wide)
		panel.home.all:SetUsable(AnyOut(box) and Refused(box) == nil)
		Put(panel.home, P.BUTTON)
	end

	-- Settings, starting with the switches for this piece and for the pieces that belong to it.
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
	-- The last two sections wait until after box.panel's controls.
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

	-- The footer, below the tallest column.
	local menu, door = box.menu ~= nil, Door(box) ~= nil
	panel.more:SetShown(menu)
	panel.door:SetShown(door)
	panel.reset:SetShown(not joined)
	panel.reset:SetUsable(Refused(box) == nil)
	panel.more:ClearAllPoints()
	if joined then panel.more:SetPoint("LEFT") else panel.more:SetPoint("LEFT", panel.reset, "RIGHT", P.GAP, 0) end
	y = -max(deepest, -y) - P.SECT.over
	panel.foot:ClearAllPoints()
	panel.foot:SetPoint("TOPLEFT", body, "TOPLEFT", P.PAD, y)
	panel.foot:Show()
	y = y - P.BUTTON

	UI.BodyFit(panel, P.WIDE * columns, -y + P.PAD)
	group:Refresh()
	Panel.Numbers()
	return Stand()
end

local function Up()
	return panel ~= nil and panel:IsShown() and piece ~= nil
end

-- Shows the panel. It fades in when it appears or changes place.
local function Bring()
	if not panel then Build() end
	local was = panel:IsShown()
	panel:Show()
	if Fill() or not was then UI.FadeIn(panel, P.FADE) end
end

-- HUD.lua calls these three.
function HUD.OnShut()
	open, away = false, false
	if panel then
		LetGo()
		panel:Hide()
	end
end

-- Selecting a piece doesn't open its panel. It closes the last one's.
function HUD.OnSelect(box)
	if box == piece then return end
	if panel then LetGo() end
	piece = box
	Panel.piece = box
	if open or (panel and panel:IsShown()) then HUD.OnShut() end
end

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

-- These go through HUD.WantPanel, which calls HUD.OnOpen or HUD.OnShut.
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

-- A piece was switched on or off somewhere else.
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

-- Edit Mode opened or closed.
Shy:On("SHY_HUD_LAYOUT", function(on)
	open, away = false, false
	stood.piece, stood.x, stood.top = nil, nil, nil
	if panel then
		if not on then LetGo() end
		panel:Hide()
	end
end)

-- Refreshes once, on the next frame, after any number of these.
local soon = false
local function Soon()
	if soon or not Up() then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		Panel.Refresh()
	end)
end
Shy:On("SHY_HUD_PART", Soon)
Shy:On("SHY_HUD_THEIRS", Soon)
Shy:On("SHY_SETTING", Soon)
Shy:On("SHY_HUD_PENDING", Soon)
Shy:On("SHY_HUD_UNDO", Soon)
