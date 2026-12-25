-- The chat's tab row, along its whole header. Every docked window gets a core tab (like the docked conversations
-- in Whispers.lua), in an order saved per character. The game's tabs are hidden under the row (Look.lua).
-- A tab dragged along the row lands where it's dropped (UI.Lane). A tab pulled off the row comes away as its
-- window. The chat's first window never leaves the dock. The screen lock is the one switch.
--
-- A carried window is dropped by the mouse button alone, checked each frame it's carried. A drag's end is never
-- sent to a button that changed under it, the same as with the game's tab.
--
-- Taint: a press on a tab goes to the game's tab. A secure button sits over each visible tab, and over each undocked
-- window's tab, and clicks the window's game tab. A right click opens our menu (UI.Menu).
-- The chat's one exception to its taint rule (Look.lua) is docking and undocking by drag. Only the game can do it,
-- so this calls its steps at the moments its tab does (OnDragStart, FCF_StopDragging): FCF_UnDockFrame,
-- FCF_SetLocked, FCF_SetTabPosition, FCF_UpdateButtonSide, FCF_DockFrame, FCF_SavePositionAndDimensions.
-- Only from the drag, never in combat. None of the game's marks for a carried window is written (MOVING_CHATFRAME,
-- SELECTED_CHAT_FRAME, the tab's fields and scripts), because the press that began the drag was the game's.
-- The dock fields those calls write are then tainted by us. That's the risk taken for the drag with a mouse and
-- keyboard. In gamepad mode the game reads those fields when chat is focused and then refuses the gamepad's keys, so
-- there the game's tab takes the drag and the game docks and undocks (N, "Gamepad mode" below).
-- The buttons are children of UIParent, placed by coordinates. Anything a protected frame anchors to becomes
-- protected, and the chat must stay free to move. They can't move in combat, so the row doesn't move then. A
-- button whose tab moved under it anyway stays covered until combat ends, so nothing unseen is clicked.
--
-- The row is visible to short of the game's arrow, or of the toolbar's gear over its end (Window.RowEnd).

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
-- Without the core's lane there's no row, and the game's tabs stay.
if not UI.Lane then return end
local C = UI.colors

-- FADE: width of a shaded end. STEP: one wheel notch. EASE, SLIDE: glide speeds of the row and a tab. CREEP: how
-- fast a tab held at a shaded end scrolls the row, per second. LEAST: the least visible width of a tab that takes a
-- click. GAP: between tabs. AIMED: seconds after a window was last shown its room that docking counts as dropped
-- there. REACH: how far over the strip the row takes the mouse (the game's tabs reach that high). QUIET: how far a
-- tab's color dims at rest. WASH: your color on a carried tab. APPEAR: how fast a new tab fades in. SIDES: the
-- room around a tab's name. PEOPLE: how many gone whisper windows a shell's row remembers.
-- ROW to OVER: frame levels. The row sits under its tabs, a carried tab over the others, the shades over all of
-- them, and the click buttons over those.
-- SLOP: how far off the row the mouse goes before a carried tab rises. PULL: how far it rises before its window
-- comes away. Together they're a tab's height, so dragging along the row never does it. NEAR: how near the row a
-- carried window is shown its room. OVERTAB: an undocked tab's button level over the tab. GIVE, STIFF: how far the
-- first window's tab gives when pulled, and what share of the pull. CORNER: the most a window's tab sits from its
-- window's corner.
local K = {
	FADE = 24, STEP = 40, EASE = 14, SLIDE = 16, CREEP = 480, LEAST = 6, GAP = 1, AIMED = 0.5, REACH = 6,
	QUIET = 0.3, WASH = 0.16, APPEAR = 8, SIDES = 20, PEOPLE = 24,
	SLOP = 6, PULL = 18, NEAR = 10, OVERTAB = 2, GIVE = 5, STIFF = 0.2, CORNER = 64,
	ROW = 15, STRIP = 20, LIFTED = 25, SHADES = 26, OVER = 28,
	tall = UI.HEAD_STRIP + UI.LINE,
	CLICKS = { [1] = "LeftButton", [3] = "MiddleButton" },   -- by button number, for *type1 and *type3
	CLICK = "/click %sTab %s",
	BEAT = { 0.25, 0.5, 0.25, 0.5 },   -- alert flash seconds: up, held, down, off. The game's timing
	fight = "Tabs stay put in a fight. Move them when it's over.",
	stays = "This is your main chat. It stays in the row.",
	held = "The screen is locked. Unlock it to move the chat.",
}

local NONE = {}
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local rows = {}                                       -- every row made, the dock's first
function K.Wheel(self, delta)
	local owner = self.owner
	if owner then owner.Scroll(delta) end
end
local floats = {}                                     -- click buttons over undocked windows' tabs
local seen = setmetatable({}, { __mode = "k" })       -- chat windows whose showing and hiding is followed
-- What the one mouse holds across rows. `float`: a carried window. `lifted`: the row a tab is carried along.
local G = { on = false }
-- Tells the core while the mouse holds a tab or window, so nothing pops up and no handle offers itself under it.
-- Not while `says` shows our note on why the first window stays.
function G.Hand()
	local HUD = Shy.HUD
	if HUD and HUD.Hand then HUD.Hand("chat", (G.lifted ~= nil or G.float ~= nil) and not G.says) end
end

-- The game reports a drag only a few pixels after the press, so the press is recorded.
function G.Press()
	G.pressX, G.pressY = GetCursorPosition()
end
function G.Pressed()
	local x, y = G.pressX, G.pressY
	G.pressX, G.pressY = nil, nil
	if not x then x, y = GetCursorPosition() end
	return x, y
end

-- The spot a carried window is held by: the mouse's offset (screen pixels) from its background's top left.
function G.Grip(frame, x, y)
	G.gripL = nil
	local bg = frame.Background
	local l, t = bg:GetLeft(), bg:GetTop()
	if not (l and t) or issecretvalue(l) or issecretvalue(t) then return end
	local s = frame:GetEffectiveScale()
	G.gripL, G.gripT = x - l * s, t * s - y
end

-- Keeps a carried window on that spot. StartMoving holds it by wherever it was when asked. If that's off, the
-- window is moved and handed to the game again, once.
G.HELD, G.TAB_IN = 0.5, 2   -- closer than HELD counts as there. TAB_IN: how far in the game sets an undocked tab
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
		-- The game holds it by that spot from here, so nothing more is measured this carry.
		G.gripL = nil
		return
	end
	frame:StopMovingOrSizing()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + dx, top + dy)
	frame:StartMoving()
end

-- Makes a window out of the dock follow the mouse. ShyCore drags the window's HUD piece, so it snaps and docks to the
-- rest of the HUD (Piece.lua). If it refuses, the game moves the window and nothing snaps.
-- x, y: the spot of the window to hold, in screen pixels. Nil for the spot under the mouse.
function G.Start(frame, x, y)
	frame:StopMovingOrSizing()
	local Piece = ns.Piece
	if Piece and Piece.Take(frame, x, y) then
		G.byCore, G.gripL = true, nil
		return
	end
	frame:StartMoving()
end
local Lift, Drop, Hold, Unhold, Taken, Land, Floats, Soon, Once

local function TabOf(frame)
	return _G[frame:GetName() .. "Tab"]
end

-- A window's saved id is its number. A whisper window is reused for whoever whispers next, so it's keyed by who
-- it's for: "w:Name", or "bn:Name" for a Battle.net friend. A secret name falls back to the number.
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

-- Returns the window for an id, or nil. A whisper window only while the game has one open for that person.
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

local function Tenths(n)
	return floor(n * 10 + 0.5)
end

-- What a tab is wide besides its name.
function G.Sides(tab)
	local D = ns.Dress
	return D and D.Room(tab) or K.SIDES
end

-- The light under the mouse in a look that dresses chat as a game client. The click buttons cover the tabs, so none
-- of them hears the mouse itself. A lone window's tab is the game's, and is lit as the game lights one it holds.
function G.Under(b, over)
	local D = ns.Dress
	if not D then return end
	D.Hover(over and b.slot or nil)
	local was = b.lights
	b.lights = nil
	-- A carried window's tab stays lit until it's put down (Land).
	if was and not (G.float and TabOf(G.float) == was) then was:UnlockHighlight() end
	if over and b.frame and not b.slot and D.Worn() then
		b.lights = TabOf(b.frame)
		b.lights:LockHighlight()
	end
end

local function Tell(script)
	return function(self)
		local slot = self.slot
		local tab = slot and slot.tab
		local fn = tab and tab:GetScript(script)
		if fn then fn(tab) end
	end
end

-- A click button sits in its window's band over the tab (Order.lua).
local function Banded(b, frame, at)
	local O = ns.Order
	if b.banded == frame then return end
	b.banded = frame
	O.Keep(b, frame, at)
	O.Keep(b.block, frame, at + 1)
end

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
		G.Under(self, true)
		local owner = self.owner or rows[1]
		if owner then owner.Check() end
	end)
	local went = Tell("OnLeave")
	b:SetScript("OnLeave", function(self)
		went(self)
		G.Under(self, false)
	end)
	b:HookScript("OnMouseDown", G.Press)
	b:SetScript("OnDragStart", function(self)
		if self.frame then Lift(self.frame) end
	end)
	b:SetScript("OnDragStop", function() Drop() end)
	-- A right click isn't the game's. It opens our menu (K.Menu) on release.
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
	-- Covers the button in combat once its tab has moved away.
	local block = CreateFrame("Frame", nil, UIParent)
	block:SetFrameStrata("MEDIUM")
	block:SetFrameLevel(K.OVER + 1)
	block:EnableMouse(true)
	block:Hide()
	b.block = block
	pool[i] = b
	return b
end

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

-- Gamepad mode. FCF_DockFrame and FCF_UnDockFrame called from here taint the dock, and once chat is focused the game
-- refuses SetPreferredGamepadInteractTarget and UseAction. So the game's tab is placed over ours, invisible, and takes
-- the clicks and the drag. Its OnDragStart undocks the window and its OnUpdate (FCFTab_OnUpdate) docks it. This only
-- post-hooks them. The dock's first window never leaves, so it keeps our click button.
-- N.at: game tab -> { frame, slot, owner }. slot and owner (the row) are nil for a window alone.
-- N.out, N.outAt: the window the game last undocked, and when. N.unseen: tabs scrolled out of view, their mouse off.
local N = { at = setmetatable({}, { __mode = "k" }), hooked = setmetatable({}, { __mode = "k" }),
	unseen = setmetatable({}, { __mode = "k" }) }

function N.Takes(frame)
	if not UI.PadOn() or frame == DEFAULT_CHAT_FRAME or frame == GeneralDockManager.primary then return false end
	-- The game doesn't drag a locked window that's out of the dock.
	return frame.isDocked ~= nil or not frame.isLocked
end

function N.Hook(tab)
	if N.hooked[tab] then return end
	N.hooked[tab] = true
	local enter, leave = Tell("OnEnter"), Tell("OnLeave")
	tab:HookScript("OnEnter", function(self)
		local at = N.at[self]
		if not at then return end
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
		at.over = true
		enter(at)
		G.Under(at, true)
		if at.owner then at.owner.Check() end
	end)
	tab:HookScript("OnLeave", function(self)
		local at = N.at[self]
		if not (at and at.over) then return end
		at.over = nil
		leave(at)
		G.Under(at, false)
	end)
	tab:HookScript("OnClick", function(self, button)
		local at = N.at[self]
		if at and at.owner then at.owner.Clicked(at.frame, button) end
	end)
	tab:HookScript("OnMouseUp", function(self, button)
		local at = N.at[self]
		if at and button == "RightButton" then K.Menu(at.frame, at.slot and at.slot.tab) end
	end)
	-- For a docked window N.at is already nil here: the game's OnDragStart undocks it first, the row refills and Release
	-- calls N.Free. So the frame comes from the tab's id.
	tab:HookScript("OnDragStart", function(self)
		if not (G.on and UI.PadOn()) then return end
		local at = N.at[self]
		local frame = at and at.frame or _G["ChatFrame" .. self:GetID()]
		if frame then N.Taken(frame, self, at and at.owner) end
	end)
end

-- Gives a tab back to the game. `unseen`: it stays in its row but is scrolled out of view, so it takes no mouse.
function N.Free(frame, unseen)
	local tab = TabOf(frame)
	local at = tab and N.at[tab]
	if at then
		if at.over then
			Tell("OnLeave")(at)
			G.Under(at, false)
		end
		N.at[tab] = nil
		tab:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
		if ns.Order then ns.Order.Stir() end
	end
	unseen = unseen or nil
	if tab and N.unseen[tab] ~= unseen then
		N.unseen[tab] = unseen
		tab:EnableMouse(not unseen)
	end
end

-- Whether a tab takes the mouse over ours now, for its frame level (Order.lua). Nil when it doesn't.
function N.Level(frame)
	local at = N.at[TabOf(frame)]
	return at and at.slot and K.OVER or nil
end

-- Lets a tab take the mouse for us. A right click opens our menu, so the game's tab doesn't get it.
function N.Hold(frame, tab, slot, owner)
	local at = N.at[tab]
	if at and at.frame == frame and at.slot == slot then return end
	N.Free(frame)
	N.Hook(tab)
	N.at[tab] = { frame = frame, slot = slot, owner = owner }
	tab:RegisterForClicks("LeftButtonUp", "MiddleButtonUp")
	if ns.Order then ns.Order.Stir() end
end

-- The dock's scroll frame is anchored to its last fixed tab (General, the combat log). Moving that tab would resize it,
-- so it's anchored to the dock where it is now. The game anchors it to the tab again at its next pass.
function N.Pin(tab)
	local dock = GeneralDockManager
	local scroll = dock.scrollFrame
	for i = 1, scroll:GetNumPoints() do
		local _, to = scroll:GetPoint(i)
		if to == tab then
			local l, r, foot = scroll:GetLeft(), scroll:GetRight(), scroll:GetBottom()
			local left, under = dock:GetLeft(), dock:GetBottom()
			if not (l and r and foot and left and under) or issecretvalue(l) or issecretvalue(left) then return end
			scroll:SetPoint("LEFT", dock, "LEFT", l - left, 0)
			scroll:SetPoint("BOTTOMRIGHT", dock, "BOTTOMLEFT", r - left, foot - under)
			return
		end
	end
end

-- Places a window's game tab over our tab: x from the left of `row`, `wide` wide, both in the row's units.
function N.Seat(slot, owner, row, x, wide)
	local frame = slot.frame
	local tab = TabOf(frame)
	N.Hold(frame, tab, slot, owner)
	local dock = GeneralDockManager
	-- The dock's scroll frame would clip it.
	if frame.isDocked and tab:GetParent() == dock.scrollFrame:GetScrollChild() then tab:SetParent(dock) end
	local k = row:GetEffectiveScale() / tab:GetEffectiveScale()
	x, wide = x * k, wide * k
	local point, to, _, atX, atY = tab:GetPoint(1)
	if point ~= "BOTTOMLEFT" or to ~= row or tab:GetNumPoints() ~= 1 or abs(atX - x) > 0.05 or atY ~= 0 then
		if frame.isDocked then N.Pin(tab) end
		tab:ClearAllPoints()
		tab:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, 0)
	end
	local now = tab:GetWidth()
	if issecretvalue(now) or abs(now - wide) > 0.05 then tab:SetWidth(wide) end
	local O = ns.Order
	local level = O and O.Level(frame, K.OVER) or K.OVER
	if tab:GetFrameLevel() ~= level then tab:SetFrameLevel(level) end
	-- A shell's windows have their tabs hidden (Shells.lua).
	if not tab:IsShown() then tab:Show() end
end

-- The game began to drag a window by its tab. It's followed like one we carry, so rows open a gap for it.
-- `owner`: the row its tab was in, nil for one that was docked, since the game undocked it before this.
function N.Taken(frame, tab, owner)
	if MOVING_CHATFRAME ~= frame then return end
	local docked = N.out == frame and N.outAt == GetTime()
	N.out = nil
	if docked and ns.Shells then ns.Shells.Pulled(frame) end
	-- In combat the game carries it alone. It's sorted out when it lands (N.Landed).
	if G.float or InCombatLockdown() then return end
	G.theirs, G.late = true, 0
	Hold(frame)
	if docked then
		-- Out of the dock the game restores its last size there. Keep the size it had docked.
		local wide, tall = G.Seen(DEFAULT_CHAT_FRAME)
		local x, y = frame:GetLeft(), frame:GetTop()
		if x and y and not issecretvalue(x) and not issecretvalue(y) then
			frame:StopMovingOrSizing()
			G.ByTab(frame, tab, x, y, wide, tall)
			G.Start(frame)
		end
	elseif owner then
		owner.Pulled(frame, tab)
	else
		G.Start(frame)
	end
	Taken(frame, tab)
end

-- The game let go of a window it carried, and docked it if it was over the dock.
function N.Landed(tab)
	local frame = _G["ChatFrame" .. tab:GetID()]
	if not (frame and G.on and UI.PadOn()) then return end
	if G.float == frame then return Land() end
	if ns.Shells then ns.Shells.Settled(frame) end
	G.Rest(true)
end

-- A row for the windows `spec` owns. The row calls:
--   list()                  its windows, as the game lists them
--   kept()                  their numbers in the row's order, kept for the character
--   selected()              the one showing
--   has(frame)              whether a window is in it now
--   leaves(frame)           whether a window can be carried out of it
--   out(frame, tab, x, y)   takes a window out, its tab's left and foot at x, y. It follows the mouse from there
--   take(frame)             a carried window was dropped on the row
--   clicked(frame, button)  a tab was clicked (the game's click on that window's tab came first)
--   parent()                the parent for the row's frame
--   stand(row, start)       places the row's frame. `start`: how far in from the window's left its tabs begin (nil: 0)
--   made(row)               its frames were just made
--   seenTo()                the screen x where the row's visible part ends, when something covers its end
--   reach()                 the screen x where whatever follows its tabs ends
--   openTab()               the open tab, when it isn't one of the windows' (a conversation docked after them)
--   over(frame)             whether something covers a window's text
--   rowed()                 the row was shown or hidden
--   stays                   the text shown for a window that can't leave
--   dock                    true for the game's dock. The look's switch turns this row on and off
-- Everything down to `return R` belongs to one row and is unindented.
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
-- A guest is someone else's tab in the row, a conversation docked in chat (`spec.guests()`). It draws and clicks
-- itself. The row keeps its place and room. To the row it's
-- { guest = true, wide = its tab's width, GetID() = its id in the kept order, Put(strip, x) = sets it there }.
local guestSlot = setmetatable({}, { __mode = "k" })  -- guest -> its place among the tabs

function S.At(n)
	return (row and row:GetFrameLevel() or K.ROW) - K.ROW + n
end

function S.Levels()
	if not (strip and S.holder) then return end
	strip:SetFrameLevel(S.At(K.STRIP))
	S.holder:SetFrameLevel(S.At(K.SHADES))
	for _, slot in ipairs(slots) do slot.tabs:SetFrameLevel(S.At(slot.lifted and K.LIFTED or K.STRIP + 1)) end
end

local Saved = spec.kept

local function PlaceOf(kept, id)
	for i, other in ipairs(kept) do
		if other == id then return i end
	end
end

local function ByPlace(a, b)
	return S.places[G.Id(a)] < S.places[G.Id(b)]
end

-- A window the row doesn't know goes at its end, so tabs keep the order they came in.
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
	for _, guest in ipairs(S.guests or NONE) do
		local id = guest:GetID()
		if not PlaceOf(kept, id) then kept[#kept + 1] = id end
		docked[id] = true
		sorted[#sorted + 1] = guest
	end
	-- Gone whisper windows leave the dock's row, so whoever comes back is last. A shell's row keeps the last PEOPLE of
	-- them, which is how they find their way back to it.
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

-- Saves the row's current order. Docked windows take their new places. A window not docked now keeps its place.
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

-- A whisper window's name can be secret. It reads as "Chat" then.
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
	if slot.guest then
		slot.guest.Put(strip, x)
	else
		slot.tabs:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, y)
	end
end

-- A tab pulled off the row sits `rise` over it (negative is under). It's reparented out of the view that would
-- clip it.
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

local function Sunk(slot)
	if S.sinking == slot then S.sinking = nil end
	slot.sink = nil
	Risen(slot, 0)
end

local function Lifted(slot, lifted)
	if (slot.lifted == true) == lifted then return end
	slot.lifted = lifted
	slot.tabs:SetFrameLevel(S.At(lifted and K.LIFTED or K.STRIP + 1))
	-- A dressed tab already has a background.
	if S.worn then return end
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

-- The row's scale is cached, because this runs every frame a tab is carried.
local function CursorX()
	local x = GetCursorPosition()
	return x / (S.scale or row:GetEffectiveScale())
end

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

-- A press that reached the tab with no button over it. That happens when combat began before the button was laid,
-- or the chat moved in combat. It acts as a click, and the button is laid if it can be.
local function Pressed(slot)
	if S.syncing then return end
	slot.open = nil
	if slot.frame then R.Clicked(slot.frame, "LeftButton") end
	R.Paint()
	R.Check()
end

-- Opens the chat's menu for a window (Window.lua) at our clicked tab (`at`), else at the window's game tab.
function K.Menu(frame, at)
	local W = ns.Window
	if W and W.TabMenu then W.TabMenu(TabOf(frame), frame, at) end
end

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
	if ns.Dress then
		slot.tab:HookScript("OnEnter", function() ns.Dress.Hover(slot) end)
		slot.tab:HookScript("OnLeave", function() ns.Dress.Hover(nil) end)
	end
	-- Only reached with no button over the tab.
	slot.tab:HookScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Asked(slot) end
	end)
	slots[#slots + 1] = slot
	if S.worn then ns.Dress.Slot(slot, S.worn) end
	return slot
end

-- Puts the look's chat dress on the row, or takes it off. The tabs then start where that client starts them, and the
-- view begins earlier by as much as a tab's art reaches past its tab.
function S.Dress()
	local D = ns.Dress
	local worn = D and D.Worn() or nil
	if worn or S.worn then
		if D then D.Hover(nil) end
		for _, slot in ipairs(slots) do
			if worn then
				Flash(slot, false)
				if slot.plate then
					slot.plate:Hide()
					slot.wash:Hide()
				end
			end
			D.Slot(slot, worn)
			slot.ink, slot.open = nil, nil
		end
	end
	if S.worn == worn then return end
	S.worn = worn
	local out, start = worn and worn.tab.out or 0, worn and worn.tab.start or 0
	lane.gap = worn and worn.tab.gap or K.GAP
	spec.stand(row, start)
	view:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", -out, 0)
	strip:SetPoint("TOPLEFT", child, "TOPLEFT", out, 0)
	-- That client's header has no background, so a shaded end shows only its glint.
	for _, shade in ipairs(S.shades) do shade.fill:SetAlpha(worn and 0 or 1) end
end

-- Runs when the game fades a window's tab. The row's tabs fade with the open window's.
function R.Fade(frame)
	if on and S.worn and spec.selected() == frame then ns.Dress.Fade(S.own, TabOf(frame)) end
end

-- Only changes are applied, because this runs on every game recolor.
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
		if S.worn then
			-- The client's colors. `ink` still says there's news.
			slot.ink = ink
			ns.Dress.Ink(slot, tab)
		elseif slot.ink ~= ink then
			slot.ink = ink
			if ink == 1 then
				-- Gold at rest. Under the mouse it moves part way to plain ink, like any tab.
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
		if S.worn then ns.Dress.Set(slot, open, alerting and not open) else Flash(slot, alerting and not open) end
	end
	if S.worn then ns.Dress.Fade(S.own, selected and TabOf(selected)) end
	S.syncing = false
	if S.News then S.News() end
end

-- Frees a window's tab for reuse. It goes back on the row's line, or it would sit off the row for the next window.
local function Release(frame, slot)
	N.Free(frame)
	slotOf[frame] = nil
	slot.frame, slot.open, slot.ink, slot.name = nil, nil, nil, nil
	Flash(slot, false)
	if S.worn then ns.Dress.Set(slot, false, false) end
	Lifted(slot, false)
	Sunk(slot)
	slot.tabs:Hide()
	if lane.carried == slot then
		R.Unlift()
		lane:Cancel(true)
	end
end

-- Lays the row's tabs out by its windows and their names. It runs on every game dock pass, so it only works when
-- they changed. `force` skips that check.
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
				slot.label = slot.label or {}
				slot.label[1] = name
				slot.tabs:SetLabels(slot.label)
				slot.open = nil
				if S.worn then ns.Dress.Fit(slot, TabOf(frame)) end
			end
			slot.w = slot.tabs:GetWidth()
		end
		slot.new = new
		landed = landed or frame == S.incoming
		order[i] = slot
	end
	Listed()
	S.syncing = false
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

-- The row's windows in order, or the game's list while the row is hidden.
function R.Frames()
	if on and S.filled then return frames end
	return spec.list()
end

function R.Has(frame)
	return on and (spec.has(frame) and true or false)
end

-- The dock shows the window itself. A row that shows its windows itself gets `spec.clicked`.
function R.Clicked(frame, button)
	if on and spec.clicked then spec.clicked(frame, button) end
end

function R.Unlift()
	if G.lifted ~= R then return end
	G.lifted, G.says = nil, nil
	G.letGo:UnregisterEvent("GLOBAL_MOUSE_UP")
	G.Hand()
end

-- Measures the row. S.left, S.foot: where its view starts on screen. S.wide: how much is visible, to its end or
-- short of the gear. S.long: from its start to its last tab's end, docked conversations too. S.far: the furthest it
-- scrolls. Returns false while it can't be measured.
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

-- Only changes are applied, because this runs at every glide step.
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
	S.News()
end

-- Turns a shaded end's glint gold (UI.PaintEdge) while a tab with new messages is scrolled out of sight there.
function S.News()
	local shades = S.shades
	if not (shades and S.left) then return end
	local before, after = false, false
	if S.before or S.after then
		local from, till = S.at, S.at + S.wide
		for _, slot in ipairs(S.own) do
			if slot.ink == 1 and not slot.open then
				if slot.x < from - 0.5 then before = true elseif slot.x + slot.w > till + 0.5 then after = true end
			end
		end
	end
	before, after = before and S.before == true, after and S.after == true
	if before == S.newsBefore and after == S.newsAfter then return end
	S.newsBefore, S.newsAfter = before, after
	S.Edges()
end

function S.Edges()
	local face = C.hudStrip
	for i, shade in ipairs(S.shades or NONE) do
		UI.PaintEdge(shade.fill, shade.glint, i == 1 and "LEFT" or "RIGHT", face[1], face[2], face[3],
			i == 1 and S.newsBefore or i == 2 and S.newsAfter)
	end
end

-- The visible part of a tab in screen x: left and right, or nil when too little shows.
local function SeenPart(slot)
	local l = S.left - S.at + slot.x
	local r = l + slot.w
	if l < S.left then l = S.left end
	if r > S.left + S.wide then r = S.left + S.wide end
	if r - l < K.LEAST then return nil end
	return l, r
end

-- A button over each visible tab clicks that window's game tab. Out of combat they're laid where the tabs sit. In
-- combat they can't move, so each one still on its tab stays and the rest are covered until combat ends.
-- Nothing moves while anything is carried, because the button under the mouse owns the drag.
local function Cover()
	if lane.carried or G.float or not row then return end
	local up = on and S.left ~= nil and row:IsVisible()
	local scale = row:GetEffectiveScale() / UIParent:GetEffectiveScale()
	-- In gamepad mode the game's tabs take the mouse. They aren't protected, so they're placed in combat too.
	for _, slot in ipairs(S.own) do
		local frame = slot.frame
		if frame and N.Takes(frame) then
			local l, r
			if up then l, r = SeenPart(slot) end
			if l then N.Seat(slot, R, row, l - S.left, r - l) else N.Free(frame, true) end
		elseif frame then
			N.Free(frame)
		end
	end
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
	for _, slot in ipairs(up and S.own or NONE) do
		local l, r = SeenPart(slot)
		if l and not N.Takes(slot.frame) then
			n = n + 1
			local b = Over(n, overs)
			Clicks(b, slot.frame)
			Banded(b, slot.frame, K.OVER)
			b.slot, b.owner = slot, R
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

-- For the chat's grip (Look.lua): what sits highest over the header.
function R.Above()
	if not on then return nil end
	return overs[1] or row
end

local function Lay()
	if S.at ~= S.drawn then
		S.drawn = S.at
		view:SetHorizontalScroll(S.at)
		if ns.Window and ns.Window.Wake then ns.Window.Wake() end
	end
	Shades()
	Cover()
end

local function Creep(elapsed)
	if not S.left or S.far <= 0 then return end
	local into = CursorX() - S.left
	local way = (into < K.FADE and S.at > 0 and -1) or (into > S.wide - K.FADE and S.at < S.far and 1) or 0
	if way ~= 0 then
		S.at = max(0, min(S.at + way * K.CREEP * elapsed, S.far))
		S.to, S.away = S.at, true
	end
end

local function Ordered()
	Listed()
	Keep()
end

-- How far the mouse is off the row's band, past SLOP. Positive above, negative below, 0 on it.
local function Off()
	if not S.foot then return 0 end
	local _, y = GetCursorPosition()
	y = y / row:GetEffectiveScale()
	local over, under = y - (S.foot + K.tall), S.foot - y
	if over > K.SLOP then return over - K.SLOP end
	if under > K.SLOP then return K.SLOP - under end
	return 0
end

-- Whether the mouse is on or near the row, where a carried window is shown its room. Uses the last measure,
-- because it runs on every mouse move.
local function OnRow(x, y)
	local scale = S.scale
	if not (S.left and scale) then return false end
	x, y = x / scale, y / scale
	return x >= S.left and x <= S.right and y >= S.foot - K.NEAR and y <= S.foot + K.tall + K.NEAR
end

local Leaves = spec.leaves

local function TearOff(slot)
	local frame = slot.frame
	local tab = TabOf(frame)
	if not (tab and S.left and S.gripX) or InCombatLockdown() then return false end
	-- The header comes out with the grip spot (S.gripX, S.gripY from R.LiftTab) still under the mouse. StartMoving
	-- holds it there.
	local ui = UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	x, y = x / ui - S.gripX, y / ui - S.gripY
	-- The tab is dropped and the window held before the game is asked anything.
	R.Unlift()
	lane:Cancel(true)
	Hold(frame)
	local ok, went = pcall(spec.out, frame, tab, x, y)
	if not ok then geterrorhandler()(went) end
	if spec.has(frame) then
		-- It never left the row, so its tab goes home. If `spec.out` returned true, the row came with it and is already
		-- under the mouse, so the tab snaps on.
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
	-- Freed now, because the row may not refill before that tab is needed. A row of two goes away as one leaves.
	if slotOf[frame] == slot then Release(frame, slot) end
	Taken(frame, tab)
	return true
end

-- The game began to drag this row's tab (N.Taken), and the row isn't the dock's. Takes the window out as TearOff does.
function R.Pulled(frame, tab)
	local x, ui = tab:GetLeft(), UIParent:GetEffectiveScale()
	if not (x and S.foot) or issecretvalue(x) then return end
	frame:StopMovingOrSizing()
	local ok, err = pcall(spec.out, frame, tab, x * tab:GetEffectiveScale() / ui,
		(S.foot - (ns.Look.STRIP_FOOT - UI.LINE)) * S.scale / ui)
	if not ok then geterrorhandler()(err) end
	if slotOf[frame] and not spec.has(frame) then Release(frame, slotOf[frame]) end
end

local function Untold()
	local slot = S.told
	if not slot then return end
	S.told = nil
	Shy.Hover.Hide(slot.tab, true)
end

-- A carried tab rises with the mouse as it leaves the row. Past PULL its window comes away. The first window's tab
-- only gives a little and says why. Off the row the tab closes on the mouse, so the window comes out with no jump.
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

function R.Holds(frame)
	return on and slotOf[frame] ~= nil
end

function R.LiftTab(frame)
	local slot = on and slotOf[frame]
	if not slot or lane.carried then return false end
	if not Measure() then return false end
	-- Held by where the mouse went down, not where the drag started.
	local px, y = G.Pressed()
	local grab = max(0, min(px / S.scale - (S.left - S.at + slot.x), slot.w))
	if S.sinking then Sunk(S.sinking) end
	if not lane:Lift(slot, grab) then return false end
	-- The grip spot for the window to come out by: the mouse's offset from the tab's left and from where the header's
	-- foot would sit (UIParent units). Also the mouse's height on the row.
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

-- A carried window lands by the carry watch (Held), not here.
function R.DropTab()
	local slot = lane.carried
	-- Held only by its word with nothing carried, so just stop listening for the mouse.
	if not slot then R.Unlift() end
	if G.float or not slot then return end
	R.Unlift()
	Untold()
	if (slot.rise or 0) ~= 0 then S.sinking, slot.sink = slot, slot.rise end
	lane:Drop()
	Ordered()
	if ns.Window and ns.Window.Wake then ns.Window.Wake() end
end

function R.Place(frame)
	local slot = on and slotOf[frame] or nil
	if not slot then return nil end
	return lane:Place(slot)
end

-- Moves a window's tab one place (`way`: -1 toward the start, 1 toward the end), from its menu.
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
	S.open = nil   -- so the moved tab is brought into view
	R.Settle(true)
	return true
end

-- A game window carried over the header by the game's tab. Its room opens where it would land. `x` is the mouse, if
-- the caller knows.
function R.Aim(frame, x)
	if not on or lane.carried or not frame or slotOf[frame] then return end
	local slot = guestSlot[frame]
	if slot and slot.listed then return end
	if not S.incoming then
		if not Measure() then return end
		if frame.guest then
			S.incoming, S.room = frame, frame.wide > 0 and frame.wide or 2 * K.STEP
		else
			local tab = TabOf(frame)
			local name = tab and tab:GetFontString()
			local wide = name and name:GetStringWidth()
			if not wide or issecretvalue(wide) then wide = 2 * K.STEP end
			S.incoming, S.room = frame, wide + G.Sides(tab)
		end
	end
	S.aimedAt = GetTime()
	lane:Aim(S.room, (x and S.scale and x / S.scale or CursorX()) - S.left + S.at)
end

-- The room closes. If dropped there, the window docks next and takes that place (Fill).
function R.Unaim()
	if not S.incoming then return end
	S.aim = lane:Unaim()
	S.incoming, S.room = nil, nil
end

function R.Step(elapsed)
	if not on then return false end
	local moving = false
	if lane.carried then
		Creep(elapsed)
		Pull(lane.carried)
	end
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
		-- The game shows a window it carries its place every frame over the header, so silence means it left. A window
		-- the row carries says when it leaves (Held), and so does a guest.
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

-- Moves everything to its target at once. Combat is about to start, and the buttons can't be placed after that. The
-- combat watch has already dropped a carried window.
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

local function Go(to, glide)
	to = max(0, min(to, S.far))
	-- In combat it stays put, unless the row got shorter.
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

-- Returns where the row must scroll for a stretch to be fully visible, clear of the end shades. Its start wins if
-- it's wider than the view.
local function Reveal(from, till, to)
	local lead = max(0, min(K.FADE, from))
	local trail = max(0, min(K.FADE, S.long - till))
	if till + trail > to + S.wide then to = till + trail - S.wide end
	if from - lead < to then to = from - lead end
	return to
end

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

-- Clamps the row and keeps its open tab in view, unless the wheel moved it away. A newly opened tab is glided to.
-- Anything else is at once.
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

function R.Picked()
	if not on then return end
	local back = S.away == true
	S.away = false
	R.Paint()
	R.Settle(back)
end

-- The toolbar's gear came or went over the row's end. Nothing is brought into view. Only a row left past its end
-- glides back.
function R.Seen()
	if not (on and Measure()) then
		Shades()
		return
	end
	Go(S.to, true)
end

-- One wheel notch glides the row a step. It stays there until a tab is opened. Returns false when it didn't move.
function R.Scroll(delta)
	if not on or lane.carried or InCombatLockdown() or not Measure() then return false end
	local to = max(0, min(S.to - delta * K.STEP, S.far))
	if abs(to - S.to) < 0.5 then return false end
	S.away = true
	Go(to, true)
	return true
end

-- Whether a window's whole tab is visible in the row. Nil while the row isn't laid out.
function R.InView(frame)
	local slot = on and slotOf[frame]
	if not (slot and S.left) then return nil end
	return slot.to >= S.to - 0.5 and slot.to + slot.w <= S.to + S.wide + 0.5
end

-- Returns the screen x where the row's tabs reach, however it's scrolled, or nil. The toolbar folds to its gear
-- there.
function R.Right()
	if not (on and S.left) then return nil end
	return S.left - S.at + S.long
end

function R.Check()
	if not (on and row) then return end
	local left, right, foot = row:GetLeft(), row:GetRight(), row:GetBottom()
	if issecretvalue(left) or issecretvalue(right) or issecretvalue(foot) then return end
	if left == S.left and right == S.right and foot == S.foot and row:GetEffectiveScale() == S.scale and not S.owed then return end
	R.Settle()
end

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
	-- The chat's panel already draws this line. Ours is hidden on top of it, only to place the open tab's mark.
	strip = CreateFrame("Frame", nil, child)
	strip:SetFrameLevel(K.STRIP)
	strip:SetPoint("TOPLEFT", child, "TOPLEFT")
	strip:SetSize(1, K.tall)
	strip.shyStripColor = C.hudStrip
	strip.shyLine = UI.HeadLine(strip)
	strip.shyLine:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, -UI.HEAD_STRIP)
	strip.shyLine:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, -UI.HEAD_STRIP)
	UI.LineAlpha(strip.shyLine, 0)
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
	S.letGo = G.letGo   -- for R.State
	if ns.Order then ns.Order.Keep(row, spec.selected, K.ROW, nil, S.Levels) end
	if spec.made then spec.made(row) end
end

-- Combat began or ended, or the UI scale changed. The buttons are laid while they can be.
function R.Fight(event)
	if not on then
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

-- For a carried window from any row: measure, near, whether it lands here (its room was shown here), land, forget.
function R.Measured() return on and Measure() end
-- In gamepad mode only the game docks a window, so the dock's row takes only one the game carries, in the area where
-- FCF_StopDragging docks it.
function R.Near(x, y)
	if spec.dock and UI.PadOn() then
		return on and G.theirs == true and GeneralDockManager:IsMouseOver(10, -10, 0, 10)
	end
	return on and OnRow(x, y)
end
function R.Takes(frame, x, y) return on and S.incoming == frame and Measure() and OnRow(x, y) end
-- `after`: it came with that window and sits after it. The first goes where the room was shown (Fill).
function R.Take(frame, after)
	-- The game always docks it last. The row then moves its tab to the right place.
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
-- Returns where the room was and closes it, for a landing that doesn't go through Take.
function R.Room()
	if not S.incoming then return nil end
	R.Unaim()
	local at = S.aim
	S.aim = nil
	return at
end
-- Returns the shown room: the strip, the x along it and the width. Nil with none shown.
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
function R.Window() return on and spec.selected() or nil end
R.Cover = Cover

-- Leaves no tab half faded in. `now` shows every tab fully at once. Otherwise the row's step does it, or it's at
-- once when the row is hidden and runs no step.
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
		if spec.dock then Land(true) end
		Untold()
		if lane.carried then
			R.Unlift()
			Sunk(lane.carried)
			lane:Cancel(true)
		end
		if S.sinking then Sunk(S.sinking) end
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
	S.Dress()
	for _, slot in ipairs(slots) do slot.tabs:Restand() end
	S.Edges()
	R.Fill(true)
	if not was and spec.rowed then spec.rowed() end
	R.Settle()
end

-- Theme changed: repaint shades and tab inks; only re-stand tabs and re-fill when the look or font changed.
function R.OnTheme(layoutChanged)
	if not on then return end
	S.Edges()
	if layoutChanged then
		S.Dress()
		for _, slot in ipairs(slots) do slot.tabs:Restand() end
		R.Fill(true)
		R.Settle()
	else
		for _, slot in ipairs(S.own) do slot.ink = nil end
		R.Paint()
	end
end

-- For the tests: the row frame, view, ordered tabs, buttons, state, lane and floats.
function R.State() return row, view, order, overs, S, lane, floats end

-- For docked conversations: the frame their strip sits in and the strip it follows. Nil with the row away.
function R.After()
	if not (on and strip) then return nil end
	return child, strip
end

rows[#rows + 1] = R
return R
end

-- An undocked window's tab gets a click button too. A drag on it carries the window (Lift). It's laid when
-- something moves the tab, never by a timer, and only out of combat.
local F = { n = 0, fight = false }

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
	-- The first window never leaves the dock.
	if frame ~= DEFAULT_CHAT_FRAME then hooksecurefunc(frame, "SetPoint", Soon) end
	local tab = TabOf(frame)
	if tab then
		tab:HookScript("OnShow", Soon)
		tab:HookScript("OnHide", Soon)
		tab:HookScript("OnSizeChanged", Soon)
		hooksecurefunc(tab, "SetAlpha", function()
			for _, r in ipairs(rows) do r.Fade(frame) end
		end)
	end
end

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
	-- The whole header drags the window, from the tab's start to the background's end. A tab fitted while the window's
	-- width was unreadable is only name-wide, so it's refitted here.
	local bg = frame.Background
	local right = bg and bg:GetRight()
	if right and not issecretvalue(right) then
		local reach = right * bg:GetEffectiveScale() / ui - l * scale
		if reach > w * scale + 0.5 then
			-- A dressed look's tab is as wide as its name.
			local D = ns.Dress
			if not F.fight and ns.Look.FitTab and not (D and D.Worn()) then ns.Look.FitTab(frame) end
			w = reach / scale
		end
	end
	-- In gamepad mode the game's tab takes the mouse itself. One the screen lock holds keeps our button, which refuses
	-- the drag.
	if N.Takes(frame) and not G.Stays(frame) then return N.Hold(frame, tab) end
	N.Free(frame)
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
	-- Over the game's tab in the window's band. `level` is kept for what sits above this (G.Top).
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
	-- Left alone while a window is carried, because the button under the mouse owns the drag.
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
-- For the toolbar on a window's header (Window.lua): the level above the highest click button there. A row's
-- buttons use our levels. An undocked window's use its tab's.
function G.Top(frame)
	if frame.isDocked or Rowed(frame) then return K.OVER + 1 end
	for _, b in ipairs(floats) do
		if b.frame == frame then return (b.level or 0) + 1 end
	end
	return K.OVER + 1
end

G.follow = Shy.Clocked("chat: the tabs of windows out of the dock", function()
	G.soon = false
	local held = G.float
	if held and not held:IsShown() then Land(true) end
	Floats()
	-- FCF_SetTabPosition moves a tab off its row's place, also a docked one (FloatingChatFrame_Update).
	ns.Row.Relaid()
end)

-- Lights where a carried window could go at x, y. A row it's over opens its room. Off every row, a lone window
-- under it lights (Shells.lua). The row it came from is skipped.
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
	G.aiming = near ~= nil or (Sh ~= nil and Sh.Aimed() ~= nil)
	G.Lit(frame, near)
end

function G.Wide(frame)
	local tab = TabOf(frame)
	local name = tab and tab:GetFontString()
	local wide = name and name:GetStringWidth()
	if not wide or issecretvalue(wide) then wide = 2 * K.STEP end
	return wide + G.Sides(tab)
end

-- Shows the carried window's tab shape where it would land (Drop.lua): in row `r`'s room, after a lone window's
-- name, or nowhere when the mouse is only over a window. Runs on every mouse move, so only changes are applied.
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
			-- Over a row it would join, the window hides. The row shows the tab to come.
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

-- Returns the row a window dropped at x, y lands on: the one that showed its room there. Every other forgets.
function G.Landing(frame, x, y, free)
	local to
	G.Lit(nil)
	for _, r in ipairs(rows) do
		if free and not to and r.Takes(frame, x, y) then to = r else r.Forget() end
	end
	return to
end

-- A window dropped near the layout's home for a second chat (Shy.Console.ChatHome) snaps there. Its middle must be
-- within G.HOME_REACH of the home. It takes the home's place and size.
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

-- Drops a carried window. On a row that showed its room it docks there (Fill). Elsewhere it stays put, or snaps to
-- the second chat's home (G.Home). The game's steps (FCF_StopDragging) run at the same moment.
-- `fight`: combat began under it, so it's put down where it is and the dock isn't touched.
-- It stops following the mouse first, whatever comes after.
Land = function(fight)
	local frame, theirs = G.float, G.theirs
	if not frame then return end
	-- Combat began while the game carries it. The game keeps carrying it, and N.Landed sorts it out when it lands.
	if theirs and fight then
		Unhold(frame, true)
		G.Landing(frame, 0, 0, false)
		if ns.Shells then ns.Shells.Aim(nil) end
		return
	end
	Unhold(frame)
	local tab = TabOf(frame)
	if tab then tab:UnlockHighlight() end
	local free = not fight and not InCombatLockdown()
	local x, y = GetCursorPosition()
	local docked = theirs and frame.isDocked ~= nil
	local to = G.Landing(frame, x, y, free and not docked)
	-- Windows grouped with it follow, after it in their order (Shells.lua). Dropped on a lone window, they group from
	-- then on.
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
	elseif docked then
		-- The game docked it. R.Fill put its tab where the room was.
	elseif free and onto and Sh.Join(frame, onto) then
		for _, other in ipairs(with) do Sh.Join(other, frame, nil, true) end
	elseif free then
		if not (ns.Piece and ns.Piece.Docked(frame)) then G.Home(frame) end
		FCF_SetTabPosition(frame, 0)
		-- It writes frame.buttonSide, which the game reads when it docks the window. In gamepad mode that would taint
		-- the dock. The game calls it itself as it carries a window.
		if not UI.PadOn() then FCF_UpdateButtonSide(frame) end
	end
	if not docked then FCF_SavePositionAndDimensions(frame) end
	if free and Sh then Sh.Settled(frame) end
	-- Everything settles before this returns: rows measured, buttons laid, levels set (Order.lua). Nothing waits for
	-- a later frame.
	G.Rest(true)
	if ns.Order then
		ns.Order.Press(frame)
		ns.Order.Settle()
	end
	if ns.Window and ns.Window.Wake then ns.Window.Wake() end
end

-- Settles every row now: measured, buttons laid, no tab half faded (`now`: R.Whole). Called after anything
-- regroups windows. A tab or window in hand is left alone.
function G.Rest(now)
	for _, r in ipairs(rows) do
		r.Check()
		r.Whole(now)
		r.Cover()
	end
	Floats()
end

-- A carried window's watch, every frame while carried. Only releasing the button or combat drops it. Its room on a
-- row is checked only when the mouse moved.
local function Held()
	local frame = G.float
	if not frame then return false end
	if not IsMouseButtonDown("LeftButton") then
		-- The game lands what it carries (N.Landed), from its tab's OnUpdate this frame or the next. If that never
		-- comes, because the tab was hidden, it's put down here.
		-- ShyCore also drops the HUD piece this frame or the next, and it has to be docked before Land looks.
		G.late = (G.late or 0) + 1
		if (G.theirs or (G.byCore and ns.Piece.Dragging(frame))) and G.late < 3 then return true end
		Land()
		return false
	end
	-- Escape ended ShyCore's drag and put the window back. The button is still down.
	if G.byCore and not ns.Piece.Dragging(frame) then
		Land(true)
		if ns.Shells then ns.Shells.Settled(frame) end
		return false
	end
	local x, y = Shy.Hover.Cursor()
	if x == G.heldX and y == G.heldY then return true end
	G.heldX, G.heldY = x, y
	G.Keep(frame, x, y)
	G.Aimed(frame, x, y)
	return true
end

-- Held before the game is asked anything, so a later error can't leave it stuck to the mouse.
Hold = function(frame)
	G.float, G.heldX, G.heldY = frame, nil, nil
	G.byCore, G.aiming = nil, false
	-- N.Taken counts from 0 too, but only in gamepad mode.
	G.late = 0
	G.carry:Wake()
	G.Hand()
	-- Its background is left out of the overlap checks while it's carried, so nothing is measured as it moves.
	if ns.Order and ns.Order.Carry then ns.Order.Carry(frame) end
end

-- `moving`: the game still carries it.
Unhold = function(frame, moving)
	local core = G.byCore
	G.float, G.theirs, G.byCore, G.aiming = nil, nil, nil, false
	G.carry:Rest()
	if not (moving or core) then frame:StopMovingOrSizing() end
	G.Hand()
	if ns.Order and ns.Order.Carry then ns.Order.Carry(nil) end
end

Taken = function(frame, tab)
	for _, r in ipairs(rows) do r.Measured() end
	tab:LockHighlight()
	if ns.Order then ns.Order.Press(frame) end
end

local function Carry(frame)
	local tab = TabOf(frame)
	if not tab then return false end
	-- Held by the spot the mouse went down on, so it catches up with the mouse at once.
	local x, y = G.Pressed()
	G.Grip(frame, x, y)
	Hold(frame)
	G.Start(frame, x, y)
	G.Keep(frame, GetCursorPosition())
	Taken(frame, tab)
	return true
end

-- Nothing is picked up in combat, because the click buttons couldn't follow. Prints why. The screen lock holds only
-- the chat itself (Look.Locked, the dock's `leaves`).
local function May()
	if InCombatLockdown() then
		ns.T:Print(K.fight)
		return false
	end
	return true
end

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

-- Whether the screen lock holds an undocked window where it is (Shells.lua). It can't be picked up by its tab, nor
-- a shell by its header. A held shell's tab still comes off its row (R.LiftTab).
function G.Stays(frame)
	local Sh = ns.Shells
	return Sh ~= nil and Sh.Held(frame)
end

-- Picks up a whole undocked window: a shell dragged by its header where no tab sits. Its grouped windows follow.
local function Whole(frame)
	if not G.on or not frame or G.lifted or G.float or frame.isDocked or frame == DEFAULT_CHAT_FRAME then return false end
	return May() and not G.Stays(frame) and Carry(frame)
end

Drop = function()
	if G.lifted then G.lifted.DropTab() end
end

Once = function()
	if G.letGo then return end
	-- A drag's end is never sent to a button hidden meanwhile, so any mouse release counts.
	G.letGo = CreateFrame("Frame")
	G.letGo:SetScript("OnEvent", Shy.Clocked("chat: a carried tab let go", Drop))
	-- The carried window's watch runs apart from the rows, and only while a window is carried.
	G.carry = Shy.Driver(G.letGo, "chat: a window carried", Held)
	hooksecurefunc("FCF_SetTabPosition", Soon)
	hooksecurefunc("FCF_SavePositionAndDimensions", Soon)
	hooksecurefunc("FCF_UnDockFrame", function(frame) N.out, N.outAt = frame, GetTime() end)
	hooksecurefunc("FCFTab_OnDragStop", N.Landed)
	-- Gamepad mode turned on or off: the other kind of tab takes the mouse.
	Shy:On("SHY_PAD_SCREEN", function()
		if not G.on then return end
		G.Rest(true)
		if ns.Order then ns.Order.Stir() end
	end)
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

-- The windows' ids in row order, saved per character. With none saved yet, setup's plan or else the game's order.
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

-- Takes a window out of the dock with its tab's left and foot at x, y (UIParent units). It follows the mouse from
-- there. These are the game's steps for a tab dragged out (its OnDragStart), at the same moment.
local function Out(frame, tab, x, y)
	-- Measured before undocking, so it's as big out of the dock as it was in it.
	local wide, tall = G.Seen(DEFAULT_CHAT_FRAME)
	FCF_UnDockFrame(frame)
	if frame.isDocked then return end
	if ns.Shells then ns.Shells.Pulled(frame) end
	FCF_SetLocked(frame, false)
	G.ByTab(frame, tab, x, y, wide, tall)
	G.Start(frame)
end

-- Returns a window's visible size in screen pixels: its background. Nil while it's secret.
function G.Seen(frame)
	local bg = frame.Background
	local wide, tall = bg and bg:GetWidth(), bg and bg:GetHeight()
	if not (wide and tall) or issecretvalue(wide) or issecretvalue(tall) then return nil end
	local s = frame:GetEffectiveScale()
	return wide * s, tall * s
end

-- Sizes a window once so its background shows that big. Out of the dock the game restores its last undocked size.
-- It also sits the combat log's background over its filter row, so the same window size would show taller.
function G.Fit(frame, wide, tall)
	local now, high = G.Seen(frame)
	local w, t = frame:GetWidth(), frame:GetHeight()
	if not (wide and now and w and t) or issecretvalue(w) or issecretvalue(t) then return end
	local s = frame:GetEffectiveScale()
	local dw, dt = (wide - now) / s, (tall - high) / s
	if math.abs(dw) < G.SAME and math.abs(dt) < G.SAME then return end
	frame:SetSize(w + dw, t + dt)
end

-- Places an undocked window with its tab's left and foot at x, y, sized to show `wide` by `tall` (nil keeps it).
function G.ByTab(frame, tab, x, y, wide, tall)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
	if wide then G.Fit(frame, wide, tall) end
	FCF_SetTabPosition(frame, 0)
	-- Held by that spot from here. The game sets a tab TAB_IN in from the background, its foot on the background's top.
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
	-- Any docked window can leave but the dock's first, which the game keeps. That one leaves with the dock itself,
	-- when the chat can split. The windows docked with it stay behind together (Shells.lua).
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
	-- A window that came with another leaves that other one open.
	take = function(frame, after) FCF_DockFrame(frame, nil, after == nil) end,
	parent = function() return GeneralDockManager end,
	stand = function(row, start)
		local bg, foot = DEFAULT_CHAT_FRAME.Background, ns.Look.STRIP_FOOT - UI.LINE
		row:SetPoint("BOTTOMLEFT", bg, "TOPLEFT", start or 0, foot)
		row:SetPoint("BOTTOMRIGHT", bg, "TOPRIGHT", 0, foot)
	end,
	-- Stays visible with the chat while the HUD is faded. The header where no tab sits drags the chat.
	made = function(row)
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then immersion.Watch("chat", row) end
		ns.Look.Handle(row)
	end,
	seenTo = function()
		local primary = GeneralDockManager.primary or DEFAULT_CHAT_FRAME
		return primary and ns.Window and ns.Window.RowEnd and ns.Window.RowEnd(primary)
	end,
})
ns.Row = R
R.TabLevel = N.Level
-- The game laid its tabs out (FCFDock_UpdateTabs). In gamepad mode they go back over ours.
function R.Relaid()
	if not (G.on and UI.PadOn()) then return end
	for _, r in ipairs(rows) do r.Cover() end
end
R.Lift, R.Drop, R.Floats, R.New, R.Rowed, R.ByTab, R.Carry = Lift, Drop, Floats, New, Rowed, G.ByTab, Whole
R.Top = G.Top
R.Rest = G.Rest
-- The gear came or went over a row's end: the dock's row, or the one `frame` sits in.
function R.SeenBy(frame)
	if not frame then return R.Seen() end
	local r = Rowed(frame)
	if r then r.Seen() end
end
-- Theme changed across every row (docked and undocked).
function R.ThemeAll(layoutChanged)
	for _, r in ipairs(rows) do r.OnTheme(layoutChanged) end
end
R.Aimed, R.Landing, R.Press, R.Id, R.FrameOf = G.Aimed, G.Landing, G.Press, G.Id, G.Frame
R.Start = G.Start
function R.InHand() return G.lifted ~= nil or G.float ~= nil end
-- Whether this window is being dragged by its tab or header.
function R.Carries(frame) return frame ~= nil and G.float == frame end
-- Whether the dragged window is over a row or header it could join.
function R.Aiming() return G.aiming == true end

-- Sets and saves the dock row's order by window id. Setup sends its planned row this way.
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
