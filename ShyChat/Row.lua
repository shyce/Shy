-- The chat's tab row: ours, along its whole header. The game pins its first window's tab and the combat log's, and
-- gives every other an equal share of the strip. Here every docked window has a tab of ours (the core's, as the
-- conversations docked after them wear, Whispers.lua), in an order kept for the character. The game's own tabs for
-- them are out of sight under the row (Look.lua), which takes the mouse over them. Nothing of the game's is moved.
--
-- A tab carried along the row goes where it is let go of, General and the combat log as any other. It follows the
-- mouse, the others glide aside to make its room, and it glides home when let go (the core's lane, UI.Lane). A
-- window of the game's carried back to the chat (the game carries it, by its own tab) is shown its room the same
-- way, and docks there.
--
-- A tab pulled clear of the row, up or down, comes away as its window, which follows the mouse from where the tab
-- was. A window out of the dock is carried by its own tab the same way, and let go of on the row it docks where its
-- room was shown. The chat's own first window never leaves (the game keeps it as the chat itself): its tab gives a
-- little and says so. The screen's lock is the one switch: locked, tabs only click and no window is carried. The
-- game's own lock on a window is never asked of you: it is set as the game sets it, locked in the dock and free out
-- of it.
--
-- A carried window is let go of by the mouse button alone, asked each frame it is carried (as the game's own tab
-- asks: a drag's end is never told to a button that changed under it). Nothing runs for it at any other time, and
-- what takes the clicks is left as it stood until the window lands.
--
-- Taint: a press on a tab is the game's own: a secure button stands over each tab in view, and over the tab of
-- each window out of the dock, and clicks the window's game tab (left opens it, middle as the game has it). A right
-- click opens the chat's own menu (ours, UI.Menu), whose rows press the game's where only the game may act. No chat
-- function is called, but for one exception to the chat's rule
-- (Look.lua): a window taken out of the dock or put back by a drag. Only the game can do that, so its own steps
-- are made at the moments its own tab makes them (the tab's OnDragStart, FCF_StopDragging): FCF_UnDockFrame,
-- FCF_SetLocked, FCF_SetTabPosition, FCF_UpdateButtonSide, FCF_DockFrame, FCF_SavePositionAndDimensions. Only from
-- the drag itself, never in a fight, and none of the game's own marks for a carried window is written
-- (MOVING_CHATFRAME, SELECTED_CHAT_FRAME, the tab's fields and scripts): the press that began the drag was the
-- game's and picked the window. What those calls write of the dock is then ours in the game's eyes, which is the
-- risk taken for the drag.
-- Those buttons
-- are children of UIParent, placed by coordinates: what a protected frame is anchored to becomes protected, and the
-- chat must stay free to move. They can't be moved in a fight. So in one the row stands still: no wheel, no tab
-- carried. Whatever moves under a button all the same (a tab come or gone, the chat carried) leaves it covered until
-- the fight is over: nothing unseen is clicked.
--
-- The row goes along by distance: a notch of the wheel anywhere over it, or to the tab just opened, gliding there.
-- It is seen from the header's start to its end, short of the game's arrow, and only to short of the toolbar's gear
-- while that is up over the row's end (Window.RowEnd). An end it runs past is shaded over the strip's band; the
-- open tab is kept clear of the shades, and no room is left empty past the row's last tab.

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
-- (Without the core's lane there is no row: the game's own tabs stand.)
if not UI.Lane then return end
local C = UI.colors

-- FADE: how wide an end the row runs past is shaded. STEP: how far a notch of the wheel moves it. EASE, SLIDE: how
-- fast the row and a tab glide. CREEP: how fast a tab held at a shaded end moves the row, a second. LEAST: the least
-- of a tab in view that takes a click. GAP: between one tab and the next. AIMED: how long after a window was last
-- shown its room one docked counts as let go of there. REACH: how far over the strip the row takes the mouse (the
-- game's tabs stand that high). QUIET: how far a tab's own color is dimmed at rest. WASH: your color on a tab carried.
-- APPEAR: how fast a new tab comes into sight. SIDES: the room round a tab's name.
-- ROW to OVER: frame levels, the row under its tabs, a carried tab over the others, the shades over them all, and
-- what takes a tab's clicks over those.
-- SLOP: how far off the row the mouse goes before a carried tab rises with it. PULL: how far it rises before its
-- window comes away (a tab's height off the row in all: carrying a tab along the row never does it). NEAR: how near
-- the row a carried window is shown its room. OVERTAB: what takes the clicks of a window's tab out of the dock, over
-- the tab. GIVE, STIFF: how far the tab of the chat's own first window gives when pulled, and how little of the pull.
-- CORNER: the furthest a window's tab stands from the window's corner.
local K = {
	FADE = 24, STEP = 40, EASE = 14, SLIDE = 16, CREEP = 480, LEAST = 6, GAP = 1, AIMED = 0.5, REACH = 6,
	QUIET = 0.3, WASH = 0.16, APPEAR = 8, SIDES = 20, PEOPLE = 24,
	SLOP = 6, PULL = 18, NEAR = 10, OVERTAB = 2, GIVE = 5, STIFF = 0.2, CORNER = 64,
	ROW = 15, STRIP = 20, LIFTED = 25, SHADES = 26, OVER = 28,
	tall = UI.HEAD_STRIP + UI.LINE,
	CLICKS = { [1] = "LeftButton", [3] = "MiddleButton" },   -- (by the button's number: *type1, *type3)
	CLICK = "/click %sTab %s",
	BEAT = { 0.25, 0.5, 0.25, 0.5 },   -- an alert's light: up, held, down, away (the game's own beat)
	fight = "Tabs stay put in a fight. Move them when it's over.",
	stays = "This is the chat itself. It stays in the row.",
	held = "The screen is locked. Unlock it to move the chat.",
}

local NONE = {}
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local rows = {}                                       -- every row made, the dock's first
function K.Wheel(self, delta)
	local owner = self.owner
	if owner then owner.Scroll(delta) end
end
local floats = {}                                     -- what takes the clicks of the tabs of the windows out of the dock
local seen = setmetatable({}, { __mode = "k" })       -- chat windows whose showing and hiding is followed
-- What the one mouse holds, whatever row it came off. float: a window carried. lifted: the row a tab is carried
-- along. on: the look is on. letGo, carry: made with the first row (Once).
local G = { on = false }
-- The mouse carries a tab or a window, or has let it go: the core is told, so nothing pops up under it and no
-- handle offers itself as it passes.
-- (But for a word of our own about the tab in hand: `says`, why the chat's first window stays.)
function G.Hand()
	local HUD = Shy.HUD
	if HUD and HUD.Hand then HUD.Hand("chat", (G.lifted ~= nil or G.float ~= nil) and not G.says) end
end

-- Where the mouse went down on what is now taken up (the press, not where the drag began: the game waits a few
-- pixels before it tells of one), else where it is. Asked once a lift.
function G.Press()
	G.pressX, G.pressY = GetCursorPosition()
end
function G.Pressed()
	local x, y = G.pressX, G.pressY
	G.pressX, G.pressY = nil, nil
	if not x then x, y = GetCursorPosition() end
	return x, y
end

-- The spot a carried window is held by: how far the mouse (at x, y, the screen's pixels) is from its header's
-- corner, its background's top left.
function G.Grip(frame, x, y)
	G.gripL = nil
	local bg = frame.Background
	local l, t = bg:GetLeft(), bg:GetTop()
	if not (l and t) or issecretvalue(l) or issecretvalue(t) then return end
	local s = frame:GetEffectiveScale()
	G.gripL, G.gripT = x - l * s, t * s - y
end

-- A carried window kept by that spot, the mouse at x, y. The game carries it (StartMoving) by wherever it stood as
-- it was asked; stood anywhere else, it is put right and handed to the game again, once. Nothing is asked of a
-- window that is where it should be.
G.HELD, G.TAB_IN = 0.5, 2   -- nearer than this it is there; how far in the game stands an undocked tab
G.SAME = 0.05               -- a size this near is the same size
function G.Keep(frame, x, y)
	if not G.gripL then return end
	local bg = frame.Background
	local l, t, left, top = bg:GetLeft(), bg:GetTop(), frame:GetLeft(), frame:GetTop()
	if not (l and t and left and top) then return end
	if issecretvalue(l) or issecretvalue(t) or issecretvalue(left) or issecretvalue(top) then return end
	local s = frame:GetEffectiveScale()
	local dx, dy = (x - G.gripL) / s - l, (y + G.gripT) / s - t
	if math.abs(dx) < G.HELD and math.abs(dy) < G.HELD then
		-- (The game carries it by that spot from here: nothing more is measured this carry.)
		G.gripL = nil
		return
	end
	frame:StopMovingOrSizing()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + dx, top + dy)
	frame:StartMoving()
end
-- (Said further down: every row uses them.)
local Lift, Drop, Hold, Unhold, Taken, Land, Floats, Soon, Once

local function TabOf(frame)
	return _G[frame:GetName() .. "Tab"]
end

-- What a window is kept by: its number. A whisper's own window is one the game makes for whoever whispers next and
-- uses again for someone else, so it is kept by who it is for: "w:Name", or "bn:Name" for a Battle.net friend.
-- (A name the game keeps from addons: by its number, for as long as it lasts.)
function G.Id(frame)
	if frame.isTemporary then
		local who, kind = frame.chatTarget, frame.chatType
		if who ~= nil and not issecretvalue(who) and type(who) == "string" and who ~= "" and not issecretvalue(kind) then
			if kind == "WHISPER" then return "w:" .. who end
			if kind == "BN_WHISPER" then return "bn:" .. who end
		end
	end
	return frame:GetID()
end

-- The window kept by that, or nil: a whisper's own window only while the game has one open for that person.
G.tells = {}
function G.Find(frame)
	if not G.found and frame.isTemporary and frame.inUse and G.Id(frame) == G.want then G.found = frame end
end
function G.Frame(id)
	if type(id) == "number" then return _G["ChatFrame" .. id] end
	if type(id) ~= "string" then return nil end
	local frame = G.tells[id]
	if frame and frame.inUse and G.Id(frame) == id then return frame end
	G.want, G.found = id, nil
	ChatFrameUtil.ForEachChatFrame(G.Find)
	G.tells[id] = G.found
	return G.found
end

-- What takes the clicks

local function Tenths(n)
	return floor(n * 10 + 0.5)
end

-- Hover goes to the tab under it, for its look.
local function Tell(script)
	return function(self)
		local slot = self.slot
		local tab = slot and slot.tab
		local fn = tab and tab:GetScript(script)
		if fn then fn(tab) end
	end
end

-- What takes a tab's clicks stands in its window's band, over the tab (Order.lua). Told when its window is another.
local function Banded(b, frame, at)
	local O = ns.Order
	if b.banded == frame then return end
	b.banded = frame
	O.Keep(b, frame, at)
	O.Keep(b.block, frame, at + 1)
end

-- A button of a row's (`owner`, set as it is laid), or of a window's tab out of the dock.
local function Over(i, pool)
	local b = pool[i]
	if b then return b end
	b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(K.OVER)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:RegisterForDrag("LeftButton")
	b:Hide()
	local came = Tell("OnEnter")
	b:SetScript("OnEnter", function(self)
		came(self)
		local owner = self.owner or rows[1]
		if owner then owner.Check() end
	end)
	b:SetScript("OnLeave", Tell("OnLeave"))
	b:HookScript("OnMouseDown", G.Press)
	b:SetScript("OnDragStart", function(self)
		if self.frame then Lift(self.frame) end
	end)
	b:SetScript("OnDragStop", function() Drop() end)
	-- After the game's own click: a row whose windows are its own to show hears of it. A right click is no click of
	-- the game's: it opens the chat's menu for that window (K.Menu), as it is let go.
	b:HookScript("OnClick", function(self, button, down)
		local frame = self.frame
		if not frame then return end
		if button == "RightButton" then
			if not down then K.Menu(frame, self.slot and self.slot.tab) end
			return
		end
		local owner = self.owner
		if owner then owner.Clicked(frame, button) end
	end)
	-- What covers it once it no longer stands on its tab, in a fight.
	local block = CreateFrame("Frame", nil, UIParent)
	block:SetFrameStrata("MEDIUM")
	block:SetFrameLevel(K.OVER + 1)
	block:EnableMouse(true)
	block:Hide()
	b.block = block
	pool[i] = b
	return b
end

-- Its left and middle click are the game's own on that window's tab (its right click opens ours: Over).
local function Clicks(b, frame)
	if b.frame == frame then return end
	b.frame = frame
	local name = frame:GetName()
	for i, button in pairs(K.CLICKS) do
		b:SetAttribute("*type" .. i, "macro")
		b:SetAttribute("*macrotext" .. i, K.CLICK:format(name, button))
	end
end

local function Stood(f, x, y, w, h)
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
	f:SetSize(w, h)
end

-- A row, for the windows `spec` says are its own. What a row asks of it:
--   list()                  its windows, as the game lists them
--   kept()                  their numbers in the row's order, kept for the character
--   selected()              the one showing
--   has(frame)              whether a window is in it now
--   leaves(frame)           whether a window can be carried out of it
--   out(frame, tab, x, y)   a window taken out, its tab's left and foot at x, y, following the mouse from there
--   take(frame)             a carried window let go of on the row
--   clicked(frame, button)  a tab was clicked (the game's own click on that window's tab came first)
--   parent(), stand(row)    what the row's frame is a child of, and the frame placed
--   made(row)               its pieces are made
--   seenTo()                how far the row is seen (the screen's x), when something stands over its end
--   reach()                 how far what stands after its tabs reaches on the screen
--   openTab()               a tab open over the windows' own (a conversation docked after them)
--   over(frame)             whether something lies over a window's text
--   rowed()                 the row stood up or went away
--   stays                   said of a window that can't leave
--   dock                    the game's own dock: the look's switch is this row's
-- (A row's own, unindented from here down to `return R`.)
local function New(spec)
local R = {}
local on = false                                      -- the look is on: the row stands
local row, view, child, strip, driver                 -- its frames, made once
local slots = {}                                      -- every tab made
local order = {}                                      -- the tabs of its windows, as they stand in the row
local frames = {}                                     -- their windows, in that order
local slotOf = setmetatable({}, { __mode = "k" })     -- chat window -> its tab
local overs = {}                                      -- what takes the clicks
local lane                                            -- their places, and the one carried (UI.Lane over `order`)
local S = { at = 0, to = 0, far = 0, long = 0, wide = 0, inset = 0, away = false, settled = false,
	sigFrame = {}, sigName = {}, sigCount = 0, docked = {}, places = {}, sorted = {}, own = {} }
-- A guest: a tab of someone else's that stands in the row among its windows' (a conversation docked in the chat:
-- `spec.guests()`). It draws and clicks itself; the row keeps its place and its room. To the row it is
-- { guest = true, wide = its tab's width, GetID() = its word in the kept order, Put(strip, x) = it stood there }.
local guestSlot = setmetatable({}, { __mode = "k" })  -- guest -> its place among the tabs

-- A level of the row's own, from where the row stands in its windows' band (Order.lua).
function S.At(n)
	return (row and row:GetFrameLevel() or K.ROW) - K.ROW + n
end

-- The row came up or went under another window: what it holds goes with it.
function S.Levels()
	if not (strip and S.holder) then return end
	strip:SetFrameLevel(S.At(K.STRIP))
	S.holder:SetFrameLevel(S.At(K.SHADES))
	for _, slot in ipairs(slots) do slot.tabs:SetFrameLevel(S.At(slot.lifted and K.LIFTED or K.STRIP + 1)) end
end

-- The order kept

local Saved = spec.kept

local function PlaceOf(kept, id)
	for i, other in ipairs(kept) do
		if other == id then return i end
	end
end

local function ByPlace(a, b)
	return S.places[G.Id(a)] < S.places[G.Id(b)]
end

-- Its windows in the row's order. One the row doesn't know goes at its end: tabs stand in the order they came,
-- left to right, wherever the game lists the window.
local function Sorted()
	local list = spec.list()
	local kept, places, sorted, docked = Saved(), S.places, S.sorted, S.docked
	wipe(sorted)
	wipe(docked)
	for _, frame in ipairs(type(list) == "table" and list or NONE) do
		local id = G.Id(frame)
		if not PlaceOf(kept, id) then kept[#kept + 1] = id end
		docked[id] = true
		sorted[#sorted + 1] = frame
	end
	-- Its guests after them: one the row doesn't know goes at its end.
	for _, guest in ipairs(S.guests or NONE) do
		local id = guest:GetID()
		if not PlaceOf(kept, id) then kept[#kept + 1] = id end
		docked[id] = true
		sorted[#sorted + 1] = guest
	end
	-- (People whose window is gone: out of the chat's own row, so whoever comes back is last in it. A row of
	-- windows that stand together keeps the last so many, which is how they find their way back to it.)
	local gone, most = 0, spec.dock and 0 or K.PEOPLE
	for i = #kept, 1, -1 do
		local id = kept[i]
		if type(id) == "string" and not docked[id] then
			gone = gone + 1
			if gone > most then table.remove(kept, i) end
		end
	end
	wipe(places)
	for i, id in ipairs(kept) do places[id] = i end
	table.sort(sorted, ByPlace)
	return sorted
end

-- The row as it stands is the one kept: the docked windows' places in it are theirs in their new order, and a
-- window that isn't docked now keeps its own.
local function Keep()
	local kept, i = Saved(), 0
	for at, id in ipairs(kept) do
		if S.docked[id] then
			i = i + 1
			local slot = order[i]
			if slot then kept[at] = G.Id(slot.guest or slot.frame) end
		end
	end
end

-- Its windows as the row has them now, and their tabs: the row's order, less its guests.
local function Listed()
	local own, n = S.own, 0
	for _, slot in ipairs(order) do
		if slot.frame then
			n = n + 1
			frames[n], own[n] = slot.frame, slot
		end
	end
	for i = n + 1, #frames do frames[i] = nil end
	for i = n + 1, #own do own[i] = nil end
end

-- A tab

-- A window's name on its tab. The game's can be secret (a whisper's own window): it reads as a chat then.
local function Name(frame)
	local tab = TabOf(frame)
	local name = tab and tab:GetText()
	if issecretvalue(name) or type(name) ~= "string" or name == "" then return "Chat" end
	return name
end

local function Mid()
	return UI.HEAD_MID + ns.Look.Drop()
end

local function Put(slot)
	local x, y = floor(slot.x + 0.5), slot.rise or 0
	if slot.put == x and slot.putY == y then return end
	slot.put, slot.putY = x, y
	-- (A guest stands its own tab there.)
	if slot.guest then
		slot.guest.Put(strip, x)
	else
		slot.tabs:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, y)
	end
end

-- A carried tab pulled off the row stands that far over it (under it: less than none), out of the view that
-- would cut it off. (Held to what is seen of the row while carried: nothing of it shows past the row's ends.)
local function Risen(slot, rise)
	rise = floor(rise + 0.5)
	if (slot.rise or 0) == rise then return end
	local out = rise ~= 0
	if out ~= (slot.out == true) then
		slot.out = out
		slot.tabs:SetParent(out and row or strip)
		slot.tabs:SetFrameLevel(S.At(slot.lifted and K.LIFTED or K.STRIP + 1))
	end
	slot.rise = rise
	Put(slot)
end

-- Back on the row at once.
local function Sunk(slot)
	if S.sinking == slot then S.sinking = nil end
	slot.sink = nil
	Risen(slot, 0)
end

-- A tab carried stands over the others on the strip's face, washed in your color.
local function Lifted(slot, lifted)
	if (slot.lifted == true) == lifted then return end
	slot.lifted = lifted
	slot.tabs:SetFrameLevel(S.At(lifted and K.LIFTED or K.STRIP + 1))
	if lifted and not slot.plate then
		local tab = slot.tab
		slot.plate, slot.wash = slot.tabs:CreateTexture(nil, "BACKGROUND", nil, -3), slot.tabs:CreateTexture(nil, "BACKGROUND", nil, -2)
		for _, art in ipairs({ slot.plate, slot.wash }) do
			art:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, -UI.HEAD_LIP)
			art:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, UI.LINE)
			art:SetColorTexture(1, 1, 1, 1)
		end
	end
	if slot.plate then
		slot.plate:SetShown(lifted)
		slot.wash:SetShown(lifted)
		if lifted then
			Theme.Paint(slot.plate, C.hudStrip, 1)
			Theme.Paint(slot.wash, C.hot, K.WASH)
		end
	end
end

-- An alert's light under a tab: a stretch of the strip's line in gold, beating as the game's own flash does.
local function Flash(slot, lit)
	if (slot.flashing == true) == lit then return end
	slot.flashing = lit
	local flash = slot.flash
	if lit and not flash then
		flash = UI.LineMark(strip, strip.shyLine, C.alert)
		flash:Span(slot.tab)
		local beat = flash:CreateAnimationGroup()
		beat:SetLooping("REPEAT")
		for i, seconds in ipairs(K.BEAT) do
			local part = beat:CreateAnimation("Alpha")
			part:SetOrder(i)
			part:SetDuration(seconds)
			part:SetFromAlpha((i == 2 or i == 3) and 1 or 0)
			part:SetToAlpha((i == 1 or i == 2) and 1 or 0)
		end
		flash.beat = beat
		slot.flash = flash
	end
	if not flash then return end
	flash:SetShown(lit)
	if lit then flash.beat:Play() else flash.beat:Stop() end
end

-- (The row's scale is kept as it was last measured: asked every frame a tab is carried.)
local function CursorX()
	local x = GetCursorPosition()
	return x / (S.scale or row:GetEffectiveScale())
end

-- The tabs' places. A carried one is held to what is seen of the row, and to its length.
lane = UI.Lane({
	list = order, gap = K.GAP, slide = K.SLIDE, put = Put, lift = Lifted,
	cursor = function()
		if not S.left then return nil end
		return CursorX() - S.left + S.at
	end,
	hold = function(x, w)
		x = max(S.at, min(x, S.at + S.wide - w))
		return max(0, min(x, lane.total - w))
	end,
	length = function(total) strip:SetWidth(max(1, total)) end,
	wake = function() if driver then driver:Wake() end end,
})

-- A press that reached a tab itself, with nothing over it to click the game's (a fight began before it was laid, or
-- the chat moved in one): it reads as it did, and what takes its clicks is laid if it can be.
local function Pressed(slot)
	if S.syncing then return end
	slot.open = nil
	if slot.frame then R.Clicked(slot.frame, "LeftButton") end
	R.Paint()
	R.Check()
end

-- The chat's menu for a window (Window.lua), hung from the tab of ours clicked (`at`), else the window's own.
function K.Menu(frame, at)
	local W = ns.Window
	if W and W.TabMenu then W.TabMenu(TabOf(frame), frame, at) end
end

-- A right click that reached a tab itself, with nothing over it: the same menu.
local function Asked(slot)
	if slot.frame then K.Menu(slot.frame, slot.tab) end
end

local function Slot()
	for _, slot in ipairs(slots) do
		if not slot.frame then return slot end
	end
	local slot = { x = 0, to = 0, w = 0, a = 1 }
	slot.tabs = UI.Tabs(strip, { "" }, function() Pressed(slot) end, nil, UI.TITLE_SIZE, strip,
		{ tall = K.tall, mid = Mid, gap = 0 })
	slot.tabs:SetFrameLevel(S.At(K.STRIP + 1))
	slot.tab = slot.tabs.tabs[1]
	slot.tab:HookScript("OnEnter", R.Check)
	-- (Reached only with nothing over it to take the click.)
	slot.tab:HookScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Asked(slot) end
	end)
	slots[#slots + 1] = slot
	return slot
end

-- Each tab's words as its window stands: the open one (not one a docked conversation lies over), one with news in
-- gold, a whisper window's in the color the game gives it, an alert's light under it. Told only what changed: asked
-- at every recolor of the game's.
function R.Paint()
	if not on then return end
	local selected = spec.selected()
	local over = spec.over
	S.syncing = true
	for _, slot in ipairs(S.own) do
		local frame = slot.frame
		local tab = TabOf(frame)
		local open = frame == selected and not (over and over(frame))
		local alerting = tab ~= nil and ChatFrameUtil.IsTabAlerting(tab)
		local own = tab and tab.selectedColorTable or nil
		local ink = 0
		if not open and (alerting or ns.Look.Unread(frame)) then
			ink = 1
		elseif own then
			ink = own
		end
		if slot.ink ~= ink then
			slot.ink = ink
			if ink == 1 then
				-- (Gold at rest, to be seen. Under the mouse it answers as any tab: lighter, part way to the plain ink.)
				slot.inkNews = slot.inkNews or {}
				local gold, plain = C.alert, C.text
				for c = 1, 3 do slot.inkNews[c] = gold[c] + (plain[c] - gold[c]) * ns.Look.ANSWER end
				slot.tabs:SetInk(1, slot.inkNews, gold)
			elseif ink == own then
				slot.inkOpen, slot.inkRest = slot.inkOpen or {}, slot.inkRest or {}
				local dim = C.dim
				slot.inkOpen[1], slot.inkOpen[2], slot.inkOpen[3] = own.r, own.g, own.b
				for c = 1, 3 do slot.inkRest[c] = dim[c] + (slot.inkOpen[c] - dim[c]) * (1 - K.QUIET) end
				slot.tabs:SetInk(1, slot.inkOpen, slot.inkRest)
			else
				slot.tabs:SetInk(1, nil)
			end
		end
		if slot.open ~= open then
			slot.open = open
			slot.tabs:Select(open and 1 or nil)
		end
		Flash(slot, alerting and not open)
	end
	S.syncing = false
end

-- A window's tab is the row's no longer: put out of sight on the row's own line, as it was made, for the next window
-- that needs one. (Left where it was pulled to, it would stand off the row for whichever window took it next.)
local function Release(frame, slot)
	slotOf[frame] = nil
	slot.frame, slot.open, slot.ink, slot.name = nil, nil, nil, nil
	Flash(slot, false)
	Lifted(slot, false)
	Sunk(slot)
	slot.tabs:Hide()
	if lane.carried == slot then
		R.Unlift()
		lane:Cancel(true)
	end
end

-- The row's tabs as its windows stand: in the row's order, each by its name. Asked at every pass of the game's over
-- its dock: only a change of its windows or their names is worked on (`force`: whatever changed).
function R.Fill(force)
	if not on then return end
	local list = spec.list()
	local same, n = not force, 0
	for i, frame in ipairs(type(list) == "table" and list or NONE) do
		n = i
		local name = Name(frame)
		if S.sigFrame[i] ~= frame or S.sigName[i] ~= name then
			same = false
			S.sigFrame[i], S.sigName[i] = frame, name
		end
	end
	local guests = spec.guests and spec.guests() or nil
	S.guests = guests
	for _, guest in ipairs(guests or NONE) do
		n = n + 1
		if S.sigFrame[n] ~= guest or S.sigName[n] ~= guest.wide then
			same = false
			S.sigFrame[n], S.sigName[n] = guest, guest.wide
		end
	end
	if S.sigCount ~= n then
		same = false
		for i = n + 1, S.sigCount do S.sigFrame[i], S.sigName[i] = nil, nil end
		S.sigCount = n
	end
	if same then return end
	local sorted = Sorted()
	-- A window gone from the dock: its tab is free.
	for frame, slot in pairs(slotOf) do
		if not S.docked[G.Id(frame)] then Release(frame, slot) end
	end
	local fresh = not S.filled
	S.filled = true
	S.syncing = true
	for _, slot in pairs(guestSlot) do slot.was, slot.listed = slot.listed, false end
	wipe(order)
	local came, landed
	for i, frame in ipairs(sorted) do
		local slot, new
		if frame.guest then
			slot = guestSlot[frame]
			if not slot then
				slot = { x = 0, to = 0, w = 0, a = 1, guest = frame }
				guestSlot[frame] = slot
			end
			new = not slot.was
			slot.listed = true
			if new then slot.put, came = nil, slot end
			slot.w = frame.wide
		else
			slot = slotOf[frame]
			new = not slot
			if new then
				slot = Slot()
				slot.frame, slot.put = frame, nil
				slotOf[frame] = slot
				slot.tabs:Show()
				came = slot
			end
			local name = Name(frame)
			if slot.name ~= name or force then
				slot.name = name
				-- (Its one label in a list of the slot's own: the tabs only read it.)
				slot.label = slot.label or {}
				slot.label[1] = name
				slot.tabs:SetLabels(slot.label)
				slot.open = nil
			end
			slot.w = slot.tabs:GetWidth()
		end
		slot.new = new
		landed = landed or frame == S.incoming
		order[i] = slot
	end
	Listed()
	S.syncing = false
	-- What was carried over the header has landed in the row: it goes where its room was shown.
	if landed then
		local room = lane:Unaim()
		S.aim = S.aim or room
		S.incoming, S.room = nil, nil
	end
	if came and S.aim and GetTime() - S.aimedAt <= K.AIMED then
		for i, slot in ipairs(order) do
			if slot == came then
				table.remove(order, i)
				break
			end
		end
		table.insert(order, min(S.aim, #order + 1), came)
		Listed()
		Keep()
	end
	S.aim = nil
	lane:Lay()
	for _, slot in ipairs(order) do
		if slot.new then
			slot.x = slot.to
			if slot.tabs then
				slot.a = fresh and 1 or 0
				slot.tabs:SetAlpha(slot.a)
			end
			Put(slot)
		end
	end
	ChatFrameUtil.ForEachChatFrame(ns.Look.Veil)
	R.Paint()
	R.Settle()
	Floats()
	driver:Wake()
end

-- Its windows in the row's order (the game's own while the row is away), for whoever lists them.
function R.Frames()
	if on and S.filled then return frames end
	return spec.list()
end

-- Whether a window's tab is the row's: the game's own is out of sight then.
function R.Has(frame)
	return on and (spec.has(frame) and true or false)
end

-- A tab was clicked. The dock shows its own windows; a row that shows its windows itself is told (`spec.clicked`).
function R.Clicked(frame, button)
	if on and spec.clicked then spec.clicked(frame, button) end
end

-- A tab of the row's is no longer the one in hand.
function R.Unlift()
	if G.lifted ~= R then return end
	G.lifted, G.says = nil, nil
	G.letGo:UnregisterEvent("GLOBAL_MOUSE_UP")
	G.Hand()
end

-- Seen and shaded

-- The row measured as it stands. S.left, S.foot: where its view starts on the screen. S.wide: how much of it is
-- seen, to its end or short of the gear over it. S.long: the row from its start to its last tab's end, the
-- conversations docked after the windows too. S.far: the furthest it scrolls. False while it can't be told.
local function Measure()
	S.left = nil
	if not row then return false end
	local left, right, foot = row:GetLeft(), row:GetRight(), row:GetBottom()
	if not (left and right and foot) or issecretvalue(left) or issecretvalue(right) or issecretvalue(foot) then return false end
	local seen = right
	local edge = spec.seenTo and spec.seenTo()
	if edge and edge < seen then seen = edge end
	local inset = max(0, right - seen)
	if inset ~= S.inset then
		S.inset = inset
		view:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -inset, 0)
		S.holder:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -inset, UI.LINE)
	end
	local long = lane.total
	local reach = spec.reach and spec.reach()
	local now = view:GetHorizontalScroll()
	if reach and not issecretvalue(reach) and not issecretvalue(now) then long = max(long, reach - left + now) end
	if long ~= S.long then child:SetWidth(max(1, long)) end
	S.left, S.right, S.foot, S.scale = left, right, foot, row:GetEffectiveScale()
	S.wide = max(0, seen - left)
	S.long = long
	S.far = max(0, long - S.wide)
	return true
end

-- An end the row runs past is shaded; one it shows whole is clear. (Told only what changed: asked at every step of
-- a glide.)
local function Shades()
	local shades = S.shades
	if not shades then return end
	local live = on and S.left ~= nil
	local before, after = live and S.at > 0.5, live and S.far - S.at > 0.5
	if before ~= S.before then
		S.before = before
		shades[1]:SetShown(before)
	end
	if after ~= S.after then
		S.after = after
		shades[2]:SetShown(after)
	end
end

-- The part of a tab in view, on the screen: its left and right, or nil for too little of it.
local function SeenPart(slot)
	local l = S.left - S.at + slot.x
	local r = l + slot.w
	if l < S.left then l = S.left end
	if r > S.left + S.wide then r = S.left + S.wide end
	if r - l < K.LEAST then return nil end
	return l, r
end

-- A button over each tab in view, set to click that window's game tab. Out of a fight they are laid where the tabs
-- stand. In one they can't be: each still on its tab stays, each other is covered, and they are laid once it is over.
-- (Left as they stand while anything is carried: the one the mouse is held on is the drag's own.)
local function Cover()
	if lane.carried or G.float or not row then return end
	local up = on and S.left ~= nil and row:IsVisible()
	local scale = row:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if InCombatLockdown() then
		for _, b in ipairs(overs) do
			if b.frame then
				local slot = up and slotOf[b.frame] or nil
				local stands = false
				if slot then
					local l, r = SeenPart(slot)
					stands = l ~= nil and Tenths(l * scale) == b.x and Tenths((r - l) * scale) == b.w
						and Tenths(S.foot * scale) == b.y
				end
				if b.block:IsShown() == stands then b.block:SetShown(not stands) end
				if not stands then S.owed = true end
			end
		end
		return
	end
	S.owed = false
	local n = 0
	-- (A guest takes its own clicks.)
	for _, slot in ipairs(up and S.own or NONE) do
		local l, r = SeenPart(slot)
		if l then
			n = n + 1
			local b = Over(n, overs)
			Clicks(b, slot.frame)
			Banded(b, slot.frame, K.OVER)
			b.slot, b.owner = slot, R
			-- (The wheel over a tab is the row's, as over the header beside it.)
			if not b.wheel then
				b.wheel = true
				b:EnableMouseWheel(true)
				b:SetScript("OnMouseWheel", K.Wheel)
			end
			local x, y, w, h = Tenths(l * scale), Tenths(S.foot * scale), Tenths((r - l) * scale), Tenths(K.tall * scale)
			if b.x ~= x or b.y ~= y or b.w ~= w or b.h ~= h then
				b.x, b.y, b.w, b.h = x, y, w, h
				Stood(b, l * scale, S.foot * scale, (r - l) * scale, K.tall * scale)
				Stood(b.block, l * scale, S.foot * scale, (r - l) * scale, K.tall * scale)
			end
			b.block:Hide()
			b:Show()
		end
	end
	for i = n + 1, #overs do
		local b = overs[i]
		if b.frame then
			b.frame, b.slot, b.x = nil, nil, nil
			b.block:Hide()
			b:Hide()
		end
	end
end

-- For the chat's grip: what stands highest over the header.
function R.Above()
	if not on then return nil end
	return overs[1] or row
end

-- The row drawn where it is.
local function Lay()
	if S.at ~= S.drawn then
		S.drawn = S.at
		view:SetHorizontalScroll(S.at)
		if ns.Window and ns.Window.Wake then ns.Window.Wake() end
	end
	Shades()
	Cover()
end

-- Carried

-- A tab held at a shaded end moves the row that way.
local function Creep(elapsed)
	if not S.left or S.far <= 0 then return end
	local into = CursorX() - S.left
	local way = (into < K.FADE and S.at > 0 and -1) or (into > S.wide - K.FADE and S.at < S.far and 1) or 0
	if way ~= 0 then
		S.at = max(0, min(S.at + way * K.CREEP * elapsed, S.far))
		S.to, S.away = S.at, true
	end
end

-- The row as it stands is the one kept, and listed so.
local function Ordered()
	Listed()
	Keep()
end

-- How far the mouse is off the row's band, past the slop: over it is more than none, under it less. None on it.
local function Off()
	if not S.foot then return 0 end
	local _, y = GetCursorPosition()
	y = y / row:GetEffectiveScale()
	local over, under = y - (S.foot + K.tall), S.foot - y
	if over > K.SLOP then return over - K.SLOP end
	if under > K.SLOP then return K.SLOP - under end
	return 0
end

-- The mouse on the row or near it: where a carried window is shown its room, and docks.
-- (By the row as it was last measured: asked at every move of the mouse under a carried window.)
local function OnRow(x, y)
	local scale = S.scale
	if not (S.left and scale) then return false end
	x, y = x / scale, y / scale
	return x >= S.left and x <= S.right and y >= S.foot - K.NEAR and y <= S.foot + K.tall + K.NEAR
end

local Leaves = spec.leaves

-- A carried tab pulled clear of the row: its window comes out of it (`spec.out`), following the mouse.
local function TearOff(slot)
	local frame = slot.frame
	local tab = TabOf(frame)
	if not (tab and S.left and S.gripX) or InCombatLockdown() then return false end
	-- Its header comes out with the spot the tab was taken by still under the mouse (S.gripX, S.gripY: R.LiftTab).
	-- The game holds it there from StartMoving on.
	local ui = UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	x, y = x / ui - S.gripX, y / ui - S.gripY
	-- The tab is let go of and the window watched before the game is asked anything.
	R.Unlift()
	lane:Cancel(true)
	Hold(frame)
	local ok, went = pcall(spec.out, frame, tab, x, y)
	if not ok then geterrorhandler()(went) end
	if spec.has(frame) then
		-- It never left the row: nothing is carried, and its tab goes home. (`spec.out` said true: the row came away
		-- with it, and stands under the mouse already. Its tab is on it at once.)
		Unhold(frame)
		if slotOf[frame] == slot then
			if ok and went == true then
				Sunk(slot)
				lane:Snap()
			else
				S.sinking, slot.sink = slot, slot.rise or 0
			end
		end
		Cover()
		driver:Wake()
		return false
	end
	-- (Its tab stood where it was pulled to. The row may not be filled again before that tab is wanted: a row of
	-- two stands down as one leaves.)
	if slotOf[frame] == slot then Release(frame, slot) end
	Taken(frame, tab)
	return true
end

-- The tell for a tab that can't leave is put away.
local function Untold()
	local slot = S.told
	if not slot then return end
	S.told = nil
	Shy.Hover.Hide(slot.tab, true)
end

-- A carried tab rises with the mouse as it leaves the row, and past the pull its window comes away. The tab of the
-- chat's own first window only gives a little, and says why once it is pulled as far.
-- On the row the tab keeps to its line. Leaving it, it closes on the mouse: at the pull it stands as far off the row
-- as the mouse has gone since the tab was taken, so its window comes out with no jump.
local function Pull(slot)
	local off = Off()
	if not Leaves(slot.frame) then
		Risen(slot, max(-K.GIVE, min(K.GIVE, off * K.STIFF)))
		if abs(off) >= K.PULL and S.told ~= slot then
			Untold()
			S.told = slot
			G.says = true
			G.Hand()
			Shy.Hover.Tip(slot.tab, slot.name, ns.Look.Locked() and K.held or spec.stays, { side = "TOP" })
		end
		return
	end
	local rise = off
	if off ~= 0 and S.grabY then
		local _, y = GetCursorPosition()
		rise = (y / S.scale - S.grabY) * min(1, abs(off) / K.PULL)
	end
	Risen(slot, rise)
	if abs(off) >= K.PULL then TearOff(slot) end
end

-- Whether a window's tab stands in the row.
function R.Holds(frame)
	return on and slotOf[frame] ~= nil
end

-- A tab of the row's taken up, to be carried along it or out of it (Lift asks, once it may be).
function R.LiftTab(frame)
	local slot = on and slotOf[frame]
	if not slot or lane.carried then return false end
	if not Measure() then return false end
	-- (Held by where the mouse went down on it, not where the drag was told.)
	local px, y = G.Pressed()
	local grab = max(0, min(px / S.scale - (S.left - S.at + slot.x), slot.w))
	if S.sinking then Sunk(S.sinking) end
	if not lane:Lift(slot, grab) then return false end
	-- The spot it is held by, for its window to come out by: how far the mouse is from the tab's left and from where
	-- its header's foot would stand (the screen's, in UIParent's units), and how high the mouse is on the row.
	local ui = UIParent:GetEffectiveScale()
	local scale = S.scale / ui
	S.gripX = grab * scale
	S.gripY = y / ui - (S.foot - (ns.Look.STRIP_FOOT - UI.LINE)) * scale
	S.grabY = y / S.scale
	G.lifted = R
	G.letGo:RegisterEvent("GLOBAL_MOUSE_UP")
	G.Hand()
	return true
end

-- Let go of: a tab is in the row where its room was, kept so, and glides home, down to the row if it had risen.
-- (A carried window lands by its own watch alone: Held.)
function R.DropTab()
	local slot = lane.carried
	-- (In hand by its word alone, nothing carried: it is in hand no more, and the mouse is listened for no longer.)
	if not slot then R.Unlift() end
	if G.float or not slot then return end
	R.Unlift()
	Untold()
	if (slot.rise or 0) ~= 0 then S.sinking, slot.sink = slot, slot.rise end
	lane:Drop()
	Ordered()
	if ns.Window and ns.Window.Wake then ns.Window.Wake() end
end

-- Where a window's tab stands in the row, and how many there are: for its menu to know what it can offer.
function R.Place(frame)
	local slot = on and slotOf[frame] or nil
	if not slot then return nil end
	return lane:Place(slot)
end

-- A window's tab a place along (`way`: -1 towards the row's start, 1 towards its end), from its menu.
function R.Nudge(frame, way)
	local at, count = R.Place(frame)
	local to = at and at + way
	if not to or lane.carried or to < 1 or to > count then return false end
	if InCombatLockdown() then
		ns.T:Print(K.fight)
		return false
	end
	lane:Move(slotOf[frame], to)
	Ordered()
	S.open = nil   -- (kept in view where it now stands)
	R.Settle(true)
	return true
end

-- A window of the game's carried over the header by its own tab: its room is shown where it would land. `x`: where
-- the mouse is, when the asker knows.
function R.Aim(frame, x)
	if not on or lane.carried or not frame or slotOf[frame] then return end
	local slot = guestSlot[frame]
	if slot and slot.listed then return end
	if not S.incoming then
		if not Measure() then return end
		if frame.guest then
			-- (A guest says how wide its tab is.)
			S.incoming, S.room = frame, frame.wide > 0 and frame.wide or 2 * K.STEP
		else
			-- (As wide as its name: out of the dock its own tab is its whole header.)
			local tab = TabOf(frame)
			local name = tab and tab:GetFontString()
			local wide = name and name:GetStringWidth()
			if not wide or issecretvalue(wide) then wide = 2 * K.STEP end
			S.incoming, S.room = frame, wide + K.SIDES
		end
	end
	S.aimedAt = GetTime()
	lane:Aim(S.room, (x and S.scale and x / S.scale or CursorX()) - S.left + S.at)
end

-- It left the header, or was let go of: the room closes. Let go of there, it docks next, and takes that place (Fill).
function R.Unaim()
	if not S.incoming then return end
	S.aim = lane:Unaim()
	S.incoming, S.room = nil, nil
end

-- Moving

-- A step of whatever moves: the tab carried, the others gliding to their places, the row to where it is going.
-- Still once all are there.
function R.Step(elapsed)
	if not on then return false end
	local moving = false
	if lane.carried then
		Creep(elapsed)
		Pull(lane.carried)
	end
	-- A tab let go of off the row glides back down to it.
	local sinking = S.sinking
	if sinking then
		local left = sinking.sink * (1 - min(1, elapsed * K.SLIDE))
		if abs(left) < 1 then
			Sunk(sinking)
		else
			sinking.sink = left
			Risen(sinking, left)
			moving = true
		end
	end
	if S.incoming and not lane.carried and S.incoming ~= G.float and not S.incoming.guest then
		-- (The game shows a window it carries its place every frame it is over the header: no word for a while, and it
		-- left. One the row carries says when it leaves (Held), and so does a guest.)
		moving = true
		if GetTime() - S.aimedAt > K.AIMED then R.Unaim() end
	end
	if lane:Step(elapsed) then moving = true end
	for _, slot in ipairs(S.own) do
		if slot.a < 1 then
			slot.a = min(1, slot.a + elapsed * K.APPEAR)
			slot.tabs:SetAlpha(slot.a)
			moving = true
		end
	end
	local gap = S.to - S.at
	if gap ~= 0 then
		if abs(gap) < 0.5 then
			S.at = S.to
		else
			S.at = S.at + gap * min(1, elapsed * K.EASE)
			moving = true
		end
	end
	Lay()
	return moving
end

-- Everything where it is going, at once (a fight is about to start: what takes the clicks is laid while it can be).
-- (A carried window is put down first, for every row: the fight's own watch.)
function R.Snap()
	R.DropTab()
	if S.sinking then Sunk(S.sinking) end
	lane:Snap()
	for _, slot in ipairs(S.own) do
		slot.a = 1
		slot.tabs:SetAlpha(1)
	end
	S.at = S.to
	Lay()
end

-- The row sent to `to`, held to what there is of it: gliding (or still gliding, to a new place), else at once.
local function Go(to, glide)
	to = max(0, min(to, S.far))
	-- (In a fight it stays where it is, unless there is less of it now.)
	if InCombatLockdown() and S.settled then to = min(S.at, S.far) end
	local gliding = driver:Awake() and S.at ~= S.to
	S.to = to
	if (glide or gliding) and row:IsVisible() and abs(to - S.at) >= 0.5 then
		driver:Wake()
		return
	end
	S.at = to
	Lay()
end

-- Where the row goes for a stretch of it to be all in view, from `to`: clear of the shade at an end the row runs
-- past, and its start seen if it is wider than the view.
local function Reveal(from, till, to)
	local lead = max(0, min(K.FADE, from))
	local trail = max(0, min(K.FADE, S.long - till))
	if till + trail > to + S.wide then to = till + trail - S.wide end
	if from - lead < to then to = from - lead end
	return to
end

-- The open tab's stretch of the row: a conversation docked over the chat's text, else the open window's.
local function OpenStretch()
	local own = spec.openTab and spec.openTab()
	if own then
		local l, r, now = own:GetLeft(), own:GetRight(), view:GetHorizontalScroll()
		if not (l and r) or issecretvalue(l) or issecretvalue(r) or issecretvalue(now) then return own end
		return own, l - S.left + now, r - S.left + now
	end
	local frame = spec.selected()
	local slot = frame and slotOf[frame]
	if slot then return slot, slot.to, slot.to + slot.w end
end

-- The row put right as things stand: held to what there is of it, and its open tab all in view unless the wheel
-- took the row off it. A tab just opened is glided to (`glide`: so is this); anything else (a tab come or gone, the
-- chat sized) is at once.
function R.Settle(glide)
	if not (on and Measure()) then
		Shades()
		Cover()
		return
	end
	local open, from, till = OpenStretch()
	glide = glide == true
	if open ~= S.open then
		glide, S.open, S.away = S.settled == true, open, false
	end
	local to = S.to
	if from and not S.away then to = Reveal(from, till, to) end
	Go(to, glide)
	S.settled = true
end

-- A window picked (its tab, or its row in a list): it is shown, wherever the wheel had left the row.
function R.Picked()
	if not on then return end
	local back = S.away == true
	S.away = false
	R.Paint()
	R.Settle(back)
end

-- What stands over the row's end came up or went away (the toolbar's gear): the row is seen to there. Nothing is
-- brought into view for it. Only a row left past its end glides back.
function R.Seen()
	if not (on and Measure()) then
		Shades()
		return
	end
	Go(S.to, true)
end

-- A notch of the wheel: the row a step along, gliding. It stays where the wheel leaves it until a tab is opened.
-- False when it didn't move (nowhere to go, or a fight).
function R.Scroll(delta)
	if not on or lane.carried or InCombatLockdown() or not Measure() then return false end
	local to = max(0, min(S.to - delta * K.STEP, S.far))
	if abs(to - S.to) < 0.5 then return false end
	S.away = true
	Go(to, true)
	return true
end

-- How far the row's tabs reach on the screen, wherever it is scrolled to (the toolbar folds to its gear once they
-- reach it), or nil.
function R.Right()
	if not (on and S.left) then return nil end
	return S.left - S.at + S.long
end

-- The chat moved, was sized or came back: what takes the clicks is laid where the tabs now stand.
function R.Check()
	if not (on and row) then return end
	local left, right, foot = row:GetLeft(), row:GetRight(), row:GetBottom()
	if issecretvalue(left) or issecretvalue(right) or issecretvalue(foot) then return end
	if left == S.left and right == S.right and foot == S.foot and row:GetEffectiveScale() == S.scale and not S.owed then return end
	R.Settle()
end

-- The row's pieces, made once.
local function Make()
	Once()
	row = CreateFrame("Frame", nil, spec.parent())
	row:SetFrameStrata("MEDIUM")
	row:SetFrameLevel(K.ROW)
	spec.stand(row)
	row:SetHeight(K.tall + K.REACH)
	row:EnableMouse(true)
	row:EnableMouseWheel(true)
	row:SetScript("OnMouseWheel", function(_, delta) R.Scroll(delta) end)
	row:SetScript("OnEnter", R.Check)
	row:SetScript("OnSizeChanged", function() R.Check() end)
	row:SetScript("OnHide", function() Cover() end)
	view = CreateFrame("ScrollFrame", nil, row)
	view:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT")
	view:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT")
	view:SetHeight(K.tall)
	child = CreateFrame("Frame", nil, view)
	child:SetSize(1, K.tall)
	view:SetScrollChild(child)
	-- The tabs stand on a strip whose line is the chat's own: ours is laid along it unseen, for the open tab's mark.
	strip = CreateFrame("Frame", nil, child)
	strip:SetFrameLevel(K.STRIP)
	strip:SetPoint("TOPLEFT", child, "TOPLEFT")
	strip:SetSize(1, K.tall)
	strip.shyStripColor = C.hudStrip
	strip.shyLine = UI.HeadLine(strip)
	strip.shyLine:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, -UI.HEAD_STRIP)
	strip.shyLine:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, -UI.HEAD_STRIP)
	UI.LineAlpha(strip.shyLine, 0)
	-- The shades, over the row's ends on the strip's band (between its lip and its line).
	local holder = CreateFrame("Frame", nil, row)
	holder:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, UI.LINE)
	holder:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, UI.LINE)
	holder:SetHeight(UI.HEAD_STRIP - UI.HEAD_LIP)
	holder:SetFrameLevel(K.SHADES)
	holder:EnableMouse(false)
	S.holder, S.shades = holder, {}
	for i, side in ipairs({ "LEFT", "RIGHT" }) do
		local shade = CreateFrame("Frame", nil, holder)
		shade:SetPoint("TOP" .. side)
		shade:SetPoint("BOTTOM" .. side)
		shade:SetWidth(K.FADE)
		shade:EnableMouse(false)
		shade.fill, shade.glint = UI.EdgeArt(shade, side)
		shade:Hide()
		S.shades[i] = shade
	end
	S.before, S.after = false, false
	driver = Shy.Driver(row, "chat: the tab row moves", R.Step)
	S.letGo = G.letGo   -- (for whoever looks at how the row stands)
	-- In the band of the windows it shows, with everything of theirs (Order.lua).
	if ns.Order then ns.Order.Keep(row, spec.selected, K.ROW, nil, S.Levels) end
	if spec.made then spec.made(row) end
end

-- A fight began or ended, or the screen's scale changed: what takes the clicks is laid while it can be.
function R.Fight(event)
	if not on then
		-- (Put away in a fight: what took the clicks goes now that it can.)
		if event == "PLAYER_REGEN_ENABLED" then Cover() end
		return
	end
	if event == "PLAYER_REGEN_DISABLED" then
		R.Snap()
	else
		S.owed = true
		R.Check()
	end
end

-- For a window carried, whatever row it came off: the row measured as it is taken up; whether the mouse is on the
-- row or near it; whether it lands here let go of at x, y (its room was shown here); it landing; its room forgotten.
function R.Measured() return on and Measure() end
function R.Near(x, y) return on and OnRow(x, y) end
function R.Takes(frame, x, y) return on and S.incoming == frame and Measure() and OnRow(x, y) end
-- `after`: it came with that window, and stands after it. The first of them goes where the room was shown (Fill).
function R.Take(frame, after)
	-- (Last in the game's own order: where it stands in the row is the row's to say.)
	S.aimedAt = GetTime()
	spec.take(frame, after)
	if not (after and spec.has(frame)) then return end
	local kept, id = Saved(), G.Id(frame)
	local at = PlaceOf(kept, id)
	if at then table.remove(kept, at) end
	local to = PlaceOf(kept, G.Id(after))
	table.insert(kept, to and to + 1 or #kept + 1, id)
	R.Fill(true)
end
function R.Forget()
	if not S.incoming then return end
	R.Unaim()
	S.aim = nil
end
-- Where the room stood, and it closes: for whoever lands what was carried some other way than by taking it.
function R.Room()
	if not S.incoming then return nil end
	R.Unaim()
	local at = S.aim
	S.aim = nil
	return at
end
-- The room as it is shown: the strip the tabs stand on, how far along it, how wide. Nil with none shown.
function R.Shown()
	local at = S.incoming and lane.room
	if not at then return nil end
	local x, i, gap, carried = 0, 0, lane.gap, lane.carried
	for _, thing in ipairs(lane.list) do
		if thing ~= carried then
			i = i + 1
			if i >= at then break end
			x = x + thing.w + gap
		end
	end
	return strip, x, S.room
end
-- The window the row is the header of now.
function R.Window() return on and spec.selected() or nil end
R.Cover = Cover

-- No tab is left half in sight. `now`: something was put down by hand, and every tab is in full at once. Else a tab
-- still coming in is seen there by the row's own step, and at once on a row out of sight, which runs no step.
function R.Whole(now)
	if not (on and row) or lane.carried then return end
	if not now and row:IsVisible() then
		driver:Wake()
		return
	end
	for _, slot in ipairs(S.own) do
		if slot.a < 1 then
			slot.a = 1
			slot.tabs:SetAlpha(1)
		end
	end
end

-- The row up with the chat's look, away without it: the game's own tabs and row are theirs again.
function R.Stand(up)
	up = up == true
	if up and not row then Make() end
	if not row then return end
	local was = on
	on = up
	if spec.dock then G.on = up end
	row:SetShown(up)
	if not up then
		driver:Rest()
		-- (The look put away: a window in hand is put down.)
		if spec.dock then Land(true) end
		Untold()
		if lane.carried then
			R.Unlift()
			Sunk(lane.carried)
			lane:Cancel(true)
		end
		if S.sinking then Sunk(S.sinking) end
		-- (Every tab is free again, on the row's line: the row stands up afresh for whatever windows it has then.)
		for frame, slot in pairs(slotOf) do Release(frame, slot) end
		wipe(order)
		lane:Unaim()
		lane:Snap()
		S.incoming, S.aim, S.room = nil, nil, nil
		Shades()
		Cover()
		Floats()
		if was and spec.rowed then spec.rowed() end
		return
	end
	if not was then
		S.at, S.to, S.open, S.away, S.settled, S.filled = 0, 0, nil, false, false, false
		S.sigCount = 0
		wipe(S.sigFrame)
		wipe(S.sigName)
	end
	-- Their words where the look stands them now, and the shades in the strip's face as the theme has it.
	for _, slot in ipairs(slots) do slot.tabs:Restand() end
	local face = C.hudStrip
	for i, shade in ipairs(S.shades) do
		UI.PaintEdge(shade.fill, shade.glint, i == 1 and "LEFT" or "RIGHT", face[1], face[2], face[3])
	end
	R.Fill(true)
	if not was and spec.rowed then spec.rowed() end
	R.Settle()
end

-- For whoever looks at how the row stands (its tests): its frame, its view, its tabs in order, what takes their
-- clicks, where it is, and the tabs' places.
function R.State() return row, view, order, overs, S, lane, floats end

-- For the conversations docked after the windows: what their strip lies in and stands after, or nil with the row away.
function R.After()
	if not (on and strip) then return nil end
	return child, strip
end

rows[#rows + 1] = R
return R
end

-- Out of the dock

-- A window out of the dock wears the game's own tab as its header. A button stands over that tab too: its clicks
-- are the game's, and a drag from it carries the window (Lift). Laid where the tab stands when something moved it:
-- the window shown, hidden, placed or sized, its tab the same, a place of the game's saved. Never by the clock.
-- Laid only out of a fight: in one, a button its tab moved from under is covered.
local F = { n = 0, fight = false }

-- Something may have moved a tab out of the dock: looked at once, after whatever is happening now.
Soon = function()
	if G.soon or not G.on then return end
	G.soon = true
	C_Timer.After(0, G.follow)
end

local function Followed(frame)
	seen[frame] = true
	frame:HookScript("OnShow", Soon)
	frame:HookScript("OnHide", Soon)
	frame:HookScript("OnSizeChanged", Soon)
	-- (The chat's own first window never leaves the dock.)
	if frame ~= DEFAULT_CHAT_FRAME then hooksecurefunc(frame, "SetPoint", Soon) end
	local tab = TabOf(frame)
	if tab then
		tab:HookScript("OnShow", Soon)
		tab:HookScript("OnHide", Soon)
		tab:HookScript("OnSizeChanged", Soon)
	end
end

-- The row a window's tab stands in, if any: the game's own tab for it is out of sight then.
local function Rowed(frame)
	for _, r in ipairs(rows) do
		if r.Has(frame) then return r end
	end
end

local function Floater(frame)
	if not seen[frame] then Followed(frame) end
	if frame.isDocked or frame == DEFAULT_CHAT_FRAME or frame == G.float or Rowed(frame) then return end
	local tab = TabOf(frame)
	if not (tab and tab:IsVisible()) then return end
	local l, foot, w, h = tab:GetLeft(), tab:GetBottom(), tab:GetWidth(), tab:GetHeight()
	if not (l and foot) or issecretvalue(l) or issecretvalue(foot) or issecretvalue(w) or issecretvalue(h) then return end
	local ui = UIParent:GetEffectiveScale()
	local scale = tab:GetEffectiveScale() / ui
	-- The whole header carries the window, whatever width its tab has: from the tab's start to its background's end.
	-- (A tab fitted while its window's width couldn't be read is only as wide as its name. It is fitted again here.)
	local bg = frame.Background
	local right = bg and bg:GetRight()
	if right and not issecretvalue(right) then
		local reach = right * bg:GetEffectiveScale() / ui - l * scale
		if reach > w * scale + 0.5 then
			if not F.fight and ns.Look.FitTab then ns.Look.FitTab(frame) end
			w = reach / scale
		end
	end
	local x, y, wide, tall = Tenths(l * scale), Tenths(foot * scale), Tenths(w * scale), Tenths(h * scale)
	if F.fight then
		for _, b in ipairs(floats) do
			if b.frame == frame then b.stands = b.x == x and b.y == y and b.w == wide and b.h == tall end
		end
		return
	end
	F.n = F.n + 1
	local b = Over(F.n, floats)
	Clicks(b, frame)
	-- (Over the game's tab in the window's band. `level`: how far into it, for what stands over this.)
	b.level = ns.Order.TAB + K.OVERTAB
	Banded(b, frame, b.level)
	if b.x ~= x or b.y ~= y or b.w ~= wide or b.h ~= tall then
		b.x, b.y, b.w, b.h = x, y, wide, tall
		Stood(b, l * scale, foot * scale, w * scale, h * scale)
		Stood(b.block, l * scale, foot * scale, w * scale, h * scale)
	end
	b.block:Hide()
	b:Show()
end

Floats = function()
	-- (Left as they stand while a window is carried: the one the mouse is held on is the drag's own.)
	if not G.letGo or G.float then return end
	if InCombatLockdown() then
		for _, b in ipairs(floats) do b.stands = false end
		F.fight = true
		if G.on then ChatFrameUtil.ForEachChatFrame(Floater) end
		F.fight = false
		for _, b in ipairs(floats) do
			if b.frame and b.block:IsShown() == b.stands then b.block:SetShown(not b.stands) end
		end
		return
	end
	F.n = 0
	if G.on then ChatFrameUtil.ForEachChatFrame(Floater) end
	for i = F.n + 1, #floats do
		local b = floats[i]
		if b.frame then
			b.frame, b.x = nil, nil
			b.block:Hide()
			b:Hide()
		end
	end
end
-- For what stands on a window's header over its tabs (Window.lua's toolbar): the level of what takes the clicks
-- highest there, into the window's band. A row's stand at a level of ours; a window alone has its own tab's.
function G.Top(frame)
	if frame.isDocked or Rowed(frame) then return K.OVER + 1 end
	for _, b in ipairs(floats) do
		if b.frame == frame then return (b.level or 0) + 1 end
	end
	return K.OVER + 1
end

G.follow = Shy.Clocked("chat: the tabs of windows out of the dock", function()
	G.soon = false
	-- (A carried window that went out of sight is carried no more.)
	local held = G.float
	if held and not held:IsShown() then Land(true) end
	Floats()
end)

-- A window carried

-- Where what is carried could go, the mouse at x, y: a row it is over shows it its room, and off every row a window
-- that stands alone lights (Shells.lua). Its own row goes with it: a shell carried by its header, the chat itself.
function G.Aimed(frame, x, y)
	local near
	for _, r in ipairs(rows) do
		if not r.Has(frame) and r.Near(x, y) then
			r.Aim(frame, x)
			near = near or r
		else
			r.Forget()
		end
	end
	local Sh = ns.Shells
	if Sh then Sh.Aim(not near and frame or nil) end
	G.Lit(frame, near)
end

-- How wide a tab of a window is: as wide as its name.
function G.Wide(frame)
	local tab = TabOf(frame)
	local name = tab and tab:GetFontString()
	local wide = name and name:GetStringWidth()
	if not wide or issecretvalue(wide) then wide = 2 * K.STEP end
	return wide + K.SIDES
end

-- What the carried window is over lights, and shows the shape of the tab it would be there (Drop.lua): in the room
-- `r` shows it, after the name of a window that stands alone, or nowhere yet with the mouse only somewhere on a
-- window. Asked as the mouse moves: only what changed is told. No word is drawn but the tab's own name.
function G.Lit(frame, r)
	local D = ns.Drop
	if not D then return end
	if not frame then
		G.litFor, G.litOnto = nil, nil
		D.Off()
		return
	end
	if G.litFor ~= frame then G.litFor, G.litOnto = frame, nil end
	local Sh = ns.Shells
	local to = r and r.Window() or nil
	if to then
		local strip, x, wide = r.Shown()
		if strip then
			G.litOnto = nil
			-- (Over a row it would join it is seen no more: the row shows the tab to come.)
			D.Over(frame, to)
			D.Light(to, true)
			D.Tab(strip, "BOTTOMLEFT", x, 0, wide, K.tall, TabOf(frame))
			return
		end
	end
	local onto = Sh and Sh.Aimed and Sh.Aimed() or nil
	D.Over(frame, onto)
	if onto then
		if G.litOnto ~= onto then
			G.litOnto = onto
			D.Light(onto, true)
			D.Tab(onto.Background, "TOPLEFT", G.Wide(onto) + K.GAP, ns.Look.STRIP_FOOT - UI.LINE, G.Wide(frame), K.tall,
				TabOf(frame))
		end
		return
	end
	G.litOnto = nil
	D.NoTab()
	to = to or (Sh and Sh.Over and Sh.Over()) or nil
	if to then D.Light(to, false) else D.Off() end
end

-- The row what is carried lands on, let go of at x, y: the one that showed it its room there. Every other forgets.
function G.Landing(frame, x, y, free)
	local to
	G.Lit(nil)
	for _, r in ipairs(rows) do
		if free and not to and r.Takes(frame, x, y) then to = r else r.Forget() end
	end
	return to
end

-- A window let go of near the layout's home for a second chat window (Shy.Console.ChatHome) settles there: its
-- middle within the home, G.HOME_REACH round it. It takes the home's place and size.
G.HOME_REACH = 60
function G.Home(frame)
	local l, b, w, h = Shy.Console.ChatHome()
	if not l then return end
	local left, bottom, width, height = frame:GetRect()
	if not left or issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height) then
		return
	end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local x, y, R = (left + width / 2) * k, (bottom + height / 2) * k, G.HOME_REACH
	if x < l - R or x > l + w + R or y < b - R or y > b + h + R then return end
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l / k, b / k)
	frame:SetSize(w / k, h / k)
end

-- A carried window let go of. On a row that showed it its room it lands there (Fill); anywhere else it stays where
-- it is, or settles in the layout's home for a second window (G.Home). The game's own steps for it (FCF_StopDragging), at the same moment. `fight`: a fight began under it: it is
-- put down where it is, and nothing of the dock is touched.
-- It stops following the mouse first, whatever comes after.
Land = function(fight)
	local frame = G.float
	if not frame then return end
	Unhold(frame)
	local tab = TabOf(frame)
	if tab then tab:UnlockHighlight() end
	local free = not fight and not InCombatLockdown()
	local x, y = GetCursorPosition()
	local to = G.Landing(frame, x, y, free)
	-- The windows that stand with it go where it goes, after it in their own order (Shells.lua). Let go of on a
	-- window that stands alone, they stand together from then on.
	local Sh = ns.Shells
	local with = Sh and Sh.With(frame) or NONE
	local onto = Sh and Sh.Aim(nil) or nil
	if to then
		to.Take(frame)
		local last = frame
		for _, other in ipairs(with) do
			to.Take(other, last)
			last = other
		end
	elseif free and onto and Sh.Join(frame, onto) then
		for _, other in ipairs(with) do Sh.Join(other, frame, nil, true) end
	elseif free then
		G.Home(frame)
		FCF_SetTabPosition(frame, 0)
		FCF_UpdateButtonSide(frame)
	end
	FCF_SavePositionAndDimensions(frame)
	if free and Sh then Sh.Settled(frame) end
	-- Whatever it joined comes up with it, and everything is where it stands before this returns: the rows measured,
	-- what takes their tabs' clicks laid, every level set (Order.lua). Nothing is left for a later frame.
	G.Rest(true)
	if ns.Order then
		ns.Order.Press(frame)
		ns.Order.Settle()
	end
	if ns.Window and ns.Window.Wake then ns.Window.Wake() end
end

-- Every row as it now stands, at once: measured where it is, what takes its tabs' clicks laid on them, no tab left
-- half in sight (`now`: R.Whole). The end of anything that changes what stands together. (A tab or a window in hand
-- is left to the hand.)
function G.Rest(now)
	for _, r in ipairs(rows) do
		r.Check()
		r.Whole(now)
		r.Cover()
	end
	Floats()
end

-- A carried window's own watch, each frame it is carried and at no other time. The mouse button let go lands it:
-- nothing else does but a fight. Its room on a row is looked for only when the mouse has moved.
local function Held()
	local frame = G.float
	if not frame then return false end
	if not IsMouseButtonDown("LeftButton") then
		Land()
		return false
	end
	local x, y = Shy.Hover.Cursor()
	if x == G.heldX and y == G.heldY then return true end
	G.heldX, G.heldY = x, y
	G.Keep(frame, x, y)
	if ns.Shells then ns.Shells.Follows(frame) end
	G.Aimed(frame, x, y)
	return true
end

-- A window is in hand from here: watched before anything is asked of the game, so nothing that goes wrong after
-- can leave it on the mouse.
Hold = function(frame)
	G.float, G.heldX, G.heldY = frame, nil, nil
	G.carry:Wake()
	G.Hand()
	-- (Carried, its ground is solid nowhere: nothing is measured as it moves.)
	if ns.Order and ns.Order.Carry then ns.Order.Carry(frame) end
end

-- It is in hand no longer, and follows the mouse no further.
Unhold = function(frame)
	G.float = nil
	G.carry:Rest()
	frame:StopMovingOrSizing()
	G.Hand()
	if ns.Order and ns.Order.Carry then ns.Order.Carry(nil) end
end

-- A window is carried now: its tab is lit, and the chat lights as where it can go.
Taken = function(frame, tab)
	for _, r in ipairs(rows) do r.Measured() end
	tab:LockHighlight()
	-- (In hand, it is over every other chat window.)
	if ns.Order then ns.Order.Press(frame) end
end

-- A window out of the dock taken up by its tab: it follows the mouse, as the game's own tab has it follow.
local function Carry(frame)
	local tab = TabOf(frame)
	if not tab then return false end
	-- Held by the spot the mouse went down on: it catches up with the mouse at once.
	G.Grip(frame, G.Pressed())
	Hold(frame)
	frame:StartMoving()
	G.Keep(frame, GetCursorPosition())
	Taken(frame, tab)
	return true
end

-- Whether anything may be taken up: not in a fight (what takes the clicks couldn't follow). Says why not.
-- (The screen's lock holds the chat itself and nothing else of the chat's: Look.Locked, the dock's `leaves`.)
local function May()
	if InCombatLockdown() then
		ns.T:Print(K.fight)
		return false
	end
	return true
end

-- A window's tab taken up: one in a row to be carried along it, or out of it; one out of the dock to carry its
-- window.
Lift = function(frame)
	if not G.on or not frame or G.lifted or G.float then return false end
	local owner
	for _, r in ipairs(rows) do
		if r.Holds(frame) then
			owner = r
			break
		end
	end
	local loose = not owner and not frame.isDocked and frame ~= DEFAULT_CHAT_FRAME
	if not loose and not owner then return false end
	if not May() then return false end
	if loose then return not G.Stays(frame) and Carry(frame) end
	return owner.LiftTab(frame)
end

-- Whether the screen's lock holds a window out of the dock where it stands (Shells.lua): it is not taken up by its
-- own tab, nor a shell by its header. The padlock the core shows on it under the mouse says why. (A tab of a held
-- shell's still comes off its row: R.LiftTab.)
function G.Stays(frame)
	local Sh = ns.Shells
	return Sh ~= nil and Sh.Held(frame)
end

-- A whole window out of the dock taken up, whatever row its tab stands in: a shell carried by its header where no
-- tab stands, the windows that stand with it going where it goes.
local function Whole(frame)
	if not G.on or not frame or G.lifted or G.float or frame.isDocked or frame == DEFAULT_CHAT_FRAME then return false end
	return May() and not G.Stays(frame) and Carry(frame)
end

-- The tab in hand let go of. (A carried window lands by its own watch alone: Held.)
Drop = function()
	if G.lifted then G.lifted.DropTab() end
end

-- What every row shares, made with the first.
Once = function()
	if G.letGo then return end
	-- A drag never tells its end to a button put away meanwhile: the mouse let go anywhere does.
	G.letGo = CreateFrame("Frame")
	G.letGo:SetScript("OnEvent", Shy.Clocked("chat: a carried tab let go", Drop))
	-- A carried window's watch stands apart from the rows: it runs whatever they do, and only while one is carried.
	G.carry = Shy.Driver(G.letGo, "chat: a window carried", Held)
	hooksecurefunc("FCF_SetTabPosition", Soon)
	hooksecurefunc("FCF_SavePositionAndDimensions", Soon)
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:RegisterEvent("UI_SCALE_CHANGED")
	watch:SetScript("OnEvent", Shy.Clocked("chat: the tab row's clicks", function(_, event)
		local fight = event == "PLAYER_REGEN_DISABLED"
		if fight and G.on then Land(true) end
		for _, r in ipairs(rows) do r.Fight(event) end
		if not fight and (G.on or event == "PLAYER_REGEN_ENABLED") then Floats() end
	end))
	for _, word in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_STILL", "SHY_HUD_RESIZED", "SHY_HUD_RELAID", "SHY_HUD_SCALED" }) do
		Shy:On(word, function()
			for _, r in ipairs(rows) do r.Check() end
		end)
	end
end

-- The game's dock: the first row

-- The windows in the row, by their numbers, as kept for the character. With none kept yet: the row the game's own
-- saved places give.
local function Kept()
	ShyChatHistory = ShyChatHistory or {}
	local kept = ShyChatHistory.tabRow
	if type(kept) ~= "table" then
		kept = {}
		local setup = Shy.Setup and Shy.Setup.Dock
		local plan = setup and setup.List and setup.List()
		for _, id in ipairs(type(plan) == "table" and plan or NONE) do kept[#kept + 1] = id end
		ShyChatHistory.tabRow = kept
	end
	return kept
end

-- A carried tab pulled clear of the row: its window comes out of the dock with its tab's left and foot at x, y (the
-- screen's, in UIParent's units), and follows the mouse from there. The game's own steps for a tab dragged out of
-- its dock (its OnDragStart), at the same moment.
local function Out(frame, tab, x, y)
	-- (As big out of the dock as it showed in it: measured before the game lets it go.)
	local wide, tall = G.Seen(DEFAULT_CHAT_FRAME)
	FCF_UnDockFrame(frame)
	if frame.isDocked then return end
	FCF_SetLocked(frame, false)
	G.ByTab(frame, tab, x, y, wide, tall)
	frame:StartMoving()
end

-- How big a window shows on the screen (the screen's pixels): its background, which is what is seen of it. nil
-- while the game keeps that secret.
function G.Seen(frame)
	local bg = frame.Background
	local wide, tall = bg and bg:GetWidth(), bg and bg:GetHeight()
	if not (wide and tall) or issecretvalue(wide) or issecretvalue(tall) then return nil end
	local s = frame:GetEffectiveScale()
	return wide * s, tall * s
end

-- A window made to show as big as that, once: its own size set so its background is. Out of the dock the game
-- leaves a window the size it last had by itself, and keeps the combat log's background higher than the window's
-- own top, over its row of filters: the same size of window would show taller by that row.
function G.Fit(frame, wide, tall)
	local now, high = G.Seen(frame)
	local w, t = frame:GetWidth(), frame:GetHeight()
	if not (wide and now and w and t) or issecretvalue(w) or issecretvalue(t) then return end
	local s = frame:GetEffectiveScale()
	local dw, dt = (wide - now) / s, (tall - high) / s
	if math.abs(dw) < G.SAME and math.abs(dt) < G.SAME then return end
	frame:SetSize(w + dw, t + dt)
end

-- A window out of the dock stood with its tab's left and foot at x, y, and as big as `wide` by `tall` shows (nil:
-- as it is).
function G.ByTab(frame, tab, x, y, wide, tall)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
	if wide then G.Fit(frame, wide, tall) end
	FCF_SetTabPosition(frame, 0)
	-- Held by that spot from here. The game stands a tab a little in from its window's background, its foot on the
	-- background's top: the window is stood by its background, which is measured with the window itself.
	local ui = UIParent:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	G.gripL, G.gripT = cx - x * ui + G.TAB_IN * tab:GetEffectiveScale(), y * ui - cy
	G.Keep(frame, cx, cy)
end

local R = New({
	dock = true,
	stays = K.stays,
	kept = Kept,
	list = function()
		local list = GeneralDockManager.DOCKED_CHAT_FRAMES
		return type(list) == "table" and list or NONE
	end,
	selected = function() return GeneralDockManager.selected end,
	has = function(frame) return frame.isDocked end,
	-- Any docked window can leave it but the dock's own first, which the game keeps there. That one leaves with the
	-- dock itself, while the chat can be moved: the windows docked with it stay behind together (Shells.lua).
	leaves = function(frame)
		if frame == DEFAULT_CHAT_FRAME or frame == GeneralDockManager.primary then
			local Sh = ns.Shells
			return Sh ~= nil and Sh.CanSplit()
		end
		return frame.isDocked ~= nil
	end,
	out = function(frame, tab, x, y)
		if frame == DEFAULT_CHAT_FRAME or frame == GeneralDockManager.primary then return ns.Shells.Split(x, y) end
		return Out(frame, tab, x, y)
	end,
	-- (One that came with another leaves that other the open one.)
	take = function(frame, after) FCF_DockFrame(frame, nil, after == nil) end,
	parent = function() return GeneralDockManager end,
	stand = function(row)
		local bg, foot = DEFAULT_CHAT_FRAME.Background, ns.Look.STRIP_FOOT - UI.LINE
		row:SetPoint("BOTTOMLEFT", bg, "TOPLEFT", 0, foot)
		row:SetPoint("BOTTOMRIGHT", bg, "TOPRIGHT", 0, foot)
	end,
	-- Kept readable with the chat while the HUD is faded; the header where no tab stands carries the chat.
	made = function(row)
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then immersion.Watch("chat", row) end
		ns.Look.Handle(row)
	end,
	-- Short of the toolbar's gear while that is up over the row's end.
	seenTo = function()
		local primary = GeneralDockManager.primary or DEFAULT_CHAT_FRAME
		return primary and ns.Window and ns.Window.RowEnd and ns.Window.RowEnd(primary)
	end,
})
ns.Row = R
-- One mouse for every row: what takes a tab up or lets it go asks here.
R.Lift, R.Drop, R.Floats, R.New, R.Rowed, R.ByTab, R.Carry = Lift, Drop, Floats, New, Rowed, G.ByTab, Whole
R.Top = G.Top
R.Rest = G.Rest
-- What stands over a row's end came up or went away: the dock's row looks, or the row `frame` stands in.
function R.SeenBy(frame)
	if not frame then return R.Seen() end
	local r = Rowed(frame)
	if r then r.Seen() end
end
R.Aimed, R.Landing, R.Press, R.Id, R.FrameOf = G.Aimed, G.Landing, G.Press, G.Id, G.Frame
-- Whether a tab or a window is in hand.
function R.InHand() return G.lifted ~= nil or G.float ~= nil end

-- The dock's row in a given order (by the windows' numbers): it is the one kept. A row planned by setup comes so.
function R.Order(ids)
	if type(ids) ~= "table" then return end
	ShyChatHistory = ShyChatHistory or {}
	local kept = {}
	for _, id in ipairs(ids) do
		local known = false
		for _, other in ipairs(kept) do known = known or other == id end
		if (type(id) == "number" or type(id) == "string") and not known then kept[#kept + 1] = id end
	end
	ShyChatHistory.tabRow = kept
	R.Fill(true)
	R.Settle()
end
Shy:On("SHY_CHAT_ROW", R.Order)
