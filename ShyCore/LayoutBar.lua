-- The rail you arrange the screen with: Edit Mode's one row.
--
--   Layout: <name>   Find a piece   Show 2   undo redo   More            Revert   Done 2
--
-- It wears the look. It stands at the top's middle, or right under the piece that stands there (Bar.Spot). Drag it
-- by any bare part and it stays where you put it.
--
-- Edit Mode is ours (HUD.Ours): Done keeps what you changed and closes, and counts what waits. Revert stands beside
-- it only while something waits, and puts it back as it was last kept. Esc, your key or a door out with something
-- waiting asks once: Keep, or Throw away. Done never asks.
--
-- Show lists the groups that come up only when asked for. More holds what you set once: the grid, your key, the
-- mouse and the keys, and the two that take everything back. With the game's Edit Mode chosen nothing waits, there
-- is no grid, and More opens the game's.
--
-- A few words stand under the rail when there is something to say: how to begin, until your first pick, and what
-- an action just did, for a few seconds. While a piece is in your hand the rail steps back to a quarter strength.
-- Too wide for the screen, Find narrows first, then undo and redo go into More. It is never two rows.
--
--   Shy.HUD.Key.Text()        the key that lets you arrange the screen, as the game writes it; nil with none
--   Shy.HUD.Key.Listen(done)  the next key pressed becomes it (Esc: none taken; Delete: no key). done() after
--   Shy.HUD.Key.Listening()   whether it waits for one now
--   Shy.HUD.Key.Says()        a few words on the last key refused, or nil
--   Shy.HUD.Bar.Say(text, alert, stay)   a few words under the rail (stay: until something else is said)

local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local core = Shy.core
local Bar, Act = HUD.Bar, HUD.Act
if not (Bar and Bar.bare) then return end
local bar = Bar.frame
local C = UI.colors
local floor, ceil, max = math.floor, math.ceil, math.max

-- PAD, ROW: the row and the room round it. GAP: between two controls. RULE: each side of the rule before the arrows.
-- MID: the least between More and what stands at the right. IN: the room at each end of a button, before its words
-- and after its last part. AFTER: between a button's words, its count and its caret. CARET: the caret's size, and
-- its place against the middle of the words' line. GLYPH, LIFT: an arrow's glyph, and how far it is raised to stand
-- on its button's middle (its drawing sits low in its cell), of its size. DIM: a glyph out of use.
-- TOP, EDGE: off the screen's top and sides. OFF: under a piece it stands below. SAID: seconds a line stays.
-- TOLD: seconds the head says what closing saved. BACK: its strength while a piece is in your hand.
local L = { PAD = 8, ROW = 24, GAP = 6, RULE = 8, MID = 28, IN = 10, AFTER = 6, FIND = 190, FIND_LEAST = 96,
	CARET = { size = UI.MENU_BUTTON.caret, y = UI.MENU_BUTTON.caretY }, GLYPH = 16, LIFT = 0.107, DIM = 0.4,
	TOP = 40, EDGE = 8, OFF = 6, TRIES = 4, SAID = 4, BACK = 0.25, COUNT = 99,
	NOTE = { PAD = 10, TALL = 24, OFF = 4 },
	TAUGHT = "Click a piece to pick it. Drag it to move it.",
	ASK = "Keep what you changed?", KEEP = "Keep", THROW = "Throw away",
	SAVED = "Saved", TOLD = 5,
	PRESS = "Press the key you want. Esc keeps what you have.",
	MATCH = "Click the piece to match. Esc lets go.",
	RESET = { "Every piece goes back to where it starts.", "The game's go back to their Edit Mode place and size." } }

local function Whole(v) return floor(v + 0.5) end

-- The rail's own housing, in the look, and the body its row stands on. A bar's housing, not a window's: a look that
-- gives its windows a title bar and a mark gives the rail neither. It is one row.
local rail = CreateFrame("Frame", nil, bar)
rail:SetAllPoints(bar)
UI.Panel(rail, { hud = true, slim = true, brackets = false })
local body = UI.Body(rail)
-- What the mode hangs from the rail (a list, a question): a small card in the look, on a hover's solid ground.
local CARD = { hud = true, mini = true, brackets = false, line = false, fill = C.tip }
Bar.rail = rail
-- (The frame under it wears nothing of its own.)
for _, region in ipairs(bar.shyHousing or {}) do region:Hide() end

-- Where you dropped the rail: { x, top, rail = true }. A spot kept before it was a rail was the old strip's, a
-- taller thing that stood elsewhere: it is not the rail's.
function Bar.Saved()
	local saved = core.db.layoutBar
	if not (saved and saved.rail) then
		saved = { rail = true }
		core.db.layoutBar = saved
	end
	return saved
end

local FONT = UI.TitleFont(UI.TYPE.label)

-- A count on a button, after its words: a small pill. nil: none.
local function Pill(b)
	local pill = CreateFrame("Frame", nil, b)
	pill:SetHeight(16)
	pill.parts = {}
	for i, u in ipairs({ { 0, 0.25 }, { 0.75, 1 }, { 0.25, 0.75 } }) do
		local t = pill:CreateTexture(nil, "ARTWORK")
		UI.Mipped(t, Shy.MEDIA .. "SliderTrack")
		t:SetTexCoord(u[1], u[2], 0, 1)
		UI.Tint(t, C.bg, 0.9)
		pill.parts[i] = t
	end
	local left, right, middle = pill.parts[1], pill.parts[2], pill.parts[3]
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(8)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	right:SetWidth(8)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	pill.text = UI.Text(pill, "", UI.TYPE.note, false, C.text)
	pill.text:SetPoint("CENTER", 0, 0)
	return pill
end

-- How wide words really are, in the font they wear now: never the room they were given.
local function Wide(fs)
	return ceil(fs:GetUnboundedStringWidth() or 0)
end
-- The count shown or put away. Returns the room it takes after the words.
local function PillSet(b, count)
	if not count then
		if b.count then b.count:Hide() end
		return 0
	end
	b.count = b.count or Pill(b)
	b.count.text:SetText(count)
	b.count:SetWidth(max(18, Wide(b.count.text) + 10))
	b.count:Show()
	return b.count:GetWidth() + L.AFTER
end

-- A button as wide as its parts: its words, its count if it has one, its caret if it has one, each L.AFTER from the
-- last, and L.IN at each end. Its words are never held to a width, so they are never cut. Measured as it is asked,
-- nothing kept: a font that came on after the last time (a look's, or one not loaded yet) is the one measured.
-- Fit(b): again, with the words and count it has.
local fitted = setmetatable({}, { __mode = "k" })   -- button -> { text, count, room }
local function Fit(b, text, count)
	local kept = fitted[b]
	if not kept then
		kept = {}
		fitted[b] = kept
		-- (Its width is laid here: the kit's own measure in a new font would cut its words to the room it had.)
		UI.KeyWords(b, function() end)
	end
	if text == nil then text, count = kept.text, kept.count end
	kept.text, kept.count = text, count
	if b.text:GetText() ~= text then b.text:SetText(text) end
	local caret = rawget(b, "caret")
	local room = PillSet(b, count)
	local wide = L.IN + Wide(b.text) + room + (caret and L.AFTER + L.CARET.size or 0) + L.IN
	if b:GetWidth() ~= wide then b:SetWidth(wide) end
	if kept.room == room then return end
	kept.room = room
	if caret then
		-- (The words begin L.IN from the left: the caret follows them, and the count stands between.)
		caret:ClearAllPoints()
		if count then
			b.count:ClearAllPoints()
			b.count:SetPoint("LEFT", b.text, "RIGHT", L.AFTER, 0)
			caret:SetPoint("LEFT", b.count, "RIGHT", L.AFTER, L.CARET.y)
		else
			caret:SetPoint("LEFT", b.text, "RIGHT", L.AFTER, L.CARET.y)
		end
	else
		-- (The words and the count together stand in the middle. Held down, the words are a unit down and right.)
		local step = b.shyPress and b.shyPress.step or 0
		b.text:ClearAllPoints()
		b.text:SetPoint("CENTER", -room / 2 + step, -step)
		if count then
			b.count:ClearAllPoints()
			b.count:SetPoint("RIGHT", b, "RIGHT", -L.IN, 0)
		end
	end
end
Bar.Fit = Fit

-- Every button fitted, the panel's too, measured again. Returns whether one changed its width.
function Bar.Refit()
	local changed = false
	for b in pairs(fitted) do
		local was = b:GetWidth()
		Fit(b)
		changed = changed or b:GetWidth() ~= was
	end
	return changed
end

local function Button(text, fn, parent)
	local b = UI.Button(parent or body, text, nil, fn)
	b:SetHeight(L.ROW)
	Fit(b, text)
	return b
end

-- A caret wears its words' ink, on any button of the kit's that has one. Bar.CARET: a caret's room, for whoever
-- lays a button by the rail's rule (the panel's dropdowns): `gap` after the words, `size` across, `y` off their line.
Bar.CARET = { gap = L.AFTER, size = L.CARET.size, y = L.CARET.y }
function Bar.CaretInk(b)
	local look = b.OnLook
	function b:OnLook(state)
		look(self, state)
		UI.Tint(self.caret, state.ink or C.text)
	end
	b:OnLook(b.shyPress)
	return b
end

-- A button with a caret, the kit's: its words L.IN from its left, its caret L.AFTER after them and in their ink.
local function Caret()
	return Bar.CaretInk(UI.MenuButton(body,
		{ plate = true, height = L.ROW, font = FONT, inset = L.IN, caretGap = L.AFTER, caretY = L.CARET.y }))
end

---------------------------------------------------------------------------
-- The key
---------------------------------------------------------------------------

local Key = { ACTION = HUD.TOGGLE }
HUD.Key = Key

function Key.Text()
	local key = GetBindingKey(Key.ACTION)
	return key and GetBindingText(key) or nil
end

function Key.Listening() return Key.frame ~= nil and Key.frame:IsShown() end

function Key.Says() return Key.said end

local function KeyDone()
	Key.frame:Hide()
	local done = Key.done
	Key.done = nil
	if done then done() end
	if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
	Bar.Readout()
end

local function KeyClear()
	local one, two = GetBindingKey(Key.ACTION)
	if one then SetBinding(one, nil) end
	if two then SetBinding(two, nil) end
end

-- A key that already does something stays what it is: nothing of yours is taken to make room.
local function KeyTake(key)
	if key == "ESCAPE" then return KeyDone() end
	if IsKeyPressIgnoredForBinding(key) then return end
	if InCombatLockdown() then
		Key.said = "Not in a fight"
		Bar.Say(Key.said, true)
		return KeyDone()
	end
	if key == "DELETE" or key == "BACKSPACE" then
		KeyClear()
		SaveBindings(GetCurrentBindingSet())
		Key.said = nil
		Bar.Say("Edit Mode has no key now.")
		return KeyDone()
	end
	local chord = CreateKeyChordStringUsingMetaKeyState(key)
	local has = GetBindingAction(chord)
	if has ~= "" and has ~= Key.ACTION then
		Key.said = GetBindingText(chord) .. " is " .. (GetBindingName(has) or has)
		Bar.Say(Key.said, true)
		if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
		return
	end
	KeyClear()
	SetBinding(chord, Key.ACTION)
	SaveBindings(GetCurrentBindingSet())
	Key.said = nil
	Bar.Say(GetBindingText(chord) .. " opens Edit Mode now.")
	KeyDone()
end

function Key.Listen(done)
	if Key.Listening() then return KeyDone() end
	if not Key.frame then
		Key.frame = CreateFrame("Frame", nil, UIParent)
		Key.frame:SetAllPoints()
		Key.frame:SetFrameStrata("TOOLTIP")
		Key.frame:EnableKeyboard(true)
		Key.frame:SetScript("OnKeyDown", function(self, key)
			self:SetPropagateKeyboardInput(false)
			KeyTake(key)
		end)
		Key.frame:Hide()
	end
	Key.done, Key.said = done, nil
	Bar.said, Bar.alert = nil, nil
	Key.frame:Show()
	Bar.Readout()
end

---------------------------------------------------------------------------
-- The rail's lists
---------------------------------------------------------------------------
-- Show and More open a list hung from the rail, in its dress: a switch a row with a count after its name, a row
-- that does a thing, a row that opens a page of its own, a line of words. One is up at a time, and never with the
-- layouts. A click anywhere else, or Esc, closes it.
--   an item: { text, detail, click, disabled }      a row that does a thing, then the list closes
--            { ..., on = fn, keep = true }           a switch: the list stays
--            { text, value = fn, step = fn(by) }     a number with a step down and a step up
--            { text, items = { ... } }               a page of its own, with a way back
--            { text, info = true }                   a line of words
--            { text, secure = attributes }           a row the game runs (a secure button over it)
--            { heading = text }, { divider = true }
local List = { WIDE = 250, ROW = 24, PAD = 6, IN = 10, RULE = 9, HEAD = 24, LINE = 16, OFF = 4, MARK = 10, STEP = 18, rows = {} }
Bar.List = List

local function Picker() return Shy.Layouts and Shy.Layouts.Picker end

local function ListMark(parent)
	local mark = parent:CreateTexture(nil, "ARTWORK")
	UI.Mipped(mark, Shy.MEDIA .. "GlyphCaret")
	mark:SetSize(List.MARK, List.MARK)
	UI.Tint(mark, C.dim)
	return mark
end

-- One step of a number's row: a caret turned to point down or up the numbers.
local function ListStep(row, by)
	local b = CreateFrame("Button", nil, row)
	b:SetSize(List.STEP, List.STEP)
	b.mark = ListMark(b)
	b.mark:SetPoint("CENTER")
	b.mark:SetRotation(by < 0 and -math.pi / 2 or math.pi / 2)
	b:SetScript("OnEnter", function(self) UI.Tint(self.mark, C.text) end)
	b:SetScript("OnLeave", function(self) UI.Tint(self.mark, C.dim) end)
	b:SetScript("OnClick", function()
		local item = row.item
		if not (item and item.step) then return end
		item.step(by)
		List.Fill()
	end)
	return b
end

local function ListRow(index)
	local row = List.rows[index]
	if row then return row end
	row = CreateFrame("Button", nil, List.body)
	row.wash = row:CreateTexture(nil, "BACKGROUND")
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	UI.Paint(row.wash, C.bgHot)
	row.wash:Hide()
	row.label = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.label:SetJustifyH("LEFT")
	row.head = UI.Text(row, "", UI.TYPE.note, true, C.dim)
	row.head:SetPoint("BOTTOMLEFT", List.IN, 5)
	row.detail = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetColorTexture(1, 1, 1, 1)
	row.rule:SetHeight(1)
	row.rule:SetPoint("LEFT", List.IN, 0)
	row.rule:SetPoint("RIGHT", -List.IN, 0)
	UI.Paint(row.rule, C.border)
	row.mark = ListMark(row)
	row.switch = UI.Switch(row, nil,
		function() return row.item ~= nil and type(row.item.on) == "function" and row.item.on() == true end,
		function() List.Take(row.item) end,
		{ enabled = function() return not (row.item and row.item.disabled) end })
	row.switch:SetPoint("RIGHT", -List.IN, 0)
	row.less, row.more = ListStep(row, -1), ListStep(row, 1)
	row.more:SetPoint("RIGHT", -List.IN + 4, 0)
	row.less:SetPoint("RIGHT", row.more, "LEFT", -34, 0)
	row:SetScript("OnEnter", function(self) self.wash:SetShown(self.acts == true) end)
	row:SetScript("OnLeave", function(self) self.wash:Hide() end)
	row:SetScript("OnClick", function(self)
		if self.acts then List.Take(self.item) end
	end)
	List.rows[index] = row
	return row
end

-- A row as its item stands now, `wide` across. Returns its height.
function List.Lay(row, item, wide)
	row.item = item
	local plain = not (item.divider or item.heading or item.info)
	local switch = plain and item.keep == true and item.on ~= nil
	local number = plain and item.step ~= nil
	local page = plain and item.items ~= nil
	row.acts = plain and not item.disabled and not number
		and (item.click ~= nil or page or item.back == true or item.secure ~= nil)
	row.wash:Hide()
	row.rule:SetShown(item.divider == true)
	row.head:SetShown(item.heading ~= nil)
	row.head:SetText(item.heading or "")
	row.label:SetShown(plain or item.info == true)
	row.detail:SetShown(plain and item.detail ~= nil)
	row.switch:SetShown(switch)
	row.less:SetShown(number)
	row.more:SetShown(number)
	row.mark:SetShown(page or item.back == true)
	local tall = item.divider and List.RULE or item.heading and List.HEAD or List.ROW
	row.label:ClearAllPoints()
	row.detail:ClearAllPoints()
	row.mark:ClearAllPoints()
	if item.info then
		row.label:SetWidth(wide - 2 * List.IN)
		row.label:SetWordWrap(true)
		row.label:SetText(item.text or "")
		row.label:SetPoint("TOPLEFT", List.IN, -2)
		UI.Ink(row.label, C.dim)
		tall = max(List.LINE, ceil(row.label:GetStringHeight() or 0)) + 4
	elseif plain then
		row.label:SetWidth(0)
		row.label:SetWordWrap(false)
		row.label:SetText(item.text or "")
		UI.Ink(row.label, item.disabled and C.dim or C.text)
		row.detail:SetText(number and item.value() or item.detail or "")
		if item.back then
			row.mark:SetRotation(-math.pi / 2)
			row.mark:SetPoint("LEFT", List.IN - 2, 0)
			row.label:SetPoint("LEFT", row.mark, "RIGHT", 6, 0)
		else
			row.label:SetPoint("LEFT", List.IN, 0)
		end
		if page then
			row.mark:SetRotation(math.pi / 2)
			row.mark:SetPoint("RIGHT", -List.IN + 2, 0)
			row.detail:SetPoint("RIGHT", row.mark, "LEFT", -6, 0)
		elseif number then
			row.detail:SetShown(true)
			row.detail:SetPoint("CENTER", row.more, "LEFT", -17, 0)
		elseif switch then
			-- (What it brings, after its name.)
			row.detail:SetPoint("LEFT", row.label, "RIGHT", 7, 0)
			row.switch:Refresh()
		else
			row.detail:SetPoint("RIGHT", -List.IN, 0)
		end
	end
	row:EnableMouse(row.acts)
	row:SetSize(wide, tall)
	return tall
end

-- How wide a row's words need the list.
local function ListNeed(row, item)
	if item.divider or item.heading or item.info then return 0 end
	row.label:SetWidth(0)
	row.label:SetText(item.text or "")
	row.detail:SetText(item.step and item.value() or item.detail or "")
	local right = (item.keep and item.on ~= nil) and 44 or item.step and 80 or item.items and 18 or 0
	return ceil((row.label:GetStringWidth() or 0) + (row.detail:GetStringWidth() or 0)) + right + 2 * List.IN + 14
end

function List.Take(item)
	if not item or item.disabled then return end
	if item.back then
		List.page = nil
		return List.Fill()
	end
	if item.items then
		List.page = item.text
		return List.Fill()
	end
	if not item.click then return end
	if item.keep then
		item.click()
		if List.owner then List.Fill() end
	else
		List.Close()
		item.click()
	end
end

-- The list written again from what its owner tells now: the page you're on, or all of it.
function List.Fill()
	local items = List.source()
	if List.page then
		local found
		for _, item in ipairs(items) do
			if item.items and item.text == List.page then found = item end
		end
		if found then
			items = { { text = found.text, back = true } }
			for _, item in ipairs(found.items) do items[#items + 1] = item end
		else
			List.page = nil
		end
	end
	local wide = List.WIDE
	for index, item in ipairs(items) do wide = max(wide, ListNeed(ListRow(index), item)) end
	local y = List.PAD
	for index, item in ipairs(items) do
		local row = ListRow(index)
		local tall = List.Lay(row, item, wide)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", List.body, "TOPLEFT", 0, -y)
		row:Show()
		y = y + tall
	end
	for index = #items + 1, #List.rows do
		List.rows[index].item = nil
		List.rows[index]:Hide()
	end
	List.shown = #items
	UI.BodyFit(List.frame, wide, y + List.PAD)
	List.Stand()
	-- The rows the game runs: a secure button over each, out of a fight.
	local over = List.over
	for index = 1, #items do
		local row = List.rows[index]
		if row.item.secure and not row.item.disabled then over:Lay(row, row.item.secure) end
	end
	over:Done()
end

-- Under the rail, from its owner's left; over it where the screen ends.
function List.Stand()
	local f, owner = List.frame, List.owner
	if not owner then return end
	local left = max(0, (owner:GetLeft() or 0) - (bar:GetLeft() or 0))
	local under = (bar:GetBottom() or 0) - List.OFF - f:GetHeight() >= 0
	f:ClearAllPoints()
	if under then
		f:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", left, -List.OFF)
	else
		f:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", left, List.OFF)
	end
end

function List.Close()
	local owner = List.owner
	if not owner then return end
	List.owner, List.page = nil, nil
	owner:SetOpen(false)
	List.frame:Hide()
	List.over:Clear()
	Bar.Note()
end

-- `owner`: the rail's button it hangs from. `source()` -> its items. Asked of the one that is up, it closes.
function List.Open(owner, source)
	local was = List.owner
	List.Close()
	if was == owner then return end
	local picker = Picker()
	if picker and picker.Close then picker.Close() end
	UI.CloseMenu()
	if not List.frame then
		local f = CreateFrame("Frame", nil, bar)
		f:SetFrameLevel(bar:GetFrameLevel() + 20)
		f:EnableMouse(true)   -- a click between two rows doesn't fall through
		f:SetClampedToScreen(true)
		f:Hide()
		UI.Panel(f, CARD)
		List.frame, List.body = f, UI.Body(f)
		List.over = UI.SecureOver("ShyRailRow", { strata = "FULLSCREEN_DIALOG", level = 400, click = function() List.Close() end })
		f:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnEvent", function(self)
			local from = List.owner
			if self:IsMouseOver() or (from and from:IsMouseOver()) then return end
			List.Close()
		end)
	end
	List.owner, List.source, List.page = owner, source, nil
	owner:SetOpen(true)
	List.frame:Show()
	List.Fill()
	Bar.Note()
end

function List.Shown() return List.owner ~= nil end

-- The rows up now, for whoever looks: each its item.
function List.Rows()
	local rows = {}
	for index = 1, List.owner and List.shown or 0 do rows[index] = List.rows[index] end
	return rows
end

---------------------------------------------------------------------------
-- The layout, and Find
---------------------------------------------------------------------------

-- The layout you're on. A click opens the layouts, where whoever keeps them has a list to open.
Bar.layout = Caret()
Bar.layout.act = function()
	local picker = Picker()
	if picker then picker.Toggle() end
end
function Bar.layout:Refresh()
	local layouts, picker = Shy.Layouts, Picker()
	local row = layouts and layouts.Active and layouts.Active()
	Fit(self, row and ("Layout: " .. row.name) or "Layout")
	self:SetOpen(picker ~= nil and picker.Shown ~= nil and picker.Shown() == true)
end

-- Whoever keeps the layouts may stand a button of its own at the row's head in place of the rail's:
-- Bar.Hold("layout", make), where make(parent) returns it, made once. Bar.Hold("layout") is what stands there.
function Bar.Hold(key, make)
	if key ~= "layout" then return nil end
	if make and not Bar.held then
		Bar.held = make(body)
		Bar.held:SetHeight(L.ROW)
		Bar.layout:Hide()
		if bar:IsShown() then Bar.Pending() end
	end
	return Bar.held or Bar.layout
end

-- Find: only the pieces whose names hold what you type keep their outlines. Enter brings the best of them up,
-- whatever its group, and picks it.
local find = { text = "" }
local function Sift(text)
	find.text = text or ""
	find.found, find.ranked = nil, nil
	if find.text:find("%S") and Shy.Search then
		if not find.index then
			find.index = Shy.Search.New()
			HUD.Each(function(box)
				if box.mover and box.id and box.title then find.index:Add(box.id, { { box.title, 1 } }) end
			end)
		end
		local ids, n = find.index:Find(find.text)
		find.found, find.ranked = {}, {}
		for i = 1, n do
			find.found[ids[i]] = true
			find.ranked[i] = ids[i]
		end
	end
	Act.Movers()
end

function HUD.Sifted(box)
	return find.found ~= nil and not find.found[box.id]
end

Bar.find = UI.Input(body, nil, function() return find.text end, Sift,
	{ width = L.FIND, live = true, maxLetters = 24, placeholder = function() return "Find a piece" end })
Bar.find:SetHeight(L.ROW)
Bar.find.box:SetHeight(L.ROW)
Bar.find.box:HookScript("OnEnterPressed", function(self)
	local ranked = find.ranked or {}
	self:SetText("")
	Sift("")
	for _, id in ipairs(ranked) do
		local box = HUD.Find(id)
		if box and box.mover then
			local _, got = HUD.OpenAt(box)
			if got then return end
		end
	end
end)

---------------------------------------------------------------------------
-- Show
---------------------------------------------------------------------------

local function Groups() return HUD.Groups and HUD.Groups() or {} end

local function GroupOn(id)
	for _, group in ipairs(Groups()) do
		if group.id == id then return group.on == true end
	end
	return false
end

-- What Show's list holds: each group a switch with how many pieces it brings.
function Bar.ShowItems()
	local items = { { heading = "Also show" } }
	for _, group in ipairs(Groups()) do
		local id = group.id
		if id == "everything" then items[#items + 1] = { divider = true } end
		items[#items + 1] = { text = group.label, detail = tostring(group.count), keep = true, id = id,
			disabled = group.count == 0 and not group.on,
			on = function() return GroupOn(id) end,
			click = function() HUD.SetGroup(id, not GroupOn(id)) end }
	end
	return items
end

-- The button says how many are on, in a pill after its word: "Show", and nil, a count or "all".
local function ShowWords()
	if not HUD.GroupsOn then return "Show", nil end
	local on, all = HUD.GroupsOn()
	if all then return "Show", "all" end
	return "Show", on > 0 and tostring(on) or nil
end

Bar.show = Caret()
Bar.show.act = function(self) List.Open(self, Bar.ShowItems) end
-- (Its count stands between its word and its caret.)
function Bar.show:Says(text, count)
	self.counted = count
	Fit(self, text, count)
end

---------------------------------------------------------------------------
-- What you did
---------------------------------------------------------------------------

local function Undo() return HUD.Undo end

-- An arrow: its hover names the step it takes, which can't be seen.
local function Arrow(again, fn)
	local b = UI.GlyphButton(body, Shy.MEDIA .. "MenuGlyphs", L.ROW, fn, { glyph = L.GLYPH })
	local c = UI.MenuGlyph("back")[1].coords
	if again then b.glyph:SetTexCoord(c[2], c[1], c[3], c[4]) else b.glyph:SetTexCoord(c[1], c[2], c[3], c[4]) end
	-- (On the button's middle, and in the ink the row's words wear: one strength along the row.)
	b.glyph:ClearAllPoints()
	b.glyph:SetPoint("CENTER", 0, L.GLYPH * L.LIFT)
	b:SetRest(C.text)
	b:SetMotionScriptsWhileDisabled(true)
	b:HookScript("OnEnter", function(self)
		if self.step then UI.Tip(self, self.step) end
	end)
	b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- (With no step to take its glyph is dim. The button stays a button.)
	function b:SetStep(step)
		self.step = step
		local on = step ~= nil
		if self:IsEnabled() ~= on then self:SetEnabled(on) end
		self.glyph:SetAlpha(on and 1 or L.DIM)
	end
	return b
end

Bar.undo = Arrow(false, function()
	if Undo() then Undo().Back() end
end)
Bar.redo = Arrow(true, function()
	if Undo() then Undo().Again() end
end)
Bar.rule = body:CreateTexture(nil, "ARTWORK")
Bar.rule:SetColorTexture(1, 1, 1, 1)
Bar.rule:SetSize(1, L.ROW - 8)
UI.Paint(Bar.rule, C.border)

function Bar.History()
	local undo = Undo()
	local back, again
	if undo then back, again = undo.Says() end
	Bar.undo:SetStep(back and ("Undo: " .. back) or nil)
	Bar.redo:SetStep(again and ("Redo: " .. again) or nil)
end

---------------------------------------------------------------------------
-- More
---------------------------------------------------------------------------

-- The grid's own switches, the ones in the settings: one thing, one switch, in two places.
local function Grid(key) return core.db and core.db.grid and core.db.grid[key] end
local function Change(key, value) Shy.Settings.Change("Core", key, value) end

-- Every control of the mode in one place, where you ask for it.
Bar.KEYS = {
	"Click a piece to pick it. Drag it to move it.",
	"Drag a corner or a side to size it.",
	"Drop it against another piece and the two stay together.",
	"Click again in the same spot for the piece under it.",
	"Arrow keys move the picked piece by one. With Shift, by half a grid step.",
	"Hold Shift while you drag and nothing snaps.",
	"Ctrl-Z takes a step back. Ctrl-Y takes it again.",
	HUD.BARE.says .. " to see your screen without the outlines.",
	"Esc or your key when you're done.",
}
Bar.CONTROLS = table.concat(Bar.KEYS, "\n")

-- The game's Edit Mode opens right only from the game's own code: the row is a secure one, typing its command.
-- Written from addon code since the last reload it opens broken, so the row reloads first.
function Bar.GameRow()
	local written = HUD.EditModeWritten()
	return { text = written and HUD.RELOAD_FIRST[1] or "The game's Edit Mode",
		secure = { type = "macro", macrotext = written and SLASH_RELOAD1 or SLASH_EDITMODE1 } },
		written and { text = HUD.RELOAD_FIRST[2], info = true } or nil
end

function Bar.MoreItems()
	local ours = HUD.Ours()
	local undo = Undo()
	local items = {}
	local function Add(item) items[#items + 1] = item end
	-- (The arrows, where the rail had no room for them.)
	if Bar.narrow and not Bar.narrow.arrows then
		Add({ text = Bar.undo.step or "Undo", disabled = Bar.undo.step == nil, click = function() if Undo() then Undo().Back() end end })
		Add({ text = Bar.redo.step or "Redo", disabled = Bar.redo.step == nil, click = function() if Undo() then Undo().Again() end end })
		Add({ divider = true })
	end
	if ours then
		-- (The grid shows while a piece is in your hand.)
		local grid = Grid("shown") ~= false
		Add({ text = "Grid while moving", keep = true, on = function() return Grid("shown") ~= false end,
			click = function() Change("grid.shown", Grid("shown") == false) end })
		-- (Its spacing and its snap are the grid's: with no grid there is neither. A piece still lines up with the
		-- others and the screen's middle.)
		local entry = grid and Shy.Settings.Entry and Shy.Settings.Entry("Core", "grid.step")
		local e = entry and entry.e
		if e and e.min and e.max and Shy.Grid then
			local function Spacing() return Whole((Shy.Grid.Lines())) end
			Add({ text = "Grid spacing", value = function() return tostring(Spacing()) end,
				step = function(by)
					local to = max(e.min, math.min(e.max, Spacing() + by * (e.step or 1)))
					if to ~= Spacing() then Change("grid.step", to) end
				end })
		end
		if grid then
			Add({ text = "Snap to the grid", keep = true, on = function() return Grid("snap") ~= false end,
				click = function() Change("grid.snap", Grid("snap") == false) end })
		end
	end
	Add({ divider = true })
	Add({ text = "Set a key", detail = Key.Text(), click = function() Key.Listen() end })
	local keys = {}
	for i, line in ipairs(Bar.KEYS) do keys[i] = { text = line, info = true } end
	Add({ text = "Mouse and keys", items = keys })
	Add({ divider = true })
	Add({ text = "Undo this whole visit", disabled = not (undo and (undo.Changed() or 0) > 0),
		click = function() if Undo() then Undo().PutBack() end end })
	-- (It asks first: the row opens what it does, and the one that does it.)
	Add({ text = "Reset every piece", items = {
		{ text = L.RESET[1], info = true },
		{ text = L.RESET[2], info = true },
		{ text = "Reset them all", click = function() HUD.ResetAll() end },
	} })
	if not ours then
		Add({ divider = true })
		local row, why = Bar.GameRow()
		Add(row)
		if why then Add(why) end
	end
	return items
end

Bar.more = Caret()
Bar.more.act = function(self) List.Open(self, Bar.MoreItems) end
Fit(Bar.more, "More")

---------------------------------------------------------------------------
-- Revert, Done
---------------------------------------------------------------------------

-- Whether something waits to be kept, and how much.
local function Waits()
	local editor = HUD.Editor
	if not (HUD.Ours() and editor ~= nil and editor.Own() and editor.Pending()) then return false, 0 end
	return true, math.min(L.COUNT, editor.Waiting and editor.Waiting() or 0)
end

-- What went into the game's layout with what you kept, counted; nil when nothing of the game's did.
function Bar.Wrote(wrote)
	local parts = {}
	if wrote and wrote.settings > 0 then parts[#parts + 1] = wrote.settings .. (wrote.settings == 1 and " setting" or " settings") end
	if wrote and wrote.places > 0 then parts[#parts + 1] = wrote.places .. (wrote.places == 1 and " place" or " places") end
	if #parts == 0 then return nil end
	return table.concat(parts, " and ") .. " in the game's layout"
end

-- Said as Edit Mode closes, where you still see it: the head's line, or chat with no head. Bar.told: the last,
-- { title, under }.
function Bar.Tell(title, under)
	Bar.told = { title, under }
	local notices = Shy.Notices
	if notices and notices.Voice then
		notices.Voice("editmode", { priority = 5, hold = L.TOLD, glyph = "note", title = title, under = under })
	else
		core:Print(title .. ": " .. under .. ".")
	end
end

-- Done: what you changed is kept, the game's pieces into the game's layout with it, and Edit Mode closes. It never
-- asks. What went into the game's layout is said as it closes. (A piece of the game's a fight kept from being
-- written waits with nothing else changed: every Done of our own Edit Mode keeps.)
function Bar.Done()
	local under
	local editor = HUD.Editor
	if HUD.Ours() and editor and editor.Own() then
		local theirs = HUD.Theirs
		if theirs and theirs.S then theirs.S.wrote = nil end
		editor.Save()
		under = Bar.Wrote(theirs and theirs.S and theirs.S.wrote)
	end
	HUD.SetUnlocked(false)
	if under then Bar.Tell(L.SAVED, under) end
	return true
end

-- Leaving any other way (Esc, your key, a door out): with something waiting it asks once, in a small card of the
-- look under the rail's right end. Keep is Done, and Enter. Throw away puts it back and closes. Let go of (Esc, a
-- click anywhere else, a fight), the question leaves you arranging. after(): once Edit Mode has closed.
-- Bar.Leave returns whether it closed now.
local Ask = { PAD = 12, GAP = 10, SIZE = UI.TYPE.label }
Bar.Ask = Ask

function Ask.Close()
	if Ask.card then Ask.card:Hide() end
end

local function AskTake(keep)
	local after = Ask.after
	Ask.Close()
	if keep then
		Bar.Done()
	else
		HUD.Editor.Revert()
		HUD.SetUnlocked(false)
	end
	if after then after() end
end

-- As wide as its question or its two buttons, whichever is wider. Under the rail's right end, a seam off it, or
-- over it where the screen ends.
function Ask.Lay()
	local card = Ask.card
	Fit(card.yes)
	Fit(card.no)
	local words = Wide(card.text)
	local buttons = card.yes:GetWidth() + L.GAP + card.no:GetWidth()
	local tall = Ask.PAD + ceil(card.text:GetStringHeight() or 0) + Ask.GAP + L.ROW + Ask.PAD
	UI.BodyFit(card, max(words, buttons) + 2 * Ask.PAD, tall)
	local under = (bar:GetBottom() or 0) - List.OFF - card:GetHeight() >= 0
	card:ClearAllPoints()
	if under then
		card:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -List.OFF)
	else
		card:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, List.OFF)
	end
end

local function AskCard()
	local card = Ask.card
	if card then return card end
	card = CreateFrame("Frame", nil, bar)
	card:SetFrameLevel(bar:GetFrameLevel() + 20)
	card:EnableMouse(true)
	card:SetClampedToScreen(true)
	card:Hide()
	UI.Panel(card, CARD)
	local on = UI.Body(card)
	card.text = UI.Text(on, L.ASK, Ask.SIZE, true, C.text)
	card.text:SetPoint("TOPLEFT", Ask.PAD, -Ask.PAD)
	card.no = Button(L.THROW, function() AskTake(false) end, on)
	card.no:SetPoint("BOTTOMRIGHT", -Ask.PAD, Ask.PAD)
	card.yes = Button(L.KEEP, function() AskTake(true) end, on)
	card.yes:SetPoint("RIGHT", card.no, "LEFT", -L.GAP, 0)
	card.yes:SetPrimary(true)
	-- (It has the keyboard while it is up.)
	card:SetScript("OnKeyDown", function(_, key)
		if key == "ENTER" then
			AskTake(true)
		elseif key == "ESCAPE" then
			Ask.Close()
		end
	end)
	card:SetScript("OnShow", function(self)
		self:RegisterEvent("GLOBAL_MOUSE_DOWN")
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		self:EnableKeyboard(true)
	end)
	card:SetScript("OnHide", function(self)
		Ask.up, Ask.after = nil, nil
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		self:UnregisterEvent("PLAYER_REGEN_DISABLED")
		self:EnableKeyboard(false)
		Bar.Note()
	end)
	card:SetScript("OnEvent", function(self, event)
		-- (The click that asked, heard the same frame, is not a click elsewhere.)
		if event == "GLOBAL_MOUSE_DOWN" and (Ask.at == GetTime() or self:IsMouseOver()) then return end
		Ask.Close()
	end)
	Ask.card = card
	return card
end

function Bar.Leave(after)
	-- (Asked again while it asks: the question is let go.)
	if Ask.up then
		Ask.Close()
		return false
	end
	if not Waits() then
		HUD.SetUnlocked(false)
		if after then after() end
		return true
	end
	List.Close()
	local card = AskCard()
	Ask.up, Ask.after, Ask.at = true, after, GetTime()
	card:Show()
	Ask.Lay()
	card:Raise()
	Bar.Note()
	return false
end

Bar.done = Button("Done", function() Bar.Done() end)
Bar.done:SetPoint("RIGHT", body, "RIGHT", -L.PAD, 0)
Bar.done:SetPrimary(true)
-- (How much waits, in a pill after its word.)
function Bar.done:Says(count)
	self.counted = count
	Fit(self, "Done", count)
end

Bar.revert = Button("Revert", function()
	HUD.Editor.Revert()
	Bar.Say("Back to how it was.")
end)
Bar.revert:SetPoint("RIGHT", Bar.done, "LEFT", -L.GAP, 0)

---------------------------------------------------------------------------
-- A few words under the rail
---------------------------------------------------------------------------

local note = CreateFrame("Frame", nil, bar)
note:SetHeight(L.NOTE.TALL)
note:Hide()
UI.Panel(note, { looks = true, brackets = false, line = false })
Bar.note = note
Bar.says = UI.Text(note, "", UI.TYPE.body, false, C.text)
Bar.says:SetPoint("LEFT", L.NOTE.PAD, 0)
Bar.says:SetWordWrap(false)

-- What you have done once (ShyCoreDB.layoutTaught): picked a piece.
local Teach = {}
Bar.Teach = Teach
local function Taught()
	return core.db.layoutTaught or {}
end
function Teach.Learned(what)
	if Taught()[what] then return end
	core.db.layoutTaught = core.db.layoutTaught or {}
	core.db.layoutTaught[what] = true
end

-- The words, the first there are: what was just said, a key waited for, how to begin. Under the rail, or over it
-- where the screen ends.
function Bar.Note()
	local words, alert = Bar.said, Bar.alert
	if not words and Key.Listening() then words = L.PRESS end
	if not words and not Taught().pick then words = L.TAUGHT end
	-- (A list or the layouts hang where the words stand: they wait.)
	local picker = Picker()
	if List.Shown() or Bar.Ask.up or (picker and picker.Shown and picker.Shown()) then words = nil end
	Bar.says:SetText(words or "")
	UI.Ink(Bar.says, words and alert and C.alert or C.text)
	note:SetShown(words ~= nil)
	if not words then return end
	note:SetWidth(ceil(Bar.says:GetStringWidth() or 0) + 2 * L.NOTE.PAD)
	local under = not Bar.at or Bar.at[2] - (Bar.tall or 0) - L.NOTE.OFF - L.NOTE.TALL >= 0
	if note.under ~= under then
		note.under = under
		note:ClearAllPoints()
		if under then
			note:SetPoint("TOP", bar, "BOTTOM", 0, -L.NOTE.OFF)
		else
			note:SetPoint("BOTTOM", bar, "TOP", 0, L.NOTE.OFF)
		end
	end
end

-- A few words on what just happened, for a few seconds. `stay`: until something else is said.
function Bar.Say(text, alert, stay)
	Bar.said, Bar.alert = text, text ~= nil and alert or nil
	Bar.stamp = (Bar.stamp or 0) + 1
	if text and not stay then
		local stamp = Bar.stamp
		C_Timer.After(L.SAID, function()
			if Bar.stamp == stamp then Bar.Say(nil) end
		end)
	end
	Bar.Note()
end

-- A layout of the game's with no places of ours yet (a new one, a pasted one): said once, where you are looking.
Shy:On("SHY_HUD_SET", function()
	if bar:IsShown() then Bar.Say("New layout. Your pieces start where they stood.") end
end)

Shy:On("SHY_HUD_MATCH", function(box, _, said)
	if not bar:IsShown() then return end
	if box then Bar.Say(L.MATCH, false, true) else Bar.Say(said) end
end)

---------------------------------------------------------------------------
-- The row
---------------------------------------------------------------------------

-- The row laid from the left with Find `find` wide, with the arrows or without: `place` stands each control.
-- Returns how wide the row is with what stands at its right.
local laying = { x = 0, place = false }   -- (the row being laid: where the next control stands, and whether to stand it)
local function Put(widget, wide, gap)
	if laying.place then
		widget:ClearAllPoints()
		widget:SetPoint("LEFT", body, "LEFT", laying.x, 0)
	end
	laying.x = laying.x + wide + (gap or L.GAP)
end

local function Row(find, arrows, right, place)
	laying.x, laying.place = L.PAD, place == true
	local lead = Bar.Hold("layout")
	if lead:IsShown() then Put(lead, lead:GetWidth()) end
	Put(Bar.find, find)
	Put(Bar.show, Bar.show:GetWidth(), arrows and L.RULE or L.GAP)
	if arrows then
		Put(Bar.rule, 1, L.RULE)
		Put(Bar.undo, L.ROW, 2)
		Put(Bar.redo, L.ROW)
	end
	Put(Bar.more, Bar.more:GetWidth(), L.MID)
	return laying.x + right + L.PAD
end

-- The rail as things stand: its words, what is on it, and each control's place. Every button is measured again
-- each time, in the font it wears now. Too wide for the screen, Find narrows first, then undo and redo go into
-- More. No label is ever cut.
function Bar.Lay()
	local pending, count = Waits()
	Bar.layout:SetShown(Picker() ~= nil and not Bar.held)
	if Bar.layout:IsShown() then Bar.layout:Refresh() end
	Bar.show:Says(ShowWords())
	Fit(Bar.more)
	Bar.done:Says(count > 0 and tostring(count) or nil)
	Fit(Bar.revert)
	Bar.revert:SetShown(pending)
	local right = Bar.done:GetWidth()
	if pending then right = right + L.GAP + Bar.revert:GetWidth() end

	local il, it, ir, ib = UI.BodyIn(rail)
	local room = UIParent:GetWidth() - 2 * L.EDGE - il - ir
	local find, arrows = L.FIND, true
	local need = Row(find, arrows, right)
	if need > room then
		find = max(L.FIND_LEAST, find - (need - room))
		need = Row(find, arrows, right)
	end
	if need > room then
		arrows = false
		need = Row(find, arrows, right)
	end
	Bar.narrow = Bar.narrow or {}
	Bar.narrow.find, Bar.narrow.arrows = find, arrows
	Bar.find:SetWidth(find)
	Bar.undo:SetShown(arrows)
	Bar.redo:SetShown(arrows)
	Bar.rule:SetShown(arrows)
	Row(find, arrows, right, true)
	Bar.wide, Bar.tall = need + il + ir, L.ROW + 2 * L.PAD + it + ib
end

function Bar.Size()
	return Bar.wide or 0, Bar.tall or 0, Bar.tall or 0
end

-- Where it stands until you put it somewhere: the top's middle, or right under the piece that stands there. Its
-- middle across and its top.
local spot = {}   -- (the rail's rect being tried, and the lowest foot of what stands in it)
local function Under(box)
	if box.window or not Act.Showing(box) then return end
	local l, b, w, h = Act.Rect(Act.Face(box))
	if l and l < spot.left + spot.width and l + w > spot.left and b < spot.top + L.OFF and b + h > spot.top - spot.tall then
		spot.under = math.min(spot.under or b, b)
	end
end

function Bar.Spot()
	local width, tall = Bar.Size()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local x, top = sw / 2, sh - L.TOP
	local left = x - width / 2
	for _ = 1, L.TRIES do
		spot.left, spot.width, spot.top, spot.tall, spot.under = left, width, top, tall, nil
		HUD.Each(Under)
		local under = spot.under
		if not under then return x, top end
		top = under - L.OFF
		-- (Pieces all the way down: the top it is, over what stands there.)
		if top - tall < sh / 2 then return x, sh - L.TOP end
	end
	return x, top
end

-- Bar.at: where it stands, its middle across and its top.
function Bar.Place()
	local saved = Bar.Saved()
	local width, tall = Bar.Size()
	bar:SetSize(width, tall)
	if Bar.moving then return end
	local x, top = saved.x, saved.top
	if not x then x, top = Bar.Spot() end
	Bar.at = Bar.at or {}
	Bar.at[1], Bar.at[2] = x, top
	bar:SetClampRectInsets(0, 0, 0, 0)
	bar:ClearAllPoints()
	bar:SetPoint("TOP", UIParent, "BOTTOMLEFT", x, top)
	Bar.Note()
end

-- The rail reads the picked piece again: another one picked lets go of a match in hand, and the first is learned.
function Bar.Readout()
	local box = Act.Selected()
	if box ~= Bar.picked then
		Bar.picked = box
		if HUD.Match then HUD.Match.End() end
		if box then Teach.Learned("pick") end
	end
	Bar.History()
	Bar.Note()
end

-- Something waits to be kept, or no longer, or more of it does: the rail is laid again where it stands.
function Bar.Pending()
	if not bar:IsShown() then return end
	Bar.Lay()
	Bar.Place()
end
Shy:On("SHY_HUD_PENDING", Bar.Pending)
Shy:On("SHY_HUD_GROUPS", Bar.Pending)
Shy:On("SHY_LAYOUTS", Bar.Pending)
Shy:On("SHY_BODY", function(f)
	if f == rail then Bar.Pending() end
end)

-- Whatever can change how wide words are: the font on screen, the look (its font, and the room inside its edge),
-- the UI's scale. Every button is measured again, the panel's too, and the rail is laid. Shut, the rail is measured
-- again as it next shows (the panel, up beside the game's Edit Mode without it, is written now: it is up).
function Bar.Fresh()
	Bar.Refit()
	Bar.Pending()
	if Ask.up then Ask.Lay() end
end
function Bar.Relay()
	if not Shy.WhenSeen(bar, Bar, Bar.Fresh) then Bar.Fresh() end
	local panel = HUD.Panel
	if panel and panel.Refresh then panel.Refresh() end
end
Shy:On("SHY_FONT", Bar.Relay)
Shy:On("SHY_THEME", Bar.Relay)
local scaled = CreateFrame("Frame")
scaled:RegisterEvent("UI_SCALE_CHANGED")
scaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaled:SetScript("OnEvent", Bar.Relay)
-- (Shown: once more a frame on. Words measured before their font was loaded, or as the rail was made, measure
-- wrong, and nothing says when the font is there.)
local settling = false
bar:HookScript("OnShow", function()
	if settling then return end
	settling = true
	C_Timer.After(0, function()
		settling = false
		Bar.Relay()
	end)
end)

-- Done counts what waits: counted again a frame after anything moved, once.
local counting = false
local function Count()
	if counting or not bar:IsShown() then return end
	counting = true
	C_Timer.After(0, function()
		counting = false
		local _, count = Waits()
		if bar:IsShown() and Bar.done.counted ~= (count > 0 and tostring(count) or nil) then Bar.Pending() end
	end)
end
Shy:On("SHY_HUD_MOVED", Count)
Shy:On("SHY_HUD_UNDO", Count)
Shy:On("SHY_HUD_THEIRS", Count)

-- (A step taken back or again: the arrows name the next.)
Shy:On("SHY_HUD_UNDO", function()
	if bar:IsShown() then Bar.Readout() end
end)

---------------------------------------------------------------------------
-- Out of the way
---------------------------------------------------------------------------

-- A piece in your hand: the rail steps back to a quarter strength, and comes back as you let go.
local hand = CreateFrame("Frame")
local function Back(on)
	on = on and true or false
	if Bar.stepped == on then return end
	Bar.stepped = on
	bar:SetAlpha(on and L.BACK or 1)
	if on then hand:RegisterEvent("GLOBAL_MOUSE_UP") else hand:UnregisterEvent("GLOBAL_MOUSE_UP") end
end
hand:SetScript("OnEvent", function() Back(false) end)
local function Taken(box)
	if type(box) == "table" and HUD.InHand and HUD.InHand() then Back(true) end
end
Shy:On("SHY_HUD_MOVING", Taken)
Shy:On("SHY_HUD_SIZING", Taken)
Shy:On("SHY_HUD_DRAGGING", function() Back(true) end)
Shy:On("SHY_HUD_MOVED", function()
	if not (HUD.InHand and HUD.InHand()) then Back(false) end
end)

---------------------------------------------------------------------------
-- The keys, and the mode opening and closing
---------------------------------------------------------------------------

local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	-- (Esc closes a list that is up, and nothing else.)
	if key == "ESCAPE" and List.Shown() then
		List.Close()
		return true
	end
	local leaving = key == "ESCAPE" and not HUD.IsAlongside() and not (HUD.Match and HUD.Match.Now())
	if Keys ~= nil and Keys(key) then return true end
	-- (Esc closes a piece's panel first. Then it leaves, and what waits is asked about first.)
	if leaving then
		local panel = HUD.Panel
		if not Ask.up and panel and panel.Wanted and panel.Wanted() then
			panel.Close()
		else
			Bar.Leave()
		end
		return true
	end
	return false
end

-- (A click on a bare part of the rail closes a piece's panel. The rail is still taken by it.)
bar:HookScript("OnMouseDown", function(_, button)
	local panel = HUD.Panel
	if button == "LeftButton" and panel and panel.Wanted and panel.Wanted() then panel.Close() end
end)

-- (Its key closing it leaves the way Esc does.)
local Toggle = HUD.Toggle
function HUD.Toggle()
	if HUD.IsUnlocked() and not HUD.IsAlongside() then
		Bar.Leave()
		return
	end
	return Toggle()
end

Shy:On("SHY_HUD_LAYOUT", function(on)
	find.index, find.found, find.ranked, find.text = nil, nil, nil, ""
	if Bar.find.box:GetText() ~= "" then Bar.find.box:SetText("") end
	if Key.Listening() then KeyDone() end
	Bar.said, Bar.alert, Bar.picked = nil, nil, nil
	Ask.Close()
	Bar.stamp = (Bar.stamp or 0) + 1
	Back(false)
	List.Close()
	if not on then Bar.find.box:ClearFocus() end
end)

---------------------------------------------------------------------------
-- A layout of your own
---------------------------------------------------------------------------

-- A preset can't be changed. A layout of your own made from the one you're on, by whoever keeps the layouts: the
-- game's pieces can be kept in that one. Returns whether it was made, and why not.
function Bar.OwnLayout()
	local layouts = Shy.Layouts
	if not (layouts and layouts.New and layouts.NameFree) then return false end
	local ok, why = layouts.New(layouts.NameFree("My layout"), "account")
	-- (What you moved of the game's on the preset came along kept with ours: it is written into the new one now.)
	local editor, theirs = HUD.Editor, HUD.Theirs
	if ok and editor and editor.Own() and theirs and #theirs.Waiting() > 0 then editor.Save() end
	Bar.Say(ok and "You're on a layout of your own now." or why, not ok)
	return ok, why
end

---------------------------------------------------------------------------
-- The game's Edit Mode chosen: your key opens it
---------------------------------------------------------------------------
-- The game's Edit Mode opens right only from the game's own code. So while it is the one chosen, your key presses
-- a secure button of ours that types the game's own command. The key is handed over out of a fight, as the choice
-- or the key changes. A press that opened nothing says so in the error list.
local Game = { NAME = "ShyEditModeKey", MISSED = "Your Edit Mode key didn't open the game's Edit Mode." }
Bar.Game = Game

local function GameButton()
	if Game.button then return Game.button end
	local b = CreateFrame("Button", Game.NAME, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", SLASH_EDITMODE1)
	-- (Edit Mode written from addon code since the last reload opens broken: the press asks for the reload.)
	b:SetScript("PreClick", function(self)
		if InCombatLockdown() then return end
		self:SetAttribute("macrotext", HUD.EditModeWritten() and "" or SLASH_EDITMODE1)
	end)
	b:SetScript("PostClick", function(_, _, down)
		if down or InCombatLockdown() then return end
		if HUD.EditModeWritten() then
			Shy.Reload(HUD.RELOAD_FIRST[2])
		elseif HUD.EditModeUsable() and not EditModeManagerFrame:IsShown() then
			geterrorhandler()(Game.MISSED)
		end
	end)
	Game.button = b
	return b
end

-- Whose the key is now. In a fight it waits for the fight's end.
function Game.Hand()
	if InCombatLockdown() then
		Game.owed = true
		return
	end
	Game.owed = nil
	local ours = HUD.Ours()
	if ours and not Game.button then return end
	local b = GameButton()
	ClearOverrideBindings(b)
	Game.keys = 0
	if ours then return end
	for _, key in ipairs({ GetBindingKey(Key.ACTION) }) do
		SetOverrideBindingClick(b, false, key, Game.NAME, "LeftButton")
		Game.keys = Game.keys + 1
	end
end

Game.events = CreateFrame("Frame")
Game.events:RegisterEvent("UPDATE_BINDINGS")
Game.events:RegisterEvent("PLAYER_REGEN_ENABLED")
Game.events:RegisterEvent("PLAYER_ENTERING_WORLD")
Game.events:SetScript("OnEvent", function(_, event)
	if event ~= "PLAYER_REGEN_ENABLED" or Game.owed then Game.Hand() end
end)
Shy:On("SHY_LOGIN", Game.Hand)
Shy:On("SHY_SETTING", function(_, key)
	if key == "editMode" then Game.Hand() end
end)

---------------------------------------------------------------------------
-- Beside the game's Edit Mode
---------------------------------------------------------------------------
-- There is one Save there: the game's, in its window. It answers for the game's pieces alone, and nothing of ours
-- may light it or press it. So while something of ours waits and the game's own Save is at rest, a lit Save of ours
-- stands exactly over it in the same dress, and a Revert over its Revert All Changes: a click keeps or reverts
-- yours. While the game's Save is lit (something of the game's changed too) ours stand down: its Save keeps yours
-- with its own, and its Revert takes both back. Ours are anchored over the game's buttons, never made part of its
-- window, and the game's buttons are never touched, hidden, enabled or clicked.
-- Closing with only yours waiting, the game asks nothing: yours stay as they stand, and a line says so.
local Beside = { covers = {}, OVER = 5, LOOK = 0.1, TEMPLATE = "EditModeManagerFrameButtonTemplate",
	KEPT = "Edit Mode closed. What you moved is kept." }
Bar.Beside = Beside

-- The game's two buttons, by ours' names.
function Beside.Theirs(key)
	local manager = EditModeManagerFrame
	if key == "save" then return manager.SaveChangesButton end
	return manager.RevertAllChangesButton
end

-- Something of ours waits beside the game's Edit Mode.
function Beside.Waits()
	local editor = HUD.Editor
	return HUD.IsAlongside() and editor ~= nil and editor.Pending() == true
end

-- Ours stand over the game's: yours wait, its own Save is at rest and its window is up.
function Beside.Covers()
	if not Beside.Waits() or InCombatLockdown() then return false end
	local theirs = Beside.Theirs("save")
	return theirs ~= nil and theirs:IsVisible() and not theirs:IsEnabled()
end

-- Whoever dresses the game's Edit Mode window dresses ours the same: Beside.dress(button), then Beside.Dress().
function Beside.Dress()
	if not Beside.dress then return end
	for _, cover in pairs(Beside.covers) do Beside.dress(cover) end
end

local function Cover(key, click)
	local cover = Beside.covers[key]
	if not cover then
		cover = CreateFrame("Button", nil, UIParent, Beside.TEMPLATE)
		cover:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
			click()
			Beside.Look()
		end)
		cover:Hide()
		Beside.covers[key] = cover
		if Beside.dress then Beside.dress(cover) end
	end
	return cover
end

-- As the game's button stands now: its place, size, words and level, over it.
local function Over(cover, theirs)
	if cover.over ~= theirs then
		cover.over = theirs
		cover:ClearAllPoints()
		cover:SetAllPoints(theirs)
		cover:SetFrameStrata(theirs:GetFrameStrata())
	end
	local level = theirs:GetFrameLevel() + Beside.OVER
	if cover:GetFrameLevel() ~= level then cover:SetFrameLevel(level) end
	local scale = theirs:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if cover.scaled ~= scale then
		cover.scaled = scale
		cover:SetScale(scale)
	end
	local text = theirs:GetText()
	if cover.said ~= text then
		cover.said = text
		cover:SetText(text or "")
	end
end

-- (Nothing tells an addon as the game's Save lights or goes dark: looked at while yours wait, and only then.)
local watch = CreateFrame("Frame")
Beside.watch = watch
watch:Hide()
watch.since = 0
watch:SetScript("OnUpdate", Shy.Clocked("hud: the game's Save, while yours wait", function(self, elapsed)
	self.since = self.since + elapsed
	if self.since < Beside.LOOK then return end
	self.since = 0
	Beside.Look()
end))

function Beside.Look()
	local waits = Beside.Waits()
	watch:SetShown(waits)
	local over = waits and Beside.Covers()
	if not over then
		for _, cover in pairs(Beside.covers) do cover:Hide() end
		return
	end
	local save = Cover("save", function() HUD.Editor.Save() end)
	local revert = Cover("revert", function() HUD.Editor.Revert() end)
	Over(save, Beside.Theirs("save"))
	Over(revert, Beside.Theirs("revert"))
	save:Show()
	revert:Show()
end

-- Closed with yours still waiting (the game asks only about its own): they stay as they stand, said once.
local function Closed()
	if Beside.told == GetTime() then return end
	Beside.told = GetTime()
	core:Print(Beside.KEPT)
end
-- (Heard before or after the visit ends, whichever the game calls first. The game's Edit Mode says it is over
-- before it tells anyone: a Save or a Revert, which also leave nothing waiting, come while it is still on.)
Shy:On("SHY_HUD_PENDING", function(pending)
	if not pending and Beside.waited and EditModeManagerFrame.editModeActive == false then Closed() end
	Beside.waited = pending and HUD.IsAlongside()
	Beside.Look()
end)
EventRegistry:RegisterCallback("EditMode.Exit", function()
	if Beside.waited then Closed() end
	Beside.waited = false
	Beside.Look()
end, Beside)
Shy:On("SHY_HUD_LAYOUT", Beside.Look)
