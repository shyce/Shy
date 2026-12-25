-- Your own notes and drawings on the map, saved for the whole account.
--
-- Both are saved as world positions (`world` is the continent's instance ID, north and west are yards), so they show on
-- every map of the same ground. A drawing is a list of strokes, described above TOOLS. `ink` is the key of a color in
-- Shy.Theme.NOTE. Everything is started from "Notes" in the map's menu (BarMenu).
--
--   Notes.All() -> notes          { id, world, north, west, map, x, y, text, ink, at }
--   Notes.Add(world, north, west, map, x, y [, text, ink]) -> note    without text, a field opens to type it in
--   Notes.Remove(note)            also removes what was drawn for it
--   Notes.PinOf(note) -> pin      nil if it isn't on the map shown
--   Notes.Pen(on [, note])        starts or stops drawing. note: the strokes belong to it. Without arguments,
--                                 returns whether you're drawing
--   Notes.Tool(key [, mark])      picks a tool and starts drawing. mark: a raid mark, 1 to 8
--   Notes.Code(notes) -> text     Notes.FromCode(text) -> how many were added

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local Maps = Shy.Maps
local Theme = Shy.Theme

local Notes = {}
ns.Notes = Notes

local K = {
	SIZE = ns.MarkSide("glyph"),
	INK = 0.85,             -- alpha of the colored glow under a note
	WORDS = 28,             -- letters shown under a note. The tooltip has the whole text
	STEP = 3,               -- how far the mouse moves before a stroke gets another point, in screen units
	THICK = 2.6,            -- a stroke's width
	ALPHA = 0.95,
	BEND = 0.6,             -- how far a saved stroke may be off from what you drew, in screen units
	MOST = 400,             -- the most points in one stroke
}

local pins, used = {}, 0
-- up: whether you're drawing. stroke: the one being drawn. lay: draws the lines (Maps.Pen). note: the ID of the note
-- the strokes belong to. marks: textures for raid marks. done: the "Done drawing" button.
local pen

local function All()
	T.db.notes = T.db.notes or {}
	return T.db.notes
end
Notes.All = All

local function Strokes()
	T.db.drawings = T.db.drawings or {}
	return T.db.drawings
end

-- A position on the map shown, in map shares, or nil if it's off the map. map, x, y: the same place on the map it was
-- made on, which needs no conversion.
local function Shown(world, north, west, map, x, y)
	local shown = View.Map()
	if not shown then return nil end
	if map == shown and x then return x, y end
	local sx, sy = ns.OnMap(shown, world, north, west)
	if sx and sx >= 0 and sx <= 1 and sy >= 0 and sy <= 1 then return sx, sy end
	return nil
end

local function Where(note)
	local info = note.map and Shy.MapInfo(note.map)
	return info and info.name or nil
end

local function Words(note)
	local text = note.text or ""
	if text == "" then return "Note" end
	return text
end

local function Short(text)
	if #text <= K.WORDS then return text end
	return text:sub(1, K.WORDS - 1):gsub("%s+%S*$", "") .. "..."
end

-- For Shy.Way.Share. say: the text before a chat link.
local function Place(note)
	return { map = note.map, x = note.x, y = note.y, title = Words(note), say = Words(note) .. ":" }
end

local function Hidden() return not T.db.notesOn or ns.Inside() end

local Draw   -- below

-- Opens a field beside the pin to type the note's text. fresh: it's a new note, so canceling removes it.
local function Write(note, owner, fresh)
	UI.WriteField(owner, note.text or "", function(text)
		if text == nil then
			if fresh then Notes.Remove(note) end
			return
		end
		note.text = text
		Draw()
	end, { hint = "Enter to keep" })
end

-- Leads you to a note with ShyWay, else with ShyQuest, else with the game's map pin.
local function Lead(note)
	local share = Shy.Way.Share
	if not Shy.Way.missing and share and share.Lead then
		share.Lead(Place(note))
		return
	end
	if not C_Map.CanSetUserWaypointOnMap(note.map) then
		UIErrorsFrame:AddMessage(MAP_PIN_INVALID_MAP, RED_FONT_COLOR:GetRGBA())
		return
	end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
	local quest = Shy.addons.Quest
	if quest and quest.Go and quest:Go(note.map, note.x, note.y, Words(note)) then return end
	Shy.Waypoint.Set(note.map, note.x, note.y, true)
end

local function Tip(pin)
	local note = pin.note
	if not note then return end
	local rows = {}
	local where = Where(note)
	if where then rows[#rows + 1] = { glyph = "go", text = where } end
	local share = Shy.Way.Share
	local seconds, yards
	if not Shy.Way.missing and share and share.Away then seconds, yards = share.Away(Place(note)) end
	if seconds then
		rows[#rows + 1] = { glyph = "clock", text = seconds < 60 and "Under a minute away" or ("%d min away"):format(math.floor(seconds / 60 + 0.5)) }
	elseif yards then
		rows[#rows + 1] = { glyph = "clock", text = ("%d yd away"):format(math.floor(yards + 0.5)) }
	end
	local color = Theme.Note(note.ink)
	Shy.Hover.Show(pin, { title = Words(note), titleColor = color, sections = #rows > 0 and { { rows = rows } } or nil })
end

local function Menu(pin)
	local note = pin.note
	UI.ContextMenu(pin, function(root)
		root:CreateTitle(Short(Words(note)))
		root:CreateButton("Take me there", function() Lead(note) end):SetPrimary()
		root:CreateButton("Edit note", function() Write(note, pin) end)
		local inks = root:CreateButton("Color")
		inks:SetValue(function()
			local key = note.ink or Theme.NOTE[1].key
			for _, ink in ipairs(Theme.NOTE) do
				if ink.key == key then return ink.name end
			end
		end)
		for _, ink in ipairs(Theme.NOTE) do
			inks:CreateRadio(ink.name, function() return (note.ink or Theme.NOTE[1].key) == ink.key end, function()
				note.ink = ink.key
				Draw()
			end)
		end
		root:CreateButton("Draw for this note", function() Notes.Pen(true, note) end):SetSub("Deleted with the note")
		root:CreateButton("Copy as a code", function() UI.CopyField(pin, Notes.Code({ note }), { cursor = true }) end)
		local share = Shy.Way.Share
		if not Shy.Way.missing and share and share.Write then share.Write(root, function() return Place(note) end, "Share with") end
		UI.TellMenu(root, "Link in chat", function() return Words(note) .. ":" end, function()
			return note.map, note.x, note.y
		end)
		-- Rows from other addons. Write adds the divider.
		local lines = Shy.PlaceLines
		if lines and lines.Any() then lines.Write(root, { map = note.map, x = note.x, y = note.y, title = Words(note) }) end
		root:CreateDivider()
		local remove = root:CreateButton("Remove note", function() Notes.Remove(note) end)
		remove:SetDanger()
		remove:SetConfirm("Remove it?")
	end)
end

local function Click(pin, button)
	UI.TipHide(pin)
	if button == "RightButton" then Menu(pin) else Lead(pin.note) end
end

local function Pin(i)
	local pin = pins[i]
	if not pin then
		pin = View.Pin("PIN_FRAME_LEVEL_ACTIVE_QUEST", K.SIZE, Tip, Click)
		Shy.Art.Set(pin.icon, "note")
		pin.ink = pin:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(pin.ink, Shy.Art.Glow("note"))
		pin.ink:SetPoint("CENTER")
		pin.ink:SetSize(K.SIZE / Shy.Art.glow, K.SIZE / Shy.Art.glow)
		pin.label = UI.Words(pin, UI.NameFont(UI.TYPE.small, "OUTLINE"), nil, { world = true, justify = "CENTER" })
		pin.label:SetPoint("TOP", pin, "BOTTOM", 0, -1)
		pins[i] = pin
	end
	return pin
end

-- Places the pins.
local function Stand()
	used = 0
	if View.IsOpen() and not Hidden() then
		for _, note in ipairs(All()) do
			local x, y = Shown(note.world, note.north, note.west, note.map, note.x, note.y)
			if x then
				used = used + 1
				local pin = Pin(used)
				local color = Theme.Note(note.ink)
				pin.note = note
				pin.ink:SetVertexColor(color[1], color[2], color[3], K.INK)
				pin.label:SetText(Short(Words(note)))
				pin.label:SetTextColor(color[1], color[2], color[3])
				View.Stand(pin, x, y)
			end
		end
	end
	for i = used + 1, #pins do
		pins[i].note = nil
		pins[i]:Hide()
	end
end

function Notes.PinOf(note)
	for i = 1, used do
		if pins[i].note == note then return pins[i] end
	end
end

function Notes.Add(world, north, west, map, x, y, text, ink)
	if not (world and north and map and x) then return nil end
	local list = All()
	T.db.noteId = (T.db.noteId or 0) + 1
	local note = { id = T.db.noteId, world = world, north = north, west = west, map = map, x = x, y = y, text = text or "",
		ink = ink or T.db.noteInk or Theme.NOTE[1].key, at = time() }
	list[#list + 1] = note
	if text then
		Draw()
		return note
	end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
	Draw()
	local pin = Notes.PinOf(note)
	if pin then Write(note, pin, true) end
	return note
end

function Notes.Remove(note)
	local list = All()
	for i = #list, 1, -1 do
		if list[i] == note then table.remove(list, i) end
	end
	local strokes = T.db.drawings or {}
	for i = #strokes, 1, -1 do
		if note.id and strokes[i].note == note.id then table.remove(strokes, i) end
	end
	Draw()
end

local function AddAt(map, x, y)
	local world, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
	if not (world and position) then
		UIErrorsFrame:AddMessage(MAP_PIN_INVALID_MAP, RED_FONT_COLOR:GetRGBA())
		return
	end
	local north, west = position:GetXY()
	Notes.Add(world, north, west, map, x, y)
end

local function AddHere()
	local world, north, west = Shy.Here(true)
	local map, x, y = Shy.HereOn(true)
	if not (world and map and x) then
		UIErrorsFrame:AddMessage(MAP_PIN_INVALID_MAP, RED_FONT_COLOR:GetRGBA())
		return
	end
	Notes.Add(world, north, west, map, x, y)
end

-- The pen

local function Ink()
	return Theme.Note(pen and pen.ink or T.db.noteInk)
end

-- A stroke is { world, ink, north, west, north, west, ... }, with:
--   kind   nil for a freehand line. "line" and "arrow" have a start and an end, "ring" has its middle and a point on
--          its edge, "mark" is a raid mark at one place
--   mark   which raid mark, 1 to 8
--   note   the ID of the note it belongs to
local TOOLS = {
	{ key = "pen", name = "Pen" }, { key = "line", name = "Straight line" }, { key = "arrow", name = "Arrow" },
	{ key = "ring", name = "Ring" }, { key = "mark", name = "Raid mark" }, { key = "eraser", name = "Eraser" },
}
local MARK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local MARK_NAMES = { RAID_TARGET_1, RAID_TARGET_2, RAID_TARGET_3, RAID_TARGET_4, RAID_TARGET_5, RAID_TARGET_6, RAID_TARGET_7, RAID_TARGET_8 }
-- In screen units: head is the length of an arrow's head, mark a raid mark's size, erase the eraser's reach. spread is
-- the head's angle in radians. ring is how many pieces a ring is drawn in.
local SHAPE = { head = 14, spread = 0.45, ring = 48, mark = 22, erase = 9 }

-- A stroke's points in art pixels: x, y, x, y, ... nil if it's on another continent. The same table is reused by the
-- next call.
local flatOf = {}
local function Flat(stroke, map, world, w, h)
	if stroke[1] ~= world then return nil end
	local flat, n = flatOf, 0
	for i = 3, #stroke - 1, 2 do
		local x, y = ns.OnMap(map, world, stroke[i], stroke[i + 1])
		if x then
			flat[n + 1], flat[n + 2] = x * w, y * h
			n = n + 2
		end
	end
	for i = #flat, n + 1, -1 do flat[i] = nil end
	return flat
end
local HEAD = { SHAPE.spread, -SHAPE.spread }

-- The map, its size and the zoom while strokes are drawn. Set by Lay, read by One.
local LAY = {}

local function Segment(ax, ay, bx, by, color)
	Maps.Segment(pen.lay, ax, ay, bx, by, K.THICK, K.ALPHA, color)
end

-- Draws one stroke.
local function One(stroke)
	local s = LAY.s
	local flat = Flat(stroke, LAY.map, LAY.world, LAY.w, LAY.h)
	if not flat or #flat < 2 then return end
	local color, kind = Theme.Note(stroke[2]), stroke.kind
	if kind == "mark" then
		pen.marked = pen.marked + 1
		local t = pen.marks[pen.marked]
		if not t then
			t = pen.sheet:CreateTexture(nil, "OVERLAY")
			pen.marks[pen.marked] = t
		end
		t:SetTexture(MARK .. (stroke.mark or 1))
		t:SetSize(SHAPE.mark / s, SHAPE.mark / s)
		t:ClearAllPoints()
		t:SetPoint("CENTER", pen.sheet, "TOPLEFT", flat[1], -flat[2])
		t:Show()
		return
	end
	if kind == "ring" and #flat >= 4 then
		local cx, cy = flat[1], flat[2]
		local r = math.sqrt((flat[3] - cx) ^ 2 + (flat[4] - cy) ^ 2)
		local px, py = cx + r, cy
		for i = 1, SHAPE.ring do
			local a = i / SHAPE.ring * 2 * math.pi
			local nx, ny = cx + r * math.cos(a), cy + r * math.sin(a)
			Segment(px, py, nx, ny, color)
			px, py = nx, ny
		end
		return
	end
	if #flat == 2 then flat[3], flat[4] = flat[1] + 0.01, flat[2] end   -- a single click makes a dot
	for i = 1, #flat - 3, 2 do Segment(flat[i], flat[i + 1], flat[i + 2], flat[i + 3], color) end
	if kind == "arrow" then
		local n = #flat
		local dx, dy = flat[n - 1] - flat[n - 3], flat[n] - flat[n - 2]
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 0 then
			local head = SHAPE.head / s
			local back = math.atan2(-dy, -dx)
			for _, turn in ipairs(HEAD) do
				Segment(flat[n - 1], flat[n], flat[n - 1] + head * math.cos(back + turn), flat[n] + head * math.sin(back + turn), color)
			end
		end
	end
end

-- Draws every stroke for the current map and zoom.
local function Lay()
	if not (pen and pen.lay) then return end
	local map, s = View.Map(), View.Scale()
	local w, h = View.Size()
	local world = map and View.World(map)
	pen.marked = 0
	Maps.Begin(pen.lay, 1 / s)
	if world and w and View.IsOpen() and not Hidden() then
		LAY.map, LAY.world, LAY.w, LAY.h, LAY.s = map, world, w, h, s
		for _, stroke in ipairs(Strokes()) do One(stroke) end
		if pen.stroke then One(pen.stroke) end
	end
	Maps.Finish(pen.lay)
	for i = pen.marked + 1, #pen.marks do pen.marks[i]:Hide() end
	pen.laidAt = s
end

-- The world position under the mouse.
local function Under()
	local map = View.Map()
	local x, y = View.Cursor(true)
	if not (map and x) then return nil end
	local world, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
	if not (world and position) then return nil end
	local north, west = position:GetXY()
	return world, north, west
end

-- Removes the points of a freehand stroke that hardly change its shape. Travel.Thin works on art pixels, so match its
-- result back to the points in yards.
local function Kept(stroke)
	local map = View.Map()
	local w, h = View.Size()
	if not (map and w) or #stroke < 7 then return stroke end
	local flat, yards = {}, {}
	for i = 3, #stroke - 1, 2 do
		local x, y = ns.OnMap(map, stroke[1], stroke[i], stroke[i + 1])
		if x then
			flat[#flat + 1], flat[#flat + 2] = x * w, y * h
			yards[#flat / 2] = { stroke[i], stroke[i + 1] }
		end
	end
	local thin = ns.Travel and ns.Travel.Thin(flat, K.BEND / View.Scale()) or flat
	local out, j = { stroke[1], stroke[2], note = stroke.note }, 1
	for i = 1, #thin, 2 do
		while j <= #flat / 2 and (flat[2 * j - 1] ~= thin[i] or flat[2 * j] ~= thin[i + 1]) do j = j + 1 end
		if yards[j] then out[#out + 1], out[#out + 2] = yards[j][1], yards[j][2] end
	end
	return out
end

-- The distance from px, py to a stroke, in art pixels. flat: from Flat.
local function Away(flat, kind, px, py)
	if kind == "mark" or #flat < 4 then return math.sqrt((flat[1] - px) ^ 2 + (flat[2] - py) ^ 2) end
	if kind == "ring" then
		local r = math.sqrt((flat[3] - flat[1]) ^ 2 + (flat[4] - flat[2]) ^ 2)
		return math.abs(math.sqrt((px - flat[1]) ^ 2 + (py - flat[2]) ^ 2) - r)
	end
	local best = math.huge
	for i = 1, #flat - 3, 2 do
		local ax, ay, bx, by = flat[i], flat[i + 1], flat[i + 2], flat[i + 3]
		local dx, dy = bx - ax, by - ay
		local t = (dx * dx + dy * dy) > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy))) or 0
		best = math.min(best, math.sqrt((ax + t * dx - px) ^ 2 + (ay + t * dy - py) ^ 2))
	end
	return best
end

-- Removes every stroke under the mouse.
local function Erase()
	local map = View.Map()
	local w, h = View.Size()
	local world = map and View.World(map)
	local x, y = View.Cursor(true)
	if not (world and w and x) then return end
	local px, py, reach = x * w, y * h, SHAPE.erase / View.Scale()
	local list, gone = Strokes(), false
	for i = #list, 1, -1 do
		local flat = Flat(list[i], map, world, w, h)
		if flat and #flat >= 2 and Away(flat, list[i].kind, px, py) <= reach + (list[i].kind == "mark" and SHAPE.mark / 2 / View.Scale() or 0) then
			table.remove(list, i)
			gone = true
		end
	end
	if gone then Lay() end
end

local function Tool() return pen and pen.tool or "pen" end

-- The left mouse button on the map while drawing. what: "down" or "up".
local function PenEvent(what)
	if not pen then return end
	local tool = Tool()
	if what == "down" then
		if tool == "eraser" then
			pen.erasing = true
			Erase()
			return
		end
		local world, north, west = Under()
		if not world then return end
		if tool == "mark" then
			table.insert(Strokes(), { world, pen.ink, north, west, kind = "mark", mark = pen.mark or 1, note = pen.note })
			Lay()
			return
		end
		if tool == "pen" then
			pen.stroke = { world, pen.ink, north, west, note = pen.note }
		else
			pen.stroke = { world, pen.ink, north, west, north, west, kind = tool, note = pen.note }
		end
		pen.last = { GetCursorPosition() }
	elseif what == "up" then
		pen.erasing = false
		local stroke = pen.stroke
		pen.stroke = nil
		if not stroke then return end
		if not stroke.kind then
			if #stroke >= 4 then table.insert(Strokes(), Kept(stroke)) end
		elseif (stroke[3] - stroke[5]) ^ 2 + (stroke[4] - stroke[6]) ^ 2 > 1 then   -- longer than a yard
			table.insert(Strokes(), stroke)
		end
		Lay()
	end
end

-- Runs while the map is open. Returns true to run again next frame.
local function PenTick()
	if pen and pen.erasing then
		Erase()
		return true
	end
	if not (pen and pen.stroke) then
		if pen and pen.laidAt and math.abs(View.Scale() / pen.laidAt - 1) > 0.02 then Lay() end
		return
	end
	local cx, cy = GetCursorPosition()
	local e = View.Port():GetEffectiveScale()
	local last = pen.last
	if (cx - last[1]) ^ 2 + (cy - last[2]) ^ 2 < (K.STEP * e) ^ 2 or #pen.stroke >= 2 * K.MOST + 2 then return true end
	local world, north, west = Under()
	if world ~= pen.stroke[1] then return true end
	local stroke = pen.stroke
	if stroke.kind then
		stroke[5], stroke[6] = north, west
	else
		stroke[#stroke + 1], stroke[#stroke + 2] = north, west
	end
	pen.last[1], pen.last[2] = cx, cy
	Lay()
	return true
end

local function Done()
	if pen and pen.done then return pen.done end
	local done = CreateFrame("Button", nil, View.Chrome())
	done:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 120)
	done:SetSize(150, 26)
	done:SetPoint("BOTTOM", View.Port(), "BOTTOM", 0, 16)
	UI.Skin(done, UI.colors.bgHot)
	done.text = UI.Text(done, "Done drawing", UI.TYPE.body, false, UI.colors.head)
	done.text:SetPoint("CENTER")
	UI.Press(done, { fill = UI.colors.bgHot })
	done:SetScript("OnClick", function() Notes.Pen(false) end)
	done:Hide()
	return done
end

function Notes.Pen(on, note)
	if on == nil then return pen ~= nil and pen.up == true end
	if on then
		pen = pen or {}
		pen.up, pen.ink, pen.note = true, T.db.noteInk or Theme.NOTE[1].key, note and note.id or nil
		pen.done = Done()
		pen.done.text:SetText(note and "Done drawing for the note" or "Done drawing")
		pen.done:SetWidth(note and 190 or 150)
		pen.done:Show()
		View.SetPen(PenEvent)
		SetCursor("CAST_CURSOR")
	elseif pen and pen.up then
		pen.up, pen.stroke, pen.erasing, pen.note = false, nil, false, nil
		if pen.done then pen.done:Hide() end
		View.SetPen(nil)
		ResetCursor()
	end
end

function Notes.Tool(key, mark)
	pen = pen or {}
	pen.tool, pen.mark = key, mark or pen.mark
	if not Notes.Pen() then Notes.Pen(true) end
end

-- The index of the newest stroke that's at least partly on the map shown, or nil. from: where to start, going back.
local function LastShown(from)
	local map = View.Map()
	local world = map and View.World(map)
	if not world then return nil end
	local list = Strokes()
	for i = from or #list, 1, -1 do
		local stroke = list[i]
		if stroke[1] == world then
			for j = 3, #stroke - 1, 2 do
				local x, y = ns.OnMap(map, world, stroke[j], stroke[j + 1])
				if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return i end
			end
		end
	end
	return nil
end

local function TakeBack()
	local i = LastShown()
	if i then table.remove(Strokes(), i) end
	Lay()
end

local function ClearShown()
	local i = LastShown()
	while i do
		table.remove(Strokes(), i)
		i = LastShown(i - 1)
	end
	Lay()
end

-- Notes as text to paste to someone: "shynotes1;map:x:y:ink:text;...". x and y are in 1/10000 of the map. In the text,
-- %, : and ; are written as %XX. Players have old codes saved, so the format can't change.
local CODE = "shynotes1"
local function Escape(text) return (text:gsub("[%%:;]", function(c) return ("%%%02X"):format(c:byte()) end)) end
local function Unescape(text) return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)) end

function Notes.Code(list)
	local parts = { CODE }
	for _, note in ipairs(list) do
		parts[#parts + 1] = ("%d:%d:%d:%s:%s"):format(note.map, math.floor(note.x * 10000 + 0.5), math.floor(note.y * 10000 + 0.5),
			note.ink or Theme.NOTE[1].key, Escape(note.text or ""))
	end
	return table.concat(parts, ";")
end

-- Adds the notes in a code, except ones you already have. Returns how many it added.
function Notes.FromCode(text)
	text = strtrim(text or "")
	if text:sub(1, #CODE + 1) ~= CODE .. ";" then return 0 end
	local added = 0
	for part in text:sub(#CODE + 2):gmatch("[^;]+") do
		local map, x, y, ink, words = part:match("^(%d+):(%d+):(%d+):([%w]*):(.*)$")
		map, x, y = tonumber(map), tonumber(x), tonumber(y)
		if map and x and y then
			x, y, words = x / 10000, y / 10000, Unescape(words or "")
			local there = false
			for _, note in ipairs(All()) do
				if note.map == map and math.abs(note.x - x) < 1e-4 and math.abs(note.y - y) < 1e-4 and (note.text or "") == words then there = true end
			end
			local world, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
			if not there and world and position then
				local north, west = position:GetXY()
				Notes.Add(world, north, west, map, x, y, words, ink ~= "" and ink or nil)
				added = added + 1
			end
		end
	end
	return added
end

-- The menu

local function Show(note)
	local map = View.Map()
	local x, y = Shown(note.world, note.north, note.west, note.map, note.x, note.y)
	if x then
		View.Glide(x, y, math.max(View.Scale() / View.Fit(), 2.5))
	elseif note.map ~= map then
		View.Fly(note.map, function()
			local nx, ny = Shown(note.world, note.north, note.west, note.map, note.x, note.y)
			if nx then View.Glide(nx, ny, math.max(View.Scale() / View.Fit(), 2.5)) end
		end)
	end
end

local function BarMenu(root)
	root:CreateTitle("Notes")
	local next = root:CreateButton("Add a note", function()
		Notes.Pen(false)
		if ns.Nav and ns.Nav.Next then ns.Nav.Next(AddAt) end
	end)
	next:SetSub("Then click the map where you want it")
	local here = root:CreateButton("Add one here", AddHere)
	if not Shy.Here() then
		here:SetEnabled(false)
		here:SetTooltip("Where you are isn't on a map.")
	end
	local list = All()
	if #list > 0 then
		local all = root:CreateButton("Your notes")
		all:SetValue(tostring(#list))
		for i = #list, 1, -1 do
			local note = list[i]
			local row = all:CreateButton(Short(Words(note)), function() Show(note) end)
			row:SetDetail(Where(note))
		end
		all:SetScrollMode(360)
	end
	if #list > 0 then
		root:CreateButton("Copy all as a code", function() UI.ShowCopyBox("Your notes", Notes.Code(list)) end)
	end
	root:CreateButton("Add from a code", function()
		UI.WriteField(View.Window(), "", function(text)
			if not text then return end
			local added = Notes.FromCode(text)
			T:Print(added == 1 and "1 note added." or ("%d notes added."):format(added))
		end, { hint = "Paste, then Enter", most = 0, width = 300 })
	end)
	-- Shared pins arrive as ShyWay's suggested routes, so they need ShyWay with those turned on.
	if not Shy.Way.missing then
		local keep = root:CreateCheckbox("Keep shared pins", function() return T.db.notesFromGroup == true end,
			function() Shy.Settings.Change("Maps", "notesFromGroup", not T.db.notesFromGroup) end)
		keep:SetTooltip("Pins your group shares with you are saved as notes too.")
		keep:SetEnabled(Shy.Way.Share.On())
	end
	root:CreateDivider()
	local draw = root:CreateCheckbox("Draw on the map", function() return Notes.Pen() end, function() Notes.Pen(not Notes.Pen()) end)
	local tools = root:CreateButton("Tool")
	tools:SetValue(function()
		local now = Tool()
		for _, tool in ipairs(TOOLS) do
			if tool.key == now then return tool.name end
		end
	end)
	for _, tool in ipairs(TOOLS) do
		if tool.key == "mark" then
			local marks = tools:CreateButton(tool.name)
			for i, name in ipairs(MARK_NAMES) do
				local row = marks:CreateRadio(name, function() return Tool() == "mark" and (pen.mark or 1) == i end, function() Notes.Tool("mark", i) end)
				row:SetIcon(MARK .. i)
			end
		else
			tools:CreateRadio(tool.name, function() return Tool() == tool.key end, function() Notes.Tool(tool.key) end)
		end
	end
	local inks = root:CreateButton("Ink")
	inks:SetValue(function()
		local key = T.db.noteInk or Theme.NOTE[1].key
		for _, ink in ipairs(Theme.NOTE) do
			if ink.key == key then return ink.name end
		end
	end)
	for _, ink in ipairs(Theme.NOTE) do
		inks:CreateRadio(ink.name, function() return (T.db.noteInk or Theme.NOTE[1].key) == ink.key end, function()
			T.db.noteInk = ink.key
			if pen then pen.ink = ink.key end
		end)
	end
	local drawn = LastShown() ~= nil
	local back = root:CreateButton("Undo last stroke", TakeBack)
	local clear = root:CreateButton("Clear the drawing", ClearShown)
	clear:SetDanger()
	clear:SetConfirm("Clear it?")
	for _, row in ipairs({ back, clear }) do
		row:SetEnabled(drawn)
		if not drawn then row:SetTooltip("Nothing is drawn on this map.") end
	end
	if Hidden() then
		for _, row in ipairs({ next, here, draw, tools, back, clear }) do
			row:SetEnabled(false)
			row:SetTooltip("Your notes are hidden on the map right now.")
		end
	end
end

if T.BarButton then
	T:BarButton("notes", { order = 2, menu = function(root) BarMenu(root:CreateButton("Notes")) end })
end

-- The layer

Draw = function()
	-- What you draw wouldn't show.
	if Hidden() then Notes.Pen(false) end
	Stand()
	Lay()
end

local function Build()
	local sheet = CreateFrame("Frame", nil, View.Canvas())
	sheet:SetAllPoints()
	sheet:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_FLIGHT_ROUTES"))
	pen = pen or {}
	pen.sheet = sheet
	pen.lay = Maps.Pen(sheet, "TOPLEFT", sheet, true)
	pen.marks = {}
end

ns.Layer({
	id = "notes",
	later = true,
	Use = function(on)
		if on and not (pen and pen.lay) then Build() end
		if not on then
			Notes.Pen(false)
			Draw()
		end
	end,
	Map = Draw,
	Scale = function()
		for i = 1, used do View.Stand(pins[i], pins[i].x, pins[i].y) end
		if pen and pen.laidAt and math.abs(View.Scale() / pen.laidAt - 1) > (View.Busy() and 0.45 or 0.02) then Lay() end
	end,
	Tick = PenTick,
	Close = function() Notes.Pen(false) end,
})

ns.OnApply(function()
	if View.IsOpen() then Draw() end
end)

-- "Group pins as notes": saves a pin someone in your group shares.
Shy:On("SHY_WAY_SHARE", function(what, record)
	if what ~= "offer" or not (T.db.notesFromGroup and type(record) == "table" and record.map and record.x and record.from) then return end
	local from = record.from
	if not (UnitInParty(from) or UnitInRaid(from)) then return end
	local words = (record.title and record.title ~= "" and record.title or "Shared pin") .. " (" .. from .. ")"
	for _, note in ipairs(All()) do
		if note.map == record.map and math.abs(note.x - record.x) < 1e-4 and math.abs(note.y - record.y) < 1e-4 then return end
	end
	local world, position = C_Map.GetWorldPosFromMapPos(record.map, CreateVector2D(record.x, record.y))
	if not (world and position) then return end
	local north, west = position:GetXY()
	Notes.Add(world, north, west, record.map, record.x, record.y, words, "teal")
end)
