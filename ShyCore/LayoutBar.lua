-- Edit Mode's toolbar (`rail` in the code), always one row:
--
--   Layout: <name>   Find a piece   Show 2   More            Undo  Redo  Reset  Revert  Done 2
--
-- It starts at the top center of the screen, or under a piece that's there (Bar.Spot). Any empty part drags it.
--
-- Changes wait until you press Done, which shows how many there are. Reset puts the whole layout back to its defaults
-- and asks first. Revert goes back to the last save. Undo takes back both. Leaving any other way with unsaved changes
-- asks whether to keep them (Bar.Leave).
--
-- If you chose the game's Edit Mode (HUD.Ours() is false), nothing waits, there's no grid, and More opens the game's
-- Edit Mode.
--
-- Below the toolbar is a legend of the keys that work right now, and below that a short message when there is one
-- (Bar.Say). While you drag a piece, the toolbar fades.
--
-- If the toolbar is wider than the screen, Find gets narrower, then Find, Undo and Redo, and Reset move into More, in
-- that order.
--
--   Shy.HUD.Key.Text()        the key that opens Edit Mode as display text, or nil if it has none
--   Shy.HUD.Key.Listen(done)  binds the next key pressed. Esc cancels, Delete unbinds. Calls done() at the end
--   Shy.HUD.Key.Listening()   whether it's waiting for a key
--   Shy.HUD.Key.Says()        why the last key was refused, or nil
--   Shy.HUD.Bar.Say(text, alert, stay)   shows a message for a few seconds, or until the next one with `stay`

local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local core = Shy.core
local Bar, Act = HUD.Bar, HUD.Act
if not (Bar and Bar.bare) then return end
local bar = Bar.frame
local C = UI.colors
local floor, ceil, max = math.floor, math.ceil, math.max

-- Sizes and text.
--   PAD, ROW     padding around the row, and its height
--   GAP, MID     space between controls, and at least this much between the left and the right group
--   IN, AFTER    padding inside a button's ends, and space between its text, count and arrow
--   CARET        the arrow's size and vertical offset
--   TOP, EDGE    distance from the top of the screen, and from its sides
--   OFF, TRIES   distance under a piece that's in the way, and how many pieces to go under
--   SAID, TOLD   seconds a message stays, and seconds the saved message stays after closing
--   BACK         alpha during a drag
--   COUNT        the highest count shown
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

-- is = "tool": a bar's background, without the title bar some looks give windows.
local rail = CreateFrame("Frame", nil, bar)
rail:SetAllPoints(bar)
UI.Panel(rail, { hud = true, slim = true, brackets = false, is = "tool" })
local body = UI.Body(rail)
-- The background of a question card.
local CARD = { hud = true, mini = true, brackets = false, line = false, fill = C.tip }
Bar.rail = rail
-- HUD.lua's frame has a background too.
for _, region in ipairs(bar.shyHousing or {}) do region:Hide() end

-- Returns where you dragged the toolbar: { x, top, rail = true }, empty if you haven't. A saved place without `rail` is
-- from an older, taller toolbar and is dropped.
function Bar.Saved()
	local saved = core.db.layoutBar
	if not (saved and saved.rail) then
		saved = { rail = true }
		core.db.layoutBar = saved
	end
	return saved
end

local FONT = UI.TitleFont(UI.TYPE.label)

-- The small round background for a count on a button.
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

-- The text's full width, even if its region is narrower.
local function Wide(fs)
	return ceil(fs:GetUnboundedStringWidth() or 0)
end
-- Shows a count, or hides it with nil. Returns the width it adds.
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

-- Sizes a button to its text, count and arrow. Fit(b) keeps the text and count it has. It measures every time, because
-- the font may have changed or finished loading since.
local fitted = setmetatable({}, { __mode = "k" })   -- button -> { text, count, room }
local function Fit(b, text, count)
	local kept = fitted[b]
	if not kept then
		kept = {}
		fitted[b] = kept
		-- Turns off the button's text fitting, which would shorten the text to the old width after a font change.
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
		-- With an arrow the text is left-aligned: text, count, arrow.
		caret:ClearAllPoints()
		if count then
			b.count:ClearAllPoints()
			b.count:SetPoint("LEFT", b.text, "RIGHT", L.AFTER, 0)
			caret:SetPoint("LEFT", b.count, "RIGHT", L.AFTER, L.CARET.y)
		else
			caret:SetPoint("LEFT", b.text, "RIGHT", L.AFTER, L.CARET.y)
		end
	else
		-- Without one, text and count are centered together. step: the text's offset while the button is pressed.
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

-- Fits every button again, including PiecePanel.lua's. Returns whether any width changed.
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

-- For PiecePanel.lua's dropdowns: the gap before the arrow, its size and its vertical offset.
Bar.CARET = { gap = L.AFTER, size = L.CARET.size, y = L.CARET.y }
-- Gives a button's arrow the same color as its text.
function Bar.CaretInk(b)
	local look = b.OnLook
	function b:OnLook(state)
		look(self, state)
		UI.Tint(self.caret, state.ink or C.text)
	end
	b:OnLook(b.shyPress)
	return b
end

-- Makes a button with an arrow. items and menu are UI.MenuButton's. Without them, set `act` for the click.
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

-- Binds a key, unless it already does something else. Bindings can't change in combat.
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
			-- Protected in combat, where KeyTake only stops listening.
			if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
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
-- The menus of Show and More
---------------------------------------------------------------------------
-- Only one menu is open at a time, and not together with the layout window. The legend and message hide meanwhile.
local List = { OFF = 4 }
Bar.List = List

local function Picker() return Shy.Layouts and Shy.Layouts.Picker end

function List.Shown()
	local owner = UI.MenuOwner()
	return owner ~= nil and (owner == Bar.show or owner == Bar.more)
end

function List.Close()
	if List.Shown() then UI.CloseMenu() end
end

List.MENU = {
	onShow = function() Bar.Note() end,
	onHide = function() Bar.Note() end,
}

-- Closes the layout window before the menu opens. After would be too late, since closing it also closes any menu.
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

-- Names the current layout and opens the layout window. Hidden without one (Bar.Lay).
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

-- Find outlines only the pieces whose names match. Enter selects the best match, and shows its group if it's hidden.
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

-- Whether Find leaves this piece out.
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

-- Find as a submenu of More, for when the toolbar has no room for it.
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

-- One switch per group, with how many pieces it shows.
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

-- Returns the button's text and count. The count is how many groups are on, "all", or nil for none.
local function ShowWords()
	if not HUD.GroupsOn then return "Show", nil end
	local on, all = HUD.GroupsOn()
	if all then return "Show", "all" end
	return "Show", on > 0 and tostring(on) or nil
end

Bar.show = List.Own(Caret(function() return Bar.ShowItems() end, List.MENU))
function Bar.show:Says(text, count)
	self.counted = count
	Fit(self, text, count)
end

---------------------------------------------------------------------------
-- Undo, Redo, Reset
---------------------------------------------------------------------------

local function Undo() return HUD.Undo end
local function StepBack() if Undo() then Undo().Back() end end
local function StepAgain() if Undo() then Undo().Again() end end

-- Makes the Undo or Redo button.
local function Step(text, fn)
	local b = Button(text, fn)
	b:HookScript("OnEnter", function(self)
		if self.step and not self.dimmed and self:IsEnabled() then UI.Tip(self, self.step) end
	end)
	b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- step: the tooltip ("Undo: moved Buffs"), or nil when there's nothing to undo. says: the same without "Undo:".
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

-- Resets the layout without asking (Bar.AskReset asks). One undo step. Returns whether it did.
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

-- These are Grid.lua's settings, changed the same way the Settings window does.
local function Grid(key) return core.db and core.db.grid and core.db.grid[key] end
local function Change(key, value) Shy.Settings.Change("Core", key, value) end

-- The row that opens the game's Edit Mode. Opened from addon code it would be tainted, so this is a secure row that
-- runs /editmode. After an addon has written to Edit Mode it opens broken until a reload, so then the row reloads.
function Bar.GameRow()
	local written = HUD.EditModeWritten()
	return { text = written and HUD.RELOAD_FIRST[1] or "The game's Edit Mode",
		tip = written and HUD.RELOAD_FIRST[2] or nil,
		secure = { type = "macro", macrotext = written and SLASH_RELOAD1 or SLASH_EDITMODE1 } }
end

-- Find, Undo, Redo and Reset are only in here while the toolbar has no room for them.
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
		local grid = Grid("shown") ~= false
		Add({ text = "Grid while moving", keep = true, on = function() return Grid("shown") ~= false end,
			click = function() Change("grid.shown", Grid("shown") == false) end })
		-- Spacing and snap do nothing without the grid. Pieces still line up with each other and the screen's center.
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

-- Returns whether there are unsaved changes, and how many.
local function Waits()
	local editor = HUD.Editor
	if not (HUD.Ours() and editor ~= nil and editor.Own() and editor.Pending()) then return false, 0 end
	return true, math.min(L.COUNT, editor.Waiting and editor.Waiting() or 0)
end

-- Returns text for what a save wrote into the game's layout, or nil if nothing. wrote: { settings, places }, counts.
function Bar.Wrote(wrote)
	local parts = {}
	if wrote and wrote.settings > 0 then parts[#parts + 1] = wrote.settings .. (wrote.settings == 1 and " setting" or " settings") end
	if wrote and wrote.places > 0 then parts[#parts + 1] = wrote.places .. (wrote.places == 1 and " place" or " places") end
	if #parts == 0 then return nil end
	return table.concat(parts, " and ") .. " in the game's layout"
end

-- Shows a message after Edit Mode closes: with the other notices, or in chat if there are none. Bar.told: the last.
function Bar.Tell(title, under)
	Bar.told = { title, under }
	local notices = Shy.Notices
	if notices and notices.Voice then
		notices.Voice("editmode", { priority = 5, hold = L.TOLD, glyph = "note", title = title, under = under })
	else
		core:Print(title .. ": " .. under .. ".")
	end
end

-- Saves and closes Edit Mode, and shows what was written into the game's layout. It saves even with nothing unsaved,
-- because a piece of the game's may still be waiting to be written since combat.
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

-- The question card at the toolbar's right end. Enter presses the first button. Esc, a click elsewhere or combat closes
-- it without an answer, and Edit Mode stays open.
local Ask = { PAD = 12, GAP = 10, SIZE = UI.TYPE.label }
Bar.Ask = Ask
-- The questions. take(yes) runs on either button.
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

-- Sizes the card and puts it under the toolbar, or above if there's no room.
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
	-- It takes all keys while it's open.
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
		-- The click that opened it can arrive here in the same frame.
		if event == "GLOBAL_MOUSE_DOWN" and (Ask.at == GetTime() or self:IsMouseOver()) then return end
		Ask.Close()
	end)
	Ask.card = card
	return card
end

-- after(): runs after either button.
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

-- Closes Edit Mode, asking first if there are unsaved changes. after() runs once it's closed, now or after the answer.
-- Returns whether it closed right away. Called while a question is open, it only closes the question.
function Bar.Leave(after)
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

-- A second click on Reset closes the question.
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
function Bar.done:Says(count)
	self.counted = count
	Fit(self, "Done", count)
end

-- Goes back to the last save. One undo step.
Bar.revert = Button("Revert", function()
	HUD.Editor.Revert()
	Bar.Say(L.REVERTED)
end)

---------------------------------------------------------------------------
-- The legend and the message
---------------------------------------------------------------------------

local note = CreateFrame("Frame", nil, bar)
note:SetHeight(L.NOTE.TALL)
note:Hide()
UI.Panel(note, { looks = true, brackets = false, line = false })
Bar.note = note
Bar.says = UI.Text(note, "", UI.TYPE.body, false, C.text)
Bar.says:SetPoint("LEFT", L.NOTE.PAD, 0)
Bar.says:SetWordWrap(false)

-- Hints you no longer need (ShyCoreDB.layoutTaught). `pick` is set once you've selected a piece.
local Teach = { none = {} }   -- none: a shared empty table, never written
Bar.Teach = Teach
local function Taught()
	return core.db.layoutTaught or Teach.none
end
function Teach.Learned(what)
	if Taught()[what] then return end
	core.db.layoutTaught = core.db.layoutTaught or {}
	core.db.layoutTaught[what] = true
end

-- The keys the legend shows: during a drag or resize, with a piece selected, and otherwise.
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
bar:HookScript("OnHide", function() legend:Hide() end)
-- Returns the Bar.LEGEND key to show now, or nil for none.
function Bar.LegendNow()
	if not bar:IsShown() then return nil end
	local picker = Picker()
	if List.Shown() or Bar.Ask.up or (picker and picker.Shown and picker.Shown()) then return nil end
	if Bar.stepped or (HUD.InHand and HUD.InHand()) then return "hand" end
	if Act.Selected() then return "picked" end
	return "rest"
end
-- Updates the legend. under: whether it goes below the toolbar, worked out here if nil.
function Bar.Legend(under)
	-- Its first use waits a moment, so its frames aren't made in the same frame Edit Mode opens.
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

-- Updates the legend and the message. A Bar.Say message comes first, then the key prompt, then the first hint.
function Bar.Note()
	local words, alert = Bar.said, Bar.alert
	if not words and Key.Listening() then words = L.PRESS end
	if not words and not Taught().pick then words = L.TAUGHT end
	-- A menu, a question or the layout window would cover it.
	local picker = Picker()
	if List.Shown() or Bar.Ask.up or (picker and picker.Shown and picker.Shown()) then words = nil end
	local under = not Bar.at or Bar.at[2] - (Bar.tall or 0) - L.NOTE.OFF - L.NOTE.TALL >= 0
	Bar.Legend(under)
	Bar.says:SetText(words or "")
	-- UI.Ink keeps the text in this color through theme changes, so once is enough.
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

-- text: nil clears it. alert: shows it in the alert color. stay: keeps it until the next message.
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

-- The game switched to a layout we have no places for yet, such as a new or imported one.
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

local laying = { x = 0, place = false }   -- Row's state: distance from that end so far, and its `place`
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

-- Returns the row's width with what's in n: find (its width, 0 if it's in More), arrows (Undo and Redo shown) and reset
-- (shown). With `place` it also places the controls.
local function Row(n, place)
	laying.x, laying.place = L.PAD, place == true
	if Bar.layout:IsShown() then Put(Bar.layout, Bar.layout:GetWidth()) end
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

local GIVES = { "find", "arrows", "reset" }   -- what moves into More when the row is too wide, in this order
-- Updates every button and lays out the row. Bar.Place then sizes and places the toolbar.
function Bar.Lay()
	local pending, count = Waits()
	Bar.layout:SetShown(Picker() ~= nil)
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
		-- Hiding Find also ends the search.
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

local spot = {}   -- the rectangle Bar.Spot is trying, and `under`: the lowest bottom edge of the pieces in it
local function Under(box)
	if box.window or not Act.Showing(box) then return end
	local l, b, w, h = Act.Rect(Act.Face(box))
	if l and l < spot.left + spot.width and l + w > spot.left and b < spot.top + L.OFF and b + h > spot.top - spot.tall then
		spot.under = math.min(spot.under or b, b)
	end
end

-- Returns the default place: the toolbar's center x and its top.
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
		-- Not below the middle of the screen. Then it covers what's at the top.
		if top - tall < sh / 2 then return x, sh - L.TOP end
	end
	return x, top
end

-- Sets Bar.at to the toolbar's center x and its top.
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
	-- Gradients that run across the screen depend on position, and nothing else reports this move.
	Shy.Theme.Stir(bar)
	Bar.Note()
end

-- Updates for the selected piece. Selecting another one cancels Match size.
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

-- Lays out the toolbar again, after anything that can change its texts or counts.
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

-- For changes to the font, the theme or the UI scale: measures everything again.
function Bar.Fresh()
	legend.said = nil   -- makes legend:Say lay itself out again
	Bar.Refit()
	Bar.Pending()
	if Ask.up then Ask.Lay() end
end
-- Calls Bar.Fresh now, or when the toolbar next shows. The panel can be open without it, beside the game's Edit Mode,
-- so it's refreshed now.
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
-- Measures once more a frame after it shows. Text measures wrong until its font has loaded, and no event says when.
local settling = false
bar:HookScript("OnShow", function()
	if settling then return end
	settling = true
	C_Timer.After(0, function()
		settling = false
		Bar.Relay()
	end)
end)

-- Updates Done's count, once on the next frame after any number of moves.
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

Shy:On("SHY_HUD_UNDO", function()
	if bar:IsShown() then Bar.Readout() end
end)

---------------------------------------------------------------------------
-- Fading during a drag
---------------------------------------------------------------------------

-- Bar.stepped is whether it's faded.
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
-- Keys, and Edit Mode opening and closing
---------------------------------------------------------------------------

-- Returns whether the key was used. Esc does one thing at a time: closes a menu, then whatever HUD.lua uses it for,
-- then the piece's panel, then Edit Mode.
local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	if key == "ESCAPE" and List.Shown() then
		List.Close()
		return true
	end
	local leaving = key == "ESCAPE" and not HUD.IsAlongside() and not (HUD.Match and HUD.Match.Now())
	if Keys ~= nil and Keys(key) then return true end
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

-- A click on an empty part closes the piece's panel. It can still start a drag.
bar:HookScript("OnMouseDown", function(_, button)
	local panel = HUD.Panel
	if button == "LeftButton" and panel and panel.Wanted and panel.Wanted() then panel.Close() end
end)

-- The Edit Mode key asks about unsaved changes too.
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

-- Makes a layout of your own from the current one, since the game's presets can't be changed. Returns true, or false
-- and why not.
function Bar.OwnLayout()
	local layouts = Shy.Layouts
	if not (layouts and layouts.New and layouts.NameFree) then return false end
	local ok, why = layouts.New(layouts.NameFree("My layout"), "account")
	-- Unsaved changes to the game's pieces came along, and can be written now.
	local editor, theirs = HUD.Editor, HUD.Theirs
	if ok and editor and editor.Own() and theirs and #theirs.Waiting() > 0 then editor.Save() end
	Bar.Say(ok and "You're on a layout of your own now." or why, not ok)
	return ok, why
end

---------------------------------------------------------------------------
-- Your key, when you chose the game's Edit Mode
---------------------------------------------------------------------------
-- Opened from addon code, the game's Edit Mode would be tainted. So the key clicks a secure button that runs /editmode,
-- through an override binding. Those can only change out of combat. A press that opens nothing is logged as an error.
local Game = { NAME = "ShyEditModeKey", MISSED = "Your Edit Mode key didn't open the game's Edit Mode." }
Bar.Game = Game

local function GameButton()
	if Game.button then return Game.button end
	local b = CreateFrame("Button", Game.NAME, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", SLASH_EDITMODE1)
	-- After an addon has written to Edit Mode it opens broken until a reload, so the press asks for one.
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

-- Sets or clears the override for the current choice, after combat if you're in it.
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
-- The game's Save button only knows about the game's pieces, and enabling or clicking it from here would taint it. So
-- while only our pieces have unsaved changes, we put our Save and Revert buttons exactly over the game's Save and
-- Revert All Changes. When the game's Save is enabled ours hide, because saving or reverting there does ours too.
-- If you close with only our pieces unsaved, the game doesn't ask. They stay as they are and we say so in chat.
local Beside = { covers = {}, OVER = 5, LOOK = 0.1, TEMPLATE = "EditModeManagerFrameButtonTemplate",
	KEPT = "Edit Mode closed. What you moved is kept." }
Bar.Beside = Beside

-- key: "save" or "revert". Returns the game's button.
function Beside.Theirs(key)
	local manager = EditModeManagerFrame
	if key == "save" then return manager.SaveChangesButton end
	return manager.RevertAllChangesButton
end

-- Whether our pieces have unsaved changes while the game's Edit Mode is open.
function Beside.Waits()
	local editor = HUD.Editor
	return HUD.IsAlongside() and editor ~= nil and editor.Pending() == true
end

-- Whether our buttons should show.
function Beside.Covers()
	if not Beside.Waits() or InCombatLockdown() then return false end
	local theirs = Beside.Theirs("save")
	return theirs ~= nil and theirs:IsVisible() and not theirs:IsEnabled()
end

-- An addon that restyles the game's Edit Mode window sets Beside.dress = function(button), then calls this.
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

-- Matches our button to the game's.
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

-- No event says when the game's Save is enabled, so this checks every Beside.LOOK seconds while ours are unsaved.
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

-- The game's Edit Mode closed with ours unsaved. Can be called twice for one closing.
local function Closed()
	if Beside.told == GetTime() then return end
	Beside.told = GetTime()
	core:Print(Beside.KEPT)
end
-- This can fire before or after EditMode.Exit below. Saving and reverting also end with nothing pending, but then
-- editModeActive is still true. The game clears it before it calls anyone on exit.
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
