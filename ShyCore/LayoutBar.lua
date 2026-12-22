-- The rail you arrange the screen with: Edit Mode's one row.
--
--   Layout: <name>   Find a piece   Show 2   More            Undo  Redo  Reset  Revert  Done 2
--
-- It wears the look. It stands at the top's middle, or right under the piece that stands there (Bar.Spot). Drag it
-- by any bare part and it stays where you put it.
--
-- Edit Mode is ours (HUD.Ours): Done keeps what you changed and closes, and counts what waits. Undo and Redo take a
-- step back and again; each names its step in its hover. Reset puts the layout you're on back to its defaults (every
-- piece's place, size and dock as the layout's plan has them), after one short question. Revert puts everything back
-- as it was when Edit Mode opened (as it was last kept). Both are one step Undo takes back. Revert is dim while
-- nothing waits. Esc, your key or a door out with something waiting asks once: Keep, or Throw away. Done never asks.
--
-- Show lists the groups that come up only when asked for. More holds what you set once: the grid and your key. Both
-- open the kit's menu (UI.Menu). With the game's Edit Mode chosen nothing waits, there is no grid, and More opens the
-- game's.
--
-- Under the rail the keys' legend (UI.KeyLegend) says what no click shows, for what you're doing: a piece in your
-- hand, the key that lets go of the snap; a piece picked, the nudge; else the mode's own keys (Bar.LEGEND). Under
-- it a few words when there is something to say: how to begin, until your first pick, and what an action just did,
-- for a few seconds. While a piece is in your hand the rail steps back to a quarter strength.
-- Too wide for the screen, Find narrows, then goes into More, then Undo and Redo do, then Reset. Revert and Done
-- never move. It is never two rows.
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

-- PAD, ROW: the row and the room round it. GAP: between two controls. MID: the least between More and what stands
-- at the right. IN: the room at each end of a button, before its words and after its last part. AFTER: between a
-- button's words, its count and its caret. CARET: the caret's size, and its place against the middle of the words'
-- line. TOP, EDGE: off the screen's top and sides. OFF: under a piece it stands below. SAID: seconds a line stays.
-- TOLD: seconds the head says what closing saved. BACK: its strength while a piece is in your hand.
local L = { PAD = 8, ROW = 24, GAP = 6, MID = 28, IN = 10, AFTER = 6, FIND = 190, FIND_LEAST = 96,
	CARET = { size = UI.MENU_BUTTON.caret, y = UI.MENU_BUTTON.caretY },
	TOP = 40, EDGE = 8, OFF = 6, TRIES = 4, SAID = 4, BACK = 0.25, COUNT = 99,
	NOTE = { PAD = 10, TALL = 24, OFF = 4 },
	TAUGHT = "Click a piece to pick it. Drag it to move it.",
	ASK = "Keep what you changed?", KEEP = "Keep", THROW = "Throw away",
	SAVED = "Saved", TOLD = 5,
	PRESS = "Press the key you want. Esc keeps what you have.",
	MATCH = "Click the piece to match. Esc lets go.",
	REVERTED = "Back to how it was.",
	RESET = { ASK = "Reset this layout to its defaults?", YES = "Reset", NO = "Cancel",
		SAID = "Back to the layout's defaults." } }

local function Whole(v) return floor(v + 0.5) end

-- The rail's own housing, in the look, and the body its row stands on. A bar's housing, not a window's: a look that
-- gives its windows a title bar and a mark gives the rail neither. It is one row.
local rail = CreateFrame("Frame", nil, bar)
rail:SetAllPoints(bar)
UI.Panel(rail, { hud = true, slim = true, brackets = false, is = "tool" })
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
-- items, menu: the kit's menu it opens (UI.MenuButton's); none: its `act` says what a click does.
local function Caret(items, menu)
	return Bar.CaretInk(UI.MenuButton(body,
		{ plate = true, height = L.ROW, font = FONT, inset = L.IN, caretGap = L.AFTER, caretY = L.CARET.y,
			items = items, menu = menu }))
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
-- Show and More open the kit's menu (UI.Menu) under their buttons, its items as UI.Menu has them. One is up at a
-- time, and never with the layouts. The words under the rail wait while one is up.
local List = { OFF = 4 }
Bar.List = List

local function Picker() return Shy.Layouts and Shy.Layouts.Picker end

-- Whether Show's or More's menu is up.
function List.Shown()
	local owner = UI.MenuOwner()
	return owner ~= nil and (owner == Bar.show or owner == Bar.more)
end

function List.Close()
	if List.Shown() then UI.CloseMenu() end
end

-- A rail button's menu, as it opens and closes: the words under the rail wait while it is up.
List.MENU = {
	onShow = function() Bar.Note() end,
	onHide = function() Bar.Note() end,
}

-- Show and More: the layouts' window goes before the menu opens (closing, it puts away any menu up).
function List.Own(b)
	local open = b.Open
	function b:Open()
		local picker = Picker()
		if picker and picker.Shown and picker.Shown() and picker.Close then picker.Close() end
		open(self)
	end
	return b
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

-- Find where the rail has no room for it: in More, every piece you can pick, by name. A click brings it up and
-- picks it, as Enter does.
function Bar.FindItems()
	local items = {}
	HUD.Each(function(box)
		if box.mover and box.id and box.title then
			items[#items + 1] = { text = box.title, click = function() HUD.OpenAt(box) end }
		end
	end)
	table.sort(items, function(a, b) return a.text < b.text end)
	return items
end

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

Bar.show = List.Own(Caret(function() return Bar.ShowItems() end, List.MENU))
-- (Its count stands between its word and its caret.)
function Bar.show:Says(text, count)
	self.counted = count
	Fit(self, text, count)
end

---------------------------------------------------------------------------
-- What you did
---------------------------------------------------------------------------

local function Undo() return HUD.Undo end
local function StepBack() if Undo() then Undo().Back() end end
local function StepAgain() if Undo() then Undo().Again() end end

-- Undo or Redo: its hover names the step it takes, which can't be seen. Dim with no step to take.
local function Step(text, fn)
	local b = Button(text, fn)
	b:HookScript("OnEnter", function(self)
		if self.step and not self.dimmed and self:IsEnabled() then UI.Tip(self, self.step) end
	end)
	b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- step: the hover's words ("Undo: moved Buffs"); says: the step alone ("moved Buffs").
	function b:SetStep(step, says)
		self.step, self.says = step, says
		self:SetUsable(step ~= nil)
	end
	b:SetStep(nil)
	return b
end

Bar.undo = Step("Undo", StepBack)
Bar.redo = Step("Redo", StepAgain)

function Bar.History()
	local undo = Undo()
	local back, again
	if undo then back, again = undo.Says() end
	Bar.undo:SetStep(back and ("Undo: " .. back) or nil, back)
	Bar.redo:SetStep(again and ("Redo: " .. again) or nil, again)
end

-- Reset: the layout you're on as its plan starts it, one step Undo takes back. It asks first (Bar.AskReset).
function Bar.Reset()
	local undo = Undo()
	if not (undo and undo.Reset and undo.Reset()) then return false end
	Bar.Say(L.RESET.SAID)
	return true
end
Bar.reset = Button(L.RESET.YES, function() Bar.AskReset() end)

---------------------------------------------------------------------------
-- More
---------------------------------------------------------------------------

-- The grid's own switches, the ones in the settings: one thing, one switch, in two places.
local function Grid(key) return core.db and core.db.grid and core.db.grid[key] end
local function Change(key, value) Shy.Settings.Change("Core", key, value) end

-- The game's Edit Mode opens right only from the game's own code: the row is a secure one, typing its command.
-- Written from addon code since the last reload it opens broken, so the row reloads first, and its tip says why.
function Bar.GameRow()
	local written = HUD.EditModeWritten()
	return { text = written and HUD.RELOAD_FIRST[1] or "The game's Edit Mode",
		tip = written and HUD.RELOAD_FIRST[2] or nil,
		secure = { type = "macro", macrotext = written and SLASH_RELOAD1 or SLASH_EDITMODE1 } }
end

-- More's items, in the kit's menu. Nothing here repeats what the rail shows: Find, Undo, Redo and Reset come in only
-- while the rail has no room for them, in the order they left it.
function Bar.MoreItems()
	local ours = HUD.Ours()
	local narrow = Bar.narrow or {}
	local items = {}
	local function Add(item) items[#items + 1] = item end
	if narrow.find == 0 then Add({ text = "Find a piece", items = Bar.FindItems() }) end
	if narrow.arrows == false then
		Add({ text = "Undo", detail = Bar.undo.says, disabled = Bar.undo.step == nil, click = StepBack })
		Add({ text = "Redo", detail = Bar.redo.says, disabled = Bar.redo.step == nil, click = StepAgain })
	end
	if narrow.reset == false then Add({ text = L.RESET.YES, click = function() Bar.AskReset() end }) end
	Add({ divider = true })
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
			Add({ text = "Grid spacing", keep = true, info = true, slider = { min = e.min, max = e.max, step = e.step or 1,
				get = function() return Whole((Shy.Grid.Lines())) end,
				set = function(to)
					if to ~= Whole((Shy.Grid.Lines())) then Change("grid.step", to) end
				end } })
		end
		if grid then
			Add({ text = "Snap to the grid", keep = true, on = function() return Grid("snap") ~= false end,
				click = function() Change("grid.snap", Grid("snap") == false) end })
		end
		Add({ divider = true })
	end
	Add({ text = "Set a key", detail = Key.Text(), click = function() Key.Listen() end })
	if not ours then
		Add({ divider = true })
		Add(Bar.GameRow())
	end
	return items
end

Bar.more = List.Own(Caret(function() return Bar.MoreItems() end, List.MENU))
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

-- A question in a small card of the look under the rail's right end: its words and two buttons, the first lit and
-- taken by Enter. Let go of (Esc, a click anywhere else, a fight), it does nothing and leaves you arranging.
-- Two are asked. Leaving any other way than Done (Esc, your key, a door out) with something waiting: Keep is Done,
-- Throw away puts it back and closes; after(): once Edit Mode has closed. Bar.Leave returns whether it closed now.
-- And Reset: Reset does it, Cancel doesn't.
local Ask = { PAD = 12, GAP = 10, SIZE = UI.TYPE.label }
Bar.Ask = Ask
-- Each question: its words, its two buttons' words, and take(yes) for a click on either.
Ask.LEAVE = { text = L.ASK, yes = L.KEEP, no = L.THROW, take = function(keep)
	if keep then
		Bar.Done()
	else
		HUD.Editor.Revert()
		HUD.SetUnlocked(false)
	end
end }
Ask.RESET = { text = L.RESET.ASK, yes = L.RESET.YES, no = L.RESET.NO, take = function(yes)
	if yes then Bar.Reset() end
end }

function Ask.Close()
	if Ask.card then Ask.card:Hide() end
end

local function AskTake(yes)
	local spec, after = Ask.spec, Ask.after
	Ask.Close()
	if spec then spec.take(yes) end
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
		Ask.up, Ask.after, Ask.spec = nil, nil, nil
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

-- The question up, its words and buttons as `spec` has them.
local function AskOpen(spec, after)
	List.Close()
	local card = AskCard()
	Ask.spec, Ask.up, Ask.after, Ask.at = spec, true, after, GetTime()
	card.text:SetText(spec.text)
	Fit(card.yes, spec.yes)
	Fit(card.no, spec.no)
	card:Show()
	Ask.Lay()
	card:Raise()
	Bar.Note()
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
	AskOpen(Ask.LEAVE, after)
	return false
end

-- Reset asks first. Asked again while it asks, the question is let go.
function Bar.AskReset()
	if Ask.up and Ask.spec == Ask.RESET then
		Ask.Close()
		return
	end
	AskOpen(Ask.RESET)
end

Bar.done = Button("Done", function() Bar.Done() end)
Bar.done:SetPoint("RIGHT", body, "RIGHT", -L.PAD, 0)
Bar.done:SetPrimary(true)
-- (How much waits, in a pill after its word.)
function Bar.done:Says(count)
	self.counted = count
	Fit(self, "Done", count)
end

-- Revert: everything as it was when Edit Mode opened, one step Undo takes back. Dim while nothing waits.
Bar.revert = Button("Revert", function()
	HUD.Editor.Revert()
	Bar.Say(L.REVERTED)
end)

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
local Teach = { none = {} }   -- (none: read when nothing is learned yet, never written)
Bar.Teach = Teach
local function Taught()
	return core.db.layoutTaught or Teach.none
end
function Teach.Learned(what)
	if Taught()[what] then return end
	core.db.layoutTaught = core.db.layoutTaught or {}
	core.db.layoutTaught[what] = true
end

-- The keys' legend under the rail (UI.KeyLegend): what no click shows, for what you are doing now. A piece in your
-- hand: the key that lets go of the snap. A piece picked: the nudge, the piece under, Undo and Redo. Else: the
-- mode's own keys. Hidden while a list or the layouts hang there.
local CAP = { SHIFT = "Shift", CTRL = "Ctrl", ESC = "Esc", ARROWS = "Arrows", CLICK = "Click",
	BARE = HUD.BARE.key:sub(1, 1) .. HUD.BARE.key:sub(2):lower() }
Bar.LEGEND = {
	hand = { { keys = { CAP.SHIFT }, text = "No snap" } },
	picked = {
		{ keys = { CAP.ARROWS }, text = "Nudge" },
		{ keys = { CAP.SHIFT, CAP.ARROWS }, text = "Half a grid step" },
		{ keys = { CAP.CLICK }, text = "Again for the one under" },
		{ keys = { CAP.CTRL, "Z" }, text = "Undo" },
		{ keys = { CAP.CTRL, "Y" }, text = "Redo" },
	},
	rest = {
		{ keys = { CAP.BARE }, text = "No outlines" },
		{ keys = { CAP.CTRL, "Z" }, text = "Undo" },
		{ keys = { CAP.CTRL, "Y" }, text = "Redo" },
		{ keys = { CAP.ESC }, text = "Done" },
	},
}
local legend = UI.KeyLegend("editMode")
Bar.legend = legend
-- (Hidden with the rail, its caps kept as laid: the same keys next time only show again.)
bar:HookScript("OnHide", function() legend:Hide() end)
-- What the legend says now: "hand", "picked", "rest", or nil while it waits.
function Bar.LegendNow()
	if not bar:IsShown() then return nil end
	local picker = Picker()
	if List.Shown() or Bar.Ask.up or (picker and picker.Shown and picker.Shown()) then return nil end
	if Bar.stepped or (HUD.InHand and HUD.InHand()) then return "hand" end
	if Act.Selected() then return "picked" end
	return "rest"
end
-- Under the rail, or over it where the screen ends: `under` as the words have it.
function Bar.Legend(under)
	-- (Its caps are made a moment after Edit Mode first opens, in a frame of their own: the opening and the names
	-- laid the frame after are work enough.)
	if not Bar.legendReady then
		if not Bar.legendWait and Bar.LegendNow() then
			Bar.legendWait = true
			C_Timer.After(UI.MOTION.quick, function()
				Bar.legendReady = true
				Bar.Note()
			end)
		end
		return
	end
	local now = Bar.LegendNow()
	legend:Say(now and Bar.LEGEND[now] or nil)
	if not legend:IsShown() then return end
	if under == nil then under = not Bar.at or Bar.at[2] - (Bar.tall or 0) - L.NOTE.OFF - L.NOTE.TALL >= 0 end
	if legend.under ~= under then
		legend.under = under
		legend:ClearAllPoints()
		if under then
			legend:SetPoint("TOP", bar, "BOTTOM", 0, -L.NOTE.OFF)
		else
			legend:SetPoint("BOTTOM", bar, "TOP", 0, L.NOTE.OFF)
		end
	end
end

-- The words, the first there are: what was just said, a key waited for, how to begin. Under the rail (past the
-- legend), or over it where the screen ends.
function Bar.Note()
	local words, alert = Bar.said, Bar.alert
	if not words and Key.Listening() then words = L.PRESS end
	if not words and not Taught().pick then words = L.TAUGHT end
	-- (A list or the layouts hang where the words stand: they wait.)
	local picker = Picker()
	if List.Shown() or Bar.Ask.up or (picker and picker.Shown and picker.Shown()) then words = nil end
	local under = not Bar.at or Bar.at[2] - (Bar.tall or 0) - L.NOTE.OFF - L.NOTE.TALL >= 0
	Bar.Legend(under)
	Bar.says:SetText(words or "")
	-- (Inked once a color: the theme keeps it in that color from then on.)
	local ink = words and alert and C.alert or C.text
	if Bar.saysInk ~= ink then
		Bar.saysInk = ink
		UI.Ink(Bar.says, ink)
	end
	note:SetShown(words ~= nil)
	if not words then return end
	note:SetWidth(ceil(Bar.says:GetStringWidth() or 0) + 2 * L.NOTE.PAD)
	local after = legend:IsShown() and legend or bar
	if note.under ~= under or note.after ~= after then
		note.under, note.after = under, after
		note:ClearAllPoints()
		if under then
			note:SetPoint("TOP", after, "BOTTOM", 0, -L.NOTE.OFF)
		else
			note:SetPoint("BOTTOM", after, "TOP", 0, L.NOTE.OFF)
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

-- The row as `n` has it: { find = Find's width (0: in More), arrows = Undo and Redo on the rail, reset = Reset on
-- it }. The left end from the left (the layout, Find, Show, More), the right end from Done in (Done, Revert, then
-- Reset, Redo, Undo). `place` stands each control. Returns how wide the row is.
local laying = { x = 0, place = false }   -- (the row being laid: how far it has come from its end, and whether to stand each)
local function Put(widget, wide, gap)
	if laying.place then
		widget:ClearAllPoints()
		widget:SetPoint("LEFT", body, "LEFT", laying.x, 0)
	end
	laying.x = laying.x + wide + (gap or L.GAP)
end
local function PutRight(widget)
	if laying.place then
		widget:ClearAllPoints()
		widget:SetPoint("RIGHT", body, "RIGHT", -laying.x, 0)
	end
	laying.x = laying.x + widget:GetWidth() + L.GAP
end

local function Row(n, place)
	laying.x, laying.place = L.PAD, place == true
	local lead = Bar.Hold("layout")
	if lead:IsShown() then Put(lead, lead:GetWidth()) end
	if n.find > 0 then Put(Bar.find, n.find) end
	Put(Bar.show, Bar.show:GetWidth())
	Put(Bar.more, Bar.more:GetWidth(), L.MID)
	local left = laying.x
	laying.x = L.PAD
	PutRight(Bar.done)
	PutRight(Bar.revert)
	if n.reset then PutRight(Bar.reset) end
	if n.arrows then
		PutRight(Bar.redo)
		PutRight(Bar.undo)
	end
	return left + laying.x - L.GAP
end

-- The rail as things stand: its words, what is on it, and each control's place. Every button is measured again
-- each time, in the font it wears now. Too wide for the screen, what gives way does so in this order: Find narrows,
-- then goes into More, then Undo and Redo do, then Reset. Revert and Done never move. No label is ever cut.
local GIVES = { "find", "arrows", "reset" }
function Bar.Lay()
	local pending, count = Waits()
	Bar.layout:SetShown(Picker() ~= nil and not Bar.held)
	if Bar.layout:IsShown() then Bar.layout:Refresh() end
	Bar.show:Says(ShowWords())
	Fit(Bar.more)
	Bar.done:Says(count > 0 and tostring(count) or nil)
	Fit(Bar.revert)
	Fit(Bar.reset)
	Fit(Bar.undo)
	Fit(Bar.redo)
	Bar.revert:SetUsable(pending)

	local il, it, ir, ib = UI.BodyIn(rail)
	local room = UIParent:GetWidth() - 2 * L.EDGE - il - ir
	local n = Bar.narrow or {}
	n.find, n.arrows, n.reset = L.FIND, true, true
	local need = Row(n)
	if need > room then
		n.find = max(L.FIND_LEAST, L.FIND - (need - room))
		need = Row(n)
	end
	for _, gives in ipairs(GIVES) do
		if need <= room then break end
		if gives == "find" then n.find = 0 else n[gives] = false end
		need = Row(n)
	end
	Bar.narrow = n
	Bar.find:SetShown(n.find > 0)
	if n.find > 0 then
		Bar.find:SetWidth(n.find)
	elseif find.text ~= "" then
		-- (Put away with words in it: every piece shows again.)
		Bar.find.box:SetText("")
		Bar.find.box:ClearFocus()
		Sift("")
	end
	Bar.undo:SetShown(n.arrows)
	Bar.redo:SetShown(n.arrows)
	Bar.reset:SetShown(n.reset)
	Row(n, true)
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
	-- (The rail and its buttons moved with no event: a ramp's colors are measured again where they stand now.)
	Shy.Theme.Stir(bar)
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
	legend.said = nil   -- (its words measured again as it next shows)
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

-- Fades the Edit Mode toolbar while a piece is dragged or sized, restoring on release.
local hand = CreateFrame("Frame")
local function Back(on)
	on = on and true or false
	if on and not bar:IsShown() then return end
	if Bar.stepped == on then return end
	Bar.stepped = on
	bar:SetAlpha(on and L.BACK or 1)
	Bar.Note()
	if on then hand:RegisterEvent("GLOBAL_MOUSE_UP") else hand:UnregisterEvent("GLOBAL_MOUSE_UP") end
end
hand:SetScript("OnEvent", function() Back(false) end)
bar:HookScript("OnHide", function() Back(false) end)
local function Taken(box)
	if bar:IsShown() and type(box) == "table" and HUD.InHand and HUD.InHand() then Back(true) end
end
Shy:On("SHY_HUD_MOVING", Taken)
Shy:On("SHY_HUD_SIZING", Taken)
Shy:On("SHY_HUD_MOVED", function()
	if Bar.stepped and not (HUD.InHand and HUD.InHand()) then Back(false) end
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
