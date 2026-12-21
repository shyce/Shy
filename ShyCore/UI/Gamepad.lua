-- Shy.UI and the game's gamepad mode: frames of ours handed to the game's own navigation (UI.PadShow and
-- the rest), what it passes over (UI.PadSkip), and the windows' gamepad (PAD.Window).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI = Shy.UI

-- The game's own gamepad navigation on frames of ours, in its gamepad mode: its arrow on the control the pad is on,
-- that control lit (its OnEnter runs, as under the mouse), A pressing it, B the frame's SmartNavigationCloseHandler,
-- the triggers from window to window. The game lets an addon hand it a frame out of a fight: its frame manager's
-- FrameShown, FrameHidden and popup calls, and the navigation's ignore marks, run as the game's own however they are
-- called. But what they read directly of a frame of ours runs as ours: so none of the manager's flags is ever set on
-- one (skipGamepadAutoFocus, dismissOnUnfocus, useCustomNavigation and the rest). Set, the manager changed its
-- binding sets as ours, and the game refused its own keys after (SetPreferredGamepadInteractTarget, the action bars'
-- presses). What the navigation asks of a frame through a protected call (SmartNavigationCloseHandler, CloseButton,
-- OnSmartNavClick) is ours to set. Nothing else of it is called or written from here. A frame that goes in a fight is
-- let go of once the fight is over.
--   UI.PadOn()                     the game is in gamepad mode
--   UI.PadShow(frame, popup, first)  frame came up: the pad goes to it (a popup hands it back to the frame before
--                                  it), onto `first` (a control on it) where given
--   UI.PadFirst(frame, first)      where the pad starts on frame: a control, or function(frame) -> one; nil: the
--                                  first in reading order (UI.PadStart). Told again as the frame's content changes
--                                  (a conversation's next page), the pad goes there now. UI.PadFirstOf(frame): where
--                                  that is now
--   UI.PadAim(frame, to)           the navigation's panel `frame` (ours, or a game window one of ours stands in)
--                                  aimed at `to` (or function() -> one) once it stands
--   UI.PadStart(frame)             the first control on frame: one a shown part of it names (UI.PadFirst on a page
--                                  in a window), else in reading order the topmost, then the leftmost, of what the
--                                  navigation stops on (a window's body only: its title bar's ×, full screen and
--                                  fold are reached by moving up, never started on)
--   UI.PadHide(frame)              frame went
--   UI.PadLetGo(frame)             frame is about to be hidden by our own code: the navigation lets go of it (and of
--                                  anything of ours handed over inside it) first
--   UI.PadCard(card, first, close) a card that asks something as it comes up (Recommended settings): the
--                                  navigation has it while it is up, the pad on `first` (a control, or
--                                  function() -> one), B runs close(). The footer shows its keys
--   UI.PadFocus(frame)             a frame of the game's given the gamepad (a chat window, a menu over it closed)
--   UI.PadSkip(frame, skip, all)   the pad passes over frame (a heading, a rule, a row whose parts are its stops);
--                                  `all`: and over everything on it
--   UI.PadAt()                     the control the pad is on, or nil
--   UI.PadNavPress()               the pad is on a control whose A is the navigation's own press (a menu's row), not
--                                  the player's: what only a click or key may do (a search) waits for one
--   UI.PadEdge(fn)                 fn(direction) as the pad is pushed past the last stop that way ("LEFT", "UP", ...);
--                                  true: it did something with the push (a list scrolled). Pushes no one took go on
--                                  into the window docked on that side (PAD.Cross, below)
--   UI.PadGo(frame, to)            the pad to a window of ours now: focused, on `to` (a control, or function() -> one;
--                                  nil: where it starts). The next frame, so a window that opened with it can't take it
--   UI.PadStop(frame)              the pad stops on frame, though a press does nothing there (a row with a hover)
--   UI.PadPiece(frame, opts)       a HUD piece View walks to from the world, one after another (below)
--   UI.PadShortcut(key, ours, theirs)  the gamepad's HUD shortcut ("QUESTS", "BUFFS") reaches ours in place of the
--                                  game's out-of-sight frames (below, "The gamepad's shortcuts to the HUD")
--   UI.PadBind(window, name, pickup, ...)  an action put on the gamepad bars at the button you press next (below)
--   UI.WindowIn(box, frame)        a window of ours that dresses a game window, standing in it (below)
--   UI.WindowOut(box)              on its own again
--   UI.PadInstead(theirs, ours)    a window of ours in place of a game window with gamepad controls of its own (below)
--   UI.PadStorage(page, layer, button)  the slot a gamepad bar's button keeps its action in (below)
--   UI.PadSpotOf(slot)             the page, layer and button of such a slot
--   UI.PadStanceStorage(offset, button), UI.PadStanceOf(slot)   the same for a stance's bar
local PAD ={ shown = {}, owed = {}, skip = setmetatable({}, { __mode = "k" }), all = setmetatable({}, { __mode = "k" }),
	first = setmetatable({}, { __mode = "k" }), edges = {}, ROW = 6, NONE = {} }   -- ROW: tops this close are one line
function UI.PadOn()
	return GamepadMode ~= nil and GamepadMode.FrameControlsManager ~= nil and InputUtil ~= nil
		and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() == true
end
-- (The game's own word on a stop: a button, a field, or a frame that takes a press, SmartNavigation_CanFocusFrame.)
function PAD.Stop(f)
	if not (f:IsObjectType("Button") or f:IsObjectType("EditBox") or f:GetScript("OnMouseUp") or f:GetScript("OnMouseDown")) then
		return false
	end
	local w, h = f:GetSize()
	return w > 4 and h > 4 and f:GetTop() ~= nil
end
function PAD.Stops(frame, list)
	for _, each in ipairs({ frame:GetChildren() }) do
		if each:IsShown() and not PAD.all[each] then
			if not PAD.skip[each] and PAD.Stop(each) then list[#list + 1] = each end
			PAD.Stops(each, list)
		end
	end
	return list
end
-- (Whether f stands in `head`: a title bar's ×, full screen and fold are reached by moving up, never started on.)
function PAD.InHead(f, head, frame)
	while f and f ~= frame do
		if f == head then return true end
		f = f:GetParent()
	end
	return false
end
-- A part of the frame (a page in a window) that names its own first control (UI.PadFirst on that part), shown.
function PAD.Named(frame)
	for _, each in ipairs({ frame:GetChildren() }) do
		local shown = each:IsShown()   -- (secret on the game's aura buttons)
		if not issecretvalue(shown) and shown then
			local first = PAD.first[each]
			if type(first) == "function" then first = first(each) end
			if first and first:IsVisible() then return first end
			first = PAD.Named(each)
			if first then return first end
		end
	end
end
function UI.PadStart(frame)
	local named = PAD.Named(frame)
	if named then return named end
	local head = rawget(frame, "head")
	if type(head) ~= "table" then head = nil end
	local best, top, left, any
	for _, each in ipairs(PAD.Stops(frame.shyBody or frame, {})) do
		any = any or each
		if not (head and PAD.InHead(each, head, frame)) then
			local t, l = each:GetTop(), each:GetLeft()
			if not best or t > top + PAD.ROW or (math.abs(t - top) <= PAD.ROW and l < left) then best, top, left = each, t, l end
		end
	end
	return best or any
end
function PAD.First(frame)
	local first = PAD.first[frame]
	if type(first) == "function" then first = first(frame) end
	return first or UI.PadStart(frame)
end
-- The navigation onto `first`, once the frame's content stands (the frame laid as it came up: the next frame).
function PAD.Target(frame, first)
	UI.PadAim(frame, function() return PAD.shown[frame] and (first or PAD.First(frame)) or nil end)
end
-- The navigation's panel `frame` (ours, or the game's window one of ours stands in: a trainer's, a flight master's)
-- aimed at `to`, a control in it, or function() -> one, once it stands: the next frame. In gamepad mode only.
function UI.PadAim(frame, to)
	if not UI.PadOn() then return end
	C_Timer.After(0, function()
		if InCombatLockdown() or not (SmartNavigation and SmartNavigation.SetTargetButtonForFrame) then return end
		if type(to) == "function" then to = to() end
		if to and to:IsVisible() then
			SmartNavigation:SetTargetButtonForFrame(frame, to)
			if UI.PadAt() == to and UI.PadFootNow then UI.PadFootNow() end
		end
	end)
end
function UI.PadFirst(frame, first)
	PAD.first[frame] = first
	if PAD.shown[frame] and UI.PadOn() then PAD.Target(frame) end
end
function UI.PadFirstOf(frame) return PAD.First(frame) end
-- The marks at a window's bottom middle, as the game's own windows have them (its jump hints): View's while you are
-- out in the world and this is the window View brings you back to; LT on the window before the one you're in, RT on
-- the one after. The game's manager asks for them (ShowFocusJumpHint and the rest, through a secure call): a window
-- of ours answers with our own glyph. A game window one of ours dresses (UI.WindowIn) keeps its own calls: ours shows
-- in its place, the game's faded under it.
PAD.HINTS = { FocusJumpHint = "PADBACK", LeftJumpHint = "PADLTRIGGER", RightJumpHint = "PADRTRIGGER" }
-- A hint's glyph, the footer's size on the screen whatever the window's scale; its middle this far under the foot
-- you see (a piece's housing: UI.PadPiece's opts.foot), the same on every window, clear of the words over it.
PAD.HINT, PAD.HINT_Y = 24, -4
PAD.hinted = setmetatable({}, { __mode = "k" })   -- frame -> { [hint] = its glyph }
function PAD.Foot(frame)
	local opts = PAD.reach[frame]
	local foot = opts and opts.foot
	if type(foot) == "function" then foot = foot(frame) end
	return foot and foot:IsVisible() and foot or frame
end
function PAD.Hint(frame, hint, show)
	local hints = PAD.hinted[frame]
	local g = hints[hint]
	if show and not g and UI.PadGlyph then
		g = UI.PadGlyph(frame, PAD.HINT)
		g:SetFrameStrata("HIGH")
		hints[hint] = g
	end
	if not g then return end
	if show then
		local scale = frame:GetEffectiveScale()
		g:SetScale(scale > 0 and UIParent:GetEffectiveScale() / scale or 1)
		g:Set(PAD.HINTS[hint])
		g:ClearAllPoints()
		g:SetPoint("CENTER", PAD.Foot(frame), "BOTTOM", 0, PAD.HINT_Y)
	end
	g:SetShown(show and true or false)
end
function PAD.Hinted(frame)
	if PAD.hinted[frame] then return end
	PAD.hinted[frame] = {}
	for hint in pairs(PAD.HINTS) do
		frame["Show" .. hint] = function() PAD.Hint(frame, hint, true) end
		frame["Hide" .. hint] = function() PAD.Hint(frame, hint, false) end
	end
end
-- (A game window: its calls heard after it runs them, ours shown on our window over it and its own faded.)
PAD.mirrored = setmetatable({}, { __mode = "k" })
function PAD.Mirror(theirs, ours)
	-- (Only a window that holds the calls itself, as the game's focus mixin gives them: the post-hooks wrap what is there
	-- and add no field to the game's window.)
	if PAD.mirrored[theirs] then return end
	for hint in pairs(PAD.HINTS) do
		if type(rawget(theirs, "Show" .. hint)) ~= "function" or type(rawget(theirs, "Hide" .. hint)) ~= "function" then return end
	end
	PAD.mirrored[theirs] = true
	PAD.hinted[ours] = PAD.hinted[ours] or {}
	local root = type(theirs.GetFocusFrameRoot) == "function" and theirs:GetFocusFrameRoot() or theirs
	for hint in pairs(PAD.HINTS) do
		hooksecurefunc(theirs, "Show" .. hint, function()
			local box = PAD.dressed[theirs]
			if not (box and box:IsVisible()) then return end
			local own = rawget(root, hint)
			if type(own) == "table" and own.SetAlpha then own:SetAlpha(0) end
			PAD.Hint(box, hint, true)
		end)
		hooksecurefunc(theirs, "Hide" .. hint, function()
			local box = PAD.dressed[theirs]
			if box and PAD.hinted[box] then PAD.Hint(box, hint, false) end
			local own = rawget(root, hint)
			if type(own) == "table" and own.SetAlpha then own:SetAlpha(1) end
		end)
	end
end

function UI.PadShow(frame, popup, first)
	if not UI.PadOn() or InCombatLockdown() then return false end
	PAD.Settle()
	PAD.Hinted(frame)   -- (a card or question too: View's mark is on it while it waits and you're in the world)
	local manager = GamepadMode.FrameControlsManager
	PAD.owed[frame] = nil
	PAD.shown[frame] = popup and "popup" or "frame"
	if popup then manager:HandlePopupShown(frame) else manager:FrameShown(frame) end
	PAD.Target(frame, first)
	PAD.Listen()
	if PAD.FootWake then PAD.FootWake() end   -- (the footer: UI\Footer.lua)
	C_Timer.After(0.5, function() PAD.Keep("up") end)
	return true
end
-- (For finding faults: the navigation as a frame of ours came up and went, the last few, kept in the saved
-- settings: UI.PadAudit.)
PAD.KEPT = 6
-- A line of its own among them, said by any part (UI.PadNote): what it tried in gamepad mode, and what came of it.
function UI.PadNote(text)
	if type(ShyCoreDB) ~= "table" or not UI.PadOn() then return end
	local kept = type(ShyCoreDB.padKept) == "table" and ShyCoreDB.padKept or {}
	ShyCoreDB.padKept = kept
	table.insert(kept, 1, date("%H:%M:%S") .. " " .. tostring(text))
	while #kept > PAD.KEPT * 2 do table.remove(kept) end
end
function PAD.Keep(why)
	if type(ShyCoreDB) ~= "table" or not UI.PadAudit then return end
	local kept = type(ShyCoreDB.padKept) == "table" and ShyCoreDB.padKept or {}
	ShyCoreDB.padKept = kept
	table.insert(kept, 1, date("%H:%M:%S") .. " " .. why .. "\n" .. UI.PadAudit())
	while #kept > PAD.KEPT do table.remove(kept) end
end
-- A frame of the game's given the gamepad (a chat window as a menu over it closed: the game's own menus do so):
-- its frame manager's FrameShown, run as the game's, which focuses a frame as it lists it. One listed already is
-- listed anew, so it is focused. Out of a fight, in gamepad mode, a frame in sight.
function UI.PadFocus(frame)
	if not (frame and UI.PadOn()) or InCombatLockdown() or not frame:IsVisible() then return false end
	local manager = GamepadMode.FrameControlsManager
	if manager.isUIFocused and rawget(manager, "focusedFrame") == frame then return true end
	for _, listed in ipairs(rawget(manager, "shownFrames") or PAD.NONE) do
		if listed == frame then
			PAD.Release(frame)
			break
		end
	end
	manager:FrameShown(frame)
	return true
end
function UI.PadCard(card, first, close)
	-- (Its × is B's, as a window's: the pad passes over it.)
	local x = card.head and card.head.close
	if type(x) == "table" and x.GetObjectType then UI.PadSkip(x, true) end
	card.SmartNavigationCloseHandler = function()
		if close and not InCombatLockdown() then close() end
		return true
	end
	card:HookScript("OnShow", function(self)
		UI.PadShow(self, true, type(first) == "function" and first() or first)
	end)
	card:HookScript("OnHide", function(self) UI.PadHideSoon(self) end)
	if card:IsShown() then UI.PadShow(card, true, type(first) == "function" and first() or first) end
end
-- The manager's FrameHidden (and a popup's HandlePopupHide) is a function the game wraps to keep taint away: called from a
-- tainted stack it ran as ours, and its teardown (the gamepad bars' interact target) was refused. securecallfunction calls it
-- clean of the stack we call it from.
local clean = securecallfunction or function(f, ...) return f(...) end
function PAD.Release(frame, popup)
	local manager = GamepadMode.FrameControlsManager
	clean(popup and manager.HandlePopupHide or manager.FrameHidden, manager, frame)
	-- (Off the manager's list it is told nothing more: its marks go with it. A piece stays up after B.)
	local hints = PAD.hinted[frame]
	if hints then
		for _, g in pairs(hints) do g:Hide() end
	end
end
function UI.PadHide(frame)
	local kind = PAD.shown[frame]
	if not kind then return end
	if not UI.PadOn() then
		PAD.shown[frame] = nil
		return
	end
	if InCombatLockdown() then
		PAD.owed[frame] = true
		return
	end
	PAD.shown[frame], PAD.owed[frame] = nil, nil
	PAD.Keep("going")
	local manager = GamepadMode.FrameControlsManager
	if kind == "frame" then PAD.Release(frame) else PAD.Release(frame, true) end
	if PAD.FootWake then PAD.FootWake() end
end
-- A frame hiding (its OnHide): the hide may be our own code's or the game's own running tainted by ours, and the manager's
-- teardown (the gamepad bars' interact target) then ran inside it and the game refused it. So it is let go of a frame later,
-- once the hide is over and only if the frame is still away.
function UI.PadHideSoon(frame)
	if not PAD.shown[frame] then return end
	C_Timer.After(0, function()
		if not frame:IsVisible() then UI.PadHide(frame) end
	end)
end
-- A frame of ours that our own code is about to hide (a window closed, a piece switched off): the navigation lets
-- go of it, and of anything of ours handed over inside it, before it goes. The manager's FrameHidden runs as the
-- game's, so the navigation's own teardown (its bindings, the gamepad bars' interact target) runs there. Hidden with
-- the navigation still on it, that teardown ran inside our hide, as ours, and the game refused it
-- (SetPreferredGamepadInteractTarget, as the bags closed with the mailbox or the auction house).
function UI.PadLetGo(frame)
	if not (frame and next(PAD.shown)) then return end
	local going = {}
	for shown in pairs(PAD.shown) do
		local up = shown
		while up and up ~= frame do up = up:GetParent() end
		if up then going[#going + 1] = shown end
	end
	for _, shown in ipairs(going) do UI.PadHide(shown) end
end
-- A window of ours up that the navigation wasn't given as it came (up before you were in the world, or opened in a
-- fight) is given as you ask for the interface: View. While the pad is on the world, the game lists nothing, and
-- such a window is up, View is ours (a priority binding to a plain button of ours: the game's own View would only
-- say there is nothing to focus), and its press hands over the newest such window as any (UI.PadShow).
-- (Never one of the frame manager's flags on a frame of ours, skipGamepadAutoFocus and the like: it reads them as
-- they are, and what reads ours runs as ours. Its binding sets were changed so and the game refused its own keys.)
PAD.view = CreateFrame("Frame")
function PAD.Unlisted()
	for i = #PAD.open, 1, -1 do
		local box = PAD.open[i]
		if not PAD.shown[box] and not PAD.within[box] and not PAD.pieces[box] and box:IsVisible() then return box end
	end
end
-- What View hands over from the world: a window of ours left unlisted, else the first piece on the screen.
function PAD.ViewTarget()
	return PAD.Unlisted() or PAD.Reachable()[1]
end
function PAD.ViewButton()
	local b = PAD.viewButton
	if b then return b end
	b = CreateFrame("Button", "ShyPadView", UIParent)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function()
		local box = PAD.ViewTarget()
		if box then UI.PadShow(box) end
		PAD.ViewCheck()
	end)
	PAD.viewButton = b
	return b
end
PAD.viewMarks = { on = setmetatable({}, { __mode = "k" }), now = {} }   -- View's marks shown, and the ones wanted now
function PAD.ViewCheck()
	if InCombatLockdown() then return end
	local manager = UI.PadOn() and PAD.settled and GamepadMode.FrameControlsManager
	local list = manager and rawget(manager, "shownFrames")
	local target = manager and not manager.isUIFocused and (type(list) ~= "table" or #list == 0) and PAD.ViewTarget() or nil
	local want = target ~= nil
	-- View's mark on everything it reaches from here, as the game marks the window it brings you back to: the window
	-- it opens on, and every piece it walks after.
	local marks = PAD.viewMarks
	wipe(marks.now)
	if target then
		marks.now[target] = true
		for _, piece in ipairs(PAD.Reachable()) do marks.now[piece] = true end
	end
	for frame in pairs(marks.on) do
		if not marks.now[frame] then
			marks.on[frame] = nil
			if PAD.hinted[frame] then PAD.Hint(frame, "FocusJumpHint", false) end
		end
	end
	for frame in pairs(marks.now) do
		PAD.Hinted(frame)
		marks.on[frame] = true
		PAD.Hint(frame, "FocusJumpHint", true)   -- (placed again: a piece moved or rescaled since)
	end
	if want == PAD.viewBound then return end
	PAD.viewBound = want
	if want then
		PAD.ViewButton()
		SetOverrideBindingClick(PAD.view, true, "PADBACK", "ShyPadView", "LeftButton")
	else
		ClearOverrideBindings(PAD.view)
	end
end
-- (Asked outside gamepad mode or in a fight, it is kept and done as a frame is next handed over: PAD.Settle.)
PAD.want = setmetatable({}, { __mode = "k" })
function UI.PadSkip(frame, skip, all)
	skip = skip and true or false
	local was = PAD.skip[frame]
	if was == skip or (was == nil and not skip) then
		PAD.want[frame] = nil
		return
	end
	if not (SmartNavigation_MarkFrameIgnored and UI.PadOn()) or InCombatLockdown() then
		PAD.want[frame] = skip and (all and "all" or "frame") or "none"
		return
	end
	PAD.want[frame] = nil
	PAD.skip[frame] = skip
	PAD.all[frame] = (skip and all) and true or nil
	if skip then
		SmartNavigation_MarkFrameIgnored(frame, not all)
	else
		SmartNavigation_ClearIgnoreStatus(frame)
	end
end
function PAD.Settle()
	for frame, want in pairs(PAD.want) do UI.PadSkip(frame, want ~= "none", want == "all") end
end
function UI.PadAt()
	local nav = UI.PadOn() and SmartNavigation
	return nav and nav.GetCurrentButton and nav:GetCurrentButton() or nil
end
-- Whether the pad stands on a control the navigation presses with a press of its own making (a menu's row, a row
-- not of the family's make), the mouse not on it: what the game allows only from your own click or key is refused now.
function UI.PadNavPress()
	local at = UI.PadAt()
	if not (at and at:IsVisible()) then return false end
	if rawget(at, "OnSmartNavClick") == P.NavClick and rawget(at, "item") == nil then return false end
	return not at:IsMouseOver()
end
function UI.PadEdge(fn)
	PAD.edges[#PAD.edges + 1] = fn
	PAD.Listen()   -- (heard from the first ask: a window inside a game's is never handed over itself)
end
-- (The navigation's edge events, heard from the first frame handed to it.)
function PAD.Listen()
	if PAD.heard or not (SmartNavigation and SmartNavigation.RegisterCallback) then return end
	PAD.heard = true
	for event, direction in pairs({ HitLeftEdge = "LEFT", HitRightEdge = "RIGHT", HitTopEdge = "UP", HitBottomEdge = "DOWN" }) do
		SmartNavigation:RegisterCallback(event, function() PAD.Edge(direction) end, PAD)
	end
end
function PAD.Edge(direction)
	for _, fn in ipairs(PAD.edges) do
		if fn(direction) then return end
	end
	PAD.Cross(direction)
end
-- (The navigation stops on what takes a press: an empty one is enough. A script the frame has is kept.)
local function NoPress() end
function UI.PadStop(frame)
	if frame:GetScript("OnMouseUp") or frame:GetScript("OnMouseDown") then return end
	frame:SetScript("OnMouseUp", NoPress)
end
function UI.PadGo(frame, to)
	if not UI.PadOn() then return end
	C_Timer.After(0, function()
		if InCombatLockdown() or not UI.PadOn() or not frame:IsVisible() or PAD.within[frame] then return end
		local kind = PAD.shown[frame]
		if kind == "popup" then return end
		if kind then UI.PadFocus(frame) else UI.PadShow(frame) end
		UI.PadAim(frame, function()
			local first = to
			if type(first) == "function" then first = first() end
			return first or PAD.First(frame)
		end)
		if PAD.FootWake then PAD.FootWake() end
	end)
end

-- Windows docked to each other (Shy.HUD: the bags and the windows beside them, those beside those) are one place to
-- the pad. Pushed past a window's last stop, it goes on into the family's window on that side: the nearest, level
-- with the one it leaves, onto its stop nearest to where it came from. Only windows of ours handed over; not out of a
-- menu or a question, nor in a fight.
-- (A frame's HUD box: itself, or the box it stands in.)
function PAD.BoxOf(frame, boxes)
	while frame do
		if boxes[frame] then return frame end
		frame = frame:GetParent()
	end
end
-- Every box docked to `start`'s, either way, and on through theirs. Nil when it stands in none.
function PAD.Family(start)
	local HUD = Shy.HUD
	if not (HUD and HUD.Each and HUD.HostOf) then return nil end
	local boxes, links = {}, {}
	HUD.Each(function(box) boxes[box] = true end)
	local from = PAD.BoxOf(start, boxes)
	if not from then return nil end
	local function Link(a, b)
		links[a] = links[a] or {}
		links[a][#links[a] + 1] = b
	end
	for box in pairs(boxes) do
		local host = HUD.HostOf(box)
		if host and boxes[host] then
			Link(box, host)
			Link(host, box)
		end
	end
	local family, queue = { [from] = true }, { from }
	while #queue > 0 do
		local box = table.remove(queue)
		for _, other in ipairs(links[box] or PAD.NONE) do
			if not family[other] then
				family[other] = true
				queue[#queue + 1] = other
			end
		end
	end
	return family, boxes
end
-- How far `r` lies past `from` going `direction` (nil: not past it), and how far it stands across from the point
-- (x, y). Rects are { left, bottom, width, height } on the screen. Past means its near edge is beyond from's middle:
-- docked windows meet at a seam and may overlap it.
function PAD.Past(from, r, direction, x, y)
	local fl, fb, fw, fh = from[1], from[2], from[3], from[4]
	local l, b, w, h = r[1], r[2], r[3], r[4]
	local gap, past, lo, hi, at
	if direction == "RIGHT" then gap, past = l - (fl + fw), l > fl + fw / 2
	elseif direction == "LEFT" then gap, past = fl - (l + w), l + w < fl + fw / 2
	elseif direction == "UP" then gap, past = b - (fb + fh), b > fb + fh / 2
	else gap, past = fb - (b + h), b + h < fb + fh / 2 end
	if direction == "LEFT" or direction == "RIGHT" then
		lo, hi, at = b, b + h, y
		if math.min(b + h, fb + fh) <= math.max(b, fb) then return nil end
	else
		lo, hi, at = l, l + w, x
		if math.min(l + w, fl + fw) <= math.max(l, fl) then return nil end
	end
	if not past then return nil end
	local across = at < lo and lo - at or at > hi and at - hi or 0
	return math.max(0, gap), across
end
function PAD.Rect(f)
	local l, b, r, t = UI.ScreenRect(f)
	if not l then return nil end
	return { l, b, r - l, t - b }
end
function PAD.Cross(direction)
	if InCombatLockdown() or not UI.PadOn() or UI.MenuOwner() or UI.ConfirmOf() then return end
	local from = rawget(GamepadMode.FrameControlsManager, "focusedFrame")
	if not (from and PAD.shown[from] == "frame") then return end
	local family, boxes = PAD.Family(from)
	local rect = family and PAD.Rect(from)
	if not rect then return end
	-- (Where the pad was: the window's middle when it was on nothing.)
	local at = UI.PadAt()
	local here = at and PAD.Rect(at) or rect
	local x, y = here[1] + here[3] / 2, here[2] + here[4] / 2
	local best, cost, bestRect
	for frame, kind in pairs(PAD.shown) do
		local box = kind == "frame" and frame ~= from and frame:IsVisible() and PAD.BoxOf(frame, boxes)
		local r = box and box ~= PAD.BoxOf(from, boxes) and family[box] and PAD.Rect(frame)
		local gap, across
		if r then gap, across = PAD.Past(rect, r, direction, x, y) end
		if gap and (not cost or gap + across < cost) then best, cost, bestRect = frame, gap + across, r end
	end
	if not best then return end
	-- Onto its stop nearest the way in, level with where the pad was.
	local entry = { RIGHT = "LEFT", LEFT = "RIGHT", UP = "DOWN", DOWN = "UP" }
	local head = rawget(best, "head")
	if type(head) ~= "table" then head = nil end
	local to, least
	for _, stop in ipairs(PAD.Stops(best.shyBody or best, {})) do
		local r = stop:IsVisible() and not (head and PAD.InHead(stop, head, best)) and PAD.Rect(stop)
		if r then
			local into, side
			local way = entry[direction]
			if way == "LEFT" then into, side = r[1] - bestRect[1], math.abs(r[2] + r[4] / 2 - y)
			elseif way == "RIGHT" then into, side = bestRect[1] + bestRect[3] - (r[1] + r[3]), math.abs(r[2] + r[4] / 2 - y)
			elseif way == "DOWN" then into, side = r[2] - bestRect[2], math.abs(r[1] + r[3] / 2 - x)
			else into, side = bestRect[2] + bestRect[4] - (r[2] + r[4]), math.abs(r[1] + r[3] / 2 - x) end
			local score = math.max(0, into) + 2 * side
			if not least or score < least then to, least = stop, score end
		end
	end
	UI.PadGo(best, to)
end
-- A window up before you are in the world (one that remembers it was open) is not handed over: it would take the
-- pad from you as you log in.
PAD.watch = CreateFrame("Frame")
PAD.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
PAD.watch:RegisterEvent("PLAYER_ENTERING_WORLD")
PAD.watch:RegisterEvent("PLAYER_LOGIN")
PAD.watch:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_DISABLED" then
		-- (A fight coming: View the game's again, before the lockdown.)
		if PAD.viewBound then
			PAD.viewBound = false
			ClearOverrideBindings(PAD.view)
		end
		for frame in pairs(PAD.viewMarks.on) do
			if PAD.hinted[frame] then PAD.Hint(frame, "FocusJumpHint", false) end
		end
		wipe(PAD.viewMarks.on)
		return
	end
	if event == "PLAYER_LOGIN" then
		PAD.CHAT.Start()   -- (before the other addons' own login work, so what they write shows with its stack)
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		self:UnregisterEvent(event)
		C_Timer.After(2, function()
			PAD.settled = true
			PAD.ViewCheck()   -- (the windows already up: reached by View, the pad left with you)
			PAD.CHAT.Start()
		end)
		return
	end
	for frame in pairs(PAD.owed) do
		if frame:IsVisible() then PAD.owed[frame] = nil else UI.PadHide(frame) end
	end
	PAD.ViewCheck()   -- (the windows opened in the fight)
end)
PAD.watch:RegisterEvent("PLAYER_REGEN_DISABLED")

-- The manager's frames that went without its being told (one hidden again while out of sight, which no OnHide
-- says; one of the game's put out of sight under ours): while one stands in its list the triggers stop at it, its
-- focus can be left on nothing (the game's own UI-focus toggle then errs), and the game blocks A and the d-pad from
-- the world (its fall-through catcher, on while it lists any frame): no jumping, no talking to anyone. One seen hidden at two looks running is let go of, as the game's own frames tell it as
-- they hide (FrameHidden, run as the game's). Out of a fight only. Nothing runs while nothing happens: a look is
-- asked for (PAD.SweepSoon) as the footer looks or a window of ours goes, and runs once, a moment later; a second
-- follows only while one was seen hidden.
PAD.SWEEP = 0.5
local NONE = {}
function PAD.SweepSoon()
	if PAD.sweepDue then return end
	PAD.sweepDue = true
	C_Timer.After(PAD.SWEEP, PAD.Sweep)
end
-- (After it, whether View is ours: a window of ours up and unlisted, as gamepad mode came on with it open. PAD.ViewCheck.)
function PAD.Sweep()
	PAD.sweepDue = nil
	PAD.SweepList()
	PAD.ViewCheck()
end
function PAD.SweepList()
	local manager = UI.PadOn() and not InCombatLockdown() and GamepadMode.FrameControlsManager
	local list = manager and rawget(manager, "shownFrames")
	-- (The whole interface away, Alt-Z or a cinematic: every frame out of sight, and none gone.)
	if type(list) ~= "table" or #list == 0 or not UIParent:IsVisible() then
		PAD.hidden = nil
		return
	end
	local was, now, gone = PAD.hidden, nil, nil
	for _, frame in ipairs(list) do
		-- Out of sight, not only hidden: a game's window put away under one of ours that stands in for it (the
		-- gossip under the talk) is no frame to step to, and while listed the game keeps the world's keys blocked.
		if type(frame) == "table" and frame.IsForbidden and not frame:IsForbidden() and not frame:IsVisible() then
			if was and was[frame] then
				gone = gone or {}
				gone[#gone + 1] = frame
			else
				now = now or {}
				now[frame] = true
			end
		end
	end
	PAD.hidden = now
	for _, frame in ipairs(gone or NONE) do
		PAD.shown[frame], PAD.owed[frame] = nil, nil
		UI.PadNote("let go of a frame gone unsaid: " .. tostring(frame:GetName() or frame))
		PAD.Release(frame)
	end
	if now then PAD.SweepSoon() end   -- (seen hidden once: looked at again)
end
-- (A window of the game's shown or put away, as its manager hears it: looked over a moment after, with nothing of
-- ours open too. Only a look asked for from here; nothing runs inside the game's own.)
if EventRegistry and EventRegistry.RegisterCallback then
	local function Soon() if UI.PadOn() then PAD.SweepSoon() end end
	for _, event in ipairs({ "UIParentPanelManager.ShowUIPanel", "UIParentPanelManager.HideUIPanel", "UIParentPanelManager.ForcePanelHide" }) do
		EventRegistry:RegisterCallback(event, Soon, PAD)
	end
end

-- For finding faults (/shy pad): the game's gamepad navigation as it stands, a fact a line. Where it is, what it is on,
-- what the pad's buttons are bound to, the binding sets stacked (the top last) and whether each was put there by the
-- game's own code ("secure") or ran as an addon's ("ours": the game then refuses what it does), and how many presses
-- reached a row of our menus.
function UI.PadAudit()
	local out = {}
	local function Say(...) out[#out + 1] = table.concat({ ... }, " ") end
	local function Name(frame)
		if type(frame) ~= "table" then return tostring(frame) end
		local item = rawget(frame, "item")
		local name = frame.GetName and frame:GetName()
		if type(item) == "table" and item.text then return "row \"" .. tostring(item.text) .. "\"" end
		return name or tostring(frame)
	end
	local function Secure(t, key) return issecurevariable(t, key) and "secure" or "ours" end
	Say("gamepad mode:", tostring(UI.PadOn()), "in a fight:", tostring(InCombatLockdown()))
	local nav = SmartNavigation
	if nav then
		Say("navigation on:", Name(nav:GetActiveFrame()), "at:", Name(nav:GetCurrentButton()),
			"bindings:", tostring(rawget(nav, "bindingActive")), "cursor suspended:", tostring(rawget(nav, "isCursorSuspended")))
		Say("navigation's own fields:", "activeInfo", Secure(nav, "activeInfo"), "currentButton", Secure(nav, "currentButton"))
		local info = rawget(nav, "activeInfo")
		if type(info) == "table" then Say("its panel's buttons:", Secure(info, "buttonGroups")) end
	end
	local fcm = GamepadMode and GamepadMode.FrameControlsManager
	if fcm then
		local shown = {}
		for i, frame in ipairs(fcm.shownFrames or {}) do shown[i] = Name(frame) end
		Say("frames:", table.concat(shown, ", "), "| focused:", Name(fcm.focusedFrame), "| UI focused:", tostring(fcm.isUIFocused),
			"| suspended:", Name(fcm.topSuspendedFrame))
		Say("manager's own fields:", "focusedFrame", Secure(fcm, "focusedFrame"), "isUIFocused", Secure(fcm, "isUIFocused"),
			"shownFrames", Secure(fcm, "shownFrames"))
	end
	for _, key in ipairs({ "PAD1", "PAD2", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER", "PADDUP", "PADDDOWN" }) do
		Say(key, "->", tostring(GetBindingAction(key, true)))
	end
	local manager = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	if manager then
		for i, set in ipairs(manager.bindingSetStack or {}) do Say("set", i, tostring(set.name), Secure(manager.bindingSetStack, i)) end
		for _, key in ipairs({ "PAD1", "PAD2", "PADDUP" }) do
			local bound = manager.activeBindings and manager.activeBindings[key]
			Say("bound", key, "by", bound and bound.set and tostring(bound.set.name) or "-", Secure(manager.activeBindings or {}, key))
		end
	end
	Say("presses on our menu rows:", tostring(PAD.pressed or 0))
	if PAD.FootAudit then Say(PAD.FootAudit()) end
	return table.concat(out, "\n")
end

-- For finding faults: fields of the chat's own tables that an addon's code wrote. The game's tab click reads
-- them. Reading one makes the click run as that addon, and the game then refuses its gamepad keys
-- (SetPreferredGamepadInteractTarget). In gamepad mode the tables are read after each of the game's chat
-- functions in `after` and `util`. A field newly an addon's is kept with the function it showed after, the time
-- and the stack: ShyCoreDB.padChat, this session's in `now`, the session before in `last`. Only read: nothing is
-- written to a table of the game's.
PAD.CHAT = {
	KEPT = 10,    -- sightings a session; no more are looked for after
	STACK = 14,   -- lines of the stack kept
	seen = {},
	globals = { "LAST_ACTIVE_CHAT_EDIT_BOX", "ACTIVE_CHAT_EDIT_BOX", "SELECTED_CHAT_FRAME", "SELECTED_DOCK_FRAME", "DEFAULT_CHAT_FRAME",
		"GENERAL_CHAT_DOCK", "CURRENT_CHAT_FRAME_ID", "CHAT_FRAMES", "ChatFrameUtil", "ChatFrame3", "FCF_Tab_OnClick", "FCF_SelectDockFrame",
		"FCFDock_SelectWindow", "FCFDock_GetSelectedWindow", "FCF_GetChatFrameByID", "IsVoiceTranscription", "FCF_FadeInChatFrame" },
	after = { "FCF_Tab_OnClick", "FCF_SelectDockFrame", "FCFDock_SelectWindow", "FCF_DockFrame", "FCF_UnDockFrame", "FCFDock_AddChatFrame",
		"FCFDock_RemoveChatFrame", "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow", "FCF_Close", "FCF_SetLocked", "FCF_PopInWindow" },
	util = { "SetLastActiveWindow", "ActivateChat", "DeactivateChat", "OpenChat" },
	-- Fields that may hold nothing now. A nil written by an addon counts too.
	dock = { "selected", "primary", "isDirty", "leftTab", "overflowButton", "DOCKED_CHAT_FRAMES", "HIDDEN_CHAT_FRAMES" },
	frame = { "isDocked", "dock", "isLocked", "isTemporary", "inUse", "editBox", "footer", "chatType", "chatTarget", "clickAnywhereButton",
		"isGamepadMenuOpen", "isUninteractable", "isStaticDocked", "minimized", "hasBeenFaded", "oldAlpha", "tellTimer" },
	box = { "disableActivate", "isGM", "chatFrame", "header", "headerSuffix", "focusLeft", "focusRight", "focusMid", "setText",
		"ignoreTextChange", "autoCompleteParams", "addSpaceToAutoComplete", "addHighlightedText", "text", "language", "languageID" },
	tab = { "alerting", "selectedColorTable", "noMouseAlpha", "hasBeenFaded", "oldAlpha", "textWidth", "sizePadding" },
}
function PAD.CHAT.Name(frame)
	if type(frame) ~= "table" then return tostring(frame) end
	return frame.GetName and frame:GetName() or tostring(frame)
end
-- One field. Not the game's own, and not seen before: noted.
function PAD.CHAT.Check(t, key, owner)
	local C = PAD.CHAT
	-- (Under pcall: a key the game won't take is passed over.)
	local ok, secure, by = pcall(issecurevariable, t, key)
	if not ok or secure then return end
	local id = owner .. "." .. tostring(key)
	if C.seen[id] then return end
	C.seen[id] = true
	C.found = C.found or {}
	C.found[#C.found + 1] = id .. " (" .. tostring(by) .. ")"
end
-- Every field a table holds, and the named ones it may not hold now.
function PAD.CHAT.All(t, owner, named)
	if type(t) ~= "table" then return end
	local Check = PAD.CHAT.Check
	for key in pairs(t) do
		if type(key) == "string" or type(key) == "number" then Check(t, key, owner) end
	end
	for _, key in ipairs(named or PAD.NONE) do Check(t, key, owner) end
end
function PAD.CHAT.Frame(frame)
	local C = PAD.CHAT
	local name = C.Name(frame)
	C.All(frame, name, C.frame)
	C.All(frame.editBox, name .. "EditBox", C.box)
	C.All(_G[name .. "Tab"], name .. "Tab", C.tab)
	C.All(frame.footer, name .. ".footer")
	C.All(frame.clickAnywhereButton, name .. ".clickAnywhereButton")
end
-- Reads it all. `where`: the game function this follows, or "login". A sighting is kept as one text.
function PAD.CHAT.Look(where)
	local C = PAD.CHAT
	local kept = C.on and ShyCoreDB.padChat.now
	if not kept or #kept >= C.KEPT then return end
	C.found = nil
	for _, name in ipairs(C.globals) do
		local secure, by = issecurevariable(name)
		if not secure and not C.seen[name] then
			C.seen[name] = true
			C.found = C.found or {}
			C.found[#C.found + 1] = name .. " (" .. tostring(by) .. ")"
		end
	end
	local dock, manager = GENERAL_CHAT_DOCK, GamepadMode.FrameControlsManager
	C.All(ChatFrameUtil, "ChatFrameUtil")
	C.All(dock, "GENERAL_CHAT_DOCK", C.dock)
	C.All(dock.DOCKED_CHAT_FRAMES, "DOCKED_CHAT_FRAMES")
	C.All(manager, "FrameControlsManager")
	ChatFrameUtil.ForEachChatFrame(C.Frame)
	local found = C.found
	if not found then return end
	C.found = nil
	-- (The same field on several windows: one line, the windows' numbers after it.)
	local lines, at = { date("%m/%d %H:%M:%S") .. " after " .. where }, {}
	for _, hit in ipairs(found) do
		local n = hit:match("^ChatFrame(%d+)")
		local what = n and (hit:gsub("^ChatFrame%d+", "ChatFrame#", 1)) or hit
		if not at[what] then
			lines[#lines + 1] = what
			at[what] = #lines
		end
		if n then lines[at[what]] = lines[at[what]] .. (lines[at[what]] == what and ": " or " ") .. n end
	end
	lines[#lines + 1] = "dock on " .. C.Name(dock.selected) .. ", pad on " .. C.Name(rawget(manager, "focusedFrame"))
		.. ", typing in " .. C.Name(ACTIVE_CHAT_EDIT_BOX) .. ", last " .. C.Name(LAST_ACTIVE_CHAT_EDIT_BOX)
	if where ~= "login" then lines[#lines + 1] = debugstack(2, C.STACK, 0) end
	kept[#kept + 1] = table.concat(lines, "\n")
end
-- At the login, in gamepad mode: what is there already, then a look after each chat function. Once.
function PAD.CHAT.Start()
	local C = PAD.CHAT
	if C.on or not UI.PadOn() or type(ShyCoreDB) ~= "table" then return end
	C.on = true
	local kept = type(ShyCoreDB.padChat) == "table" and ShyCoreDB.padChat or {}
	ShyCoreDB.padChat = kept
	kept.last, kept.now = kept.now, {}
	C.Look("login")
	for _, name in ipairs(C.after) do
		hooksecurefunc(name, function() C.Look(name) end)
	end
	for _, name in ipairs(C.util) do
		hooksecurefunc(ChatFrameUtil, name, function() C.Look("ChatFrameUtil." .. name) end)
	end
end

-- Gamepad for a window. In the game's gamepad mode it is handed to the game's own navigation as it opens (UI.PadShow):
-- its arrow and highlight, A, the triggers to the next window, and B closing what is open over the window, then the
-- window. A pad outside that mode works the window opened last: d-pad/left stick move a focus ring to the nearest
-- control in that direction, A clicks it (a slider: left/right nudge it), B as above. Off in combat (propagation is
-- locked). One listener and one ring serve every window, made as a pad is first used outside gamepad mode.
PAD.DIR = { PADDUP = "UP", PADLSTICKUP = "UP", PADDDOWN = "DOWN", PADLSTICKDOWN = "DOWN",
	PADDLEFT = "LEFT", PADLSTICKLEFT = "LEFT", PADDRIGHT = "RIGHT", PADLSTICKRIGHT = "RIGHT" }
-- The windows up, oldest first; window -> its close (none: the navigation presses its CloseButton); every window.
PAD.open, PAD.closes, PAD.windows = {}, setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function PAD.Collect(frame, list)
	for _, each in ipairs({ frame:GetChildren() }) do
		if each:IsShown() then
			local kind = each:IsObjectType("Button") or each:IsObjectType("Slider") or each:IsObjectType("EditBox")
			if kind and each:IsMouseEnabled() and each:GetCenter() and each:GetWidth() > 4 and each:GetHeight() > 4 then
				list[#list + 1] = each
			end
			PAD.Collect(each, list)
		end
	end
	return list
end
-- B: the menu or question open over the window goes first, then the window. True when that was done here. A window
-- with no close of ours to run (its × a secure button: Professions') or one we may not close now (protected, in a
-- fight) is left to the navigation's own way, its secure press on the window's CloseButton.
function PAD.Back(box)
	if UI.MenuOwner() then
		UI.CloseMenu()
		return true
	end
	if UI.ConfirmOf() then
		UI.ConfirmClose()
		return true
	end
	-- (A piece on the screen: the pad goes back where it was. The piece stays.)
	if PAD.pieces[box] and UI.PadOn() then
		UI.PadHide(box)
		return true
	end
	local close = PAD.closes[box]
	if not close or (InCombatLockdown() and box:IsProtected()) then
		-- (The × in its head is the one the navigation presses: a secure one a window made itself, too.)
		local x = box.head and box.head.close
		if type(x) == "table" and x.Click and rawget(box, "CloseButton") == nil then box.CloseButton = x end
		return false
	end
	close()
	return true
end
-- The listener hears the pad while a window is up, a pad is on, and it is outside gamepad mode and a fight.
function PAD.Hear()
	if InCombatLockdown() then return end
	local on = #PAD.open > 0 and not UI.PadOn() and C_GamePad ~= nil and C_GamePad.IsEnabled() == true
	if not (on or PAD.keys) then return end
	PAD.Keys():EnableGamePadButton(on)
end
-- The ring and arrow on the control the pad is on (`to`), over everything in its window; nil puts them away.
function PAD.Focus(to)
	local keys = PAD.Keys()
	local was = keys.at
	if was and was ~= to then
		local out = was:GetScript("OnLeave")
		if out then pcall(out, was) end
	end
	keys.at = to
	if not to then
		keys.top:Hide()
		return
	end
	local box, top = keys.box, keys.top
	top:SetParent(box)
	top:SetAllPoints(box)
	top:SetFrameLevel(math.min(box:GetFrameLevel() + 5000, 9990))
	top:Show()
	keys.arrow:ClearAllPoints()
	keys.arrow:SetPoint("RIGHT", to, "LEFT", 4, 0)
	keys.ring:ClearAllPoints()
	keys.ring:SetAllPoints(to)
	local enter = to:GetScript("OnEnter")
	if enter then pcall(enter, to) end
end
function PAD.Keys()
	local keys = PAD.keys
	if keys then return keys end
	keys = CreateFrame("Frame", nil, UIParent)
	keys:SetSize(1, 1)
	keys:SetPoint("TOPLEFT")
	PAD.keys = keys
	local top = CreateFrame("Frame")   -- (a frame over every child: a texture on the window draws under them)
	top:EnableMouse(false)
	top:Hide()
	keys.top = top
	keys.ring = top:CreateTexture(nil, "OVERLAY", nil, 7)
	keys.ring:SetColorTexture(1, 1, 1, 0.18)
	keys.arrow = top:CreateTexture(nil, "OVERLAY", nil, 7)
	keys.arrow:SetAtlas("gamepad-largecursor-white", true)
	keys.arrow:SetVertexColor(1, 0.82, 0)
	keys.arrow:SetScale(0.8)
	keys:SetScript("OnGamePadButtonDown", function(self, key)
		local box = PAD.open[#PAD.open]
		if InCombatLockdown() or not box then self:SetPropagateKeyboardInput(true) return end
		local dir = PAD.DIR[key]
		if not (dir or key == "PAD1" or key == "PAD2") then self:SetPropagateKeyboardInput(true) return end
		self:SetPropagateKeyboardInput(false)
		if self.box ~= box then
			PAD.Focus(nil)
			self.box = box
		end
		local at = self.at
		if key == "PAD2" then
			if not (UI.MenuOwner() or UI.ConfirmOf()) then PAD.Focus(nil) end
			PAD.Back(box)
			return
		end
		if UI.MenuOwner() then
			-- (a menu is open: the menu's own keys)
			if key == "PAD1" then UI.MenuKey("ENTER") else UI.MenuKey(dir) end
			return
		end
		if key == "PAD1" then
			if at and at:IsShown() then
				if at:IsObjectType("EditBox") then at:SetFocus() elseif at.Click and not at:IsObjectType("Slider") then at:Click() end
			end
			return
		end
		if at and at:IsObjectType("Slider") and (dir == "LEFT" or dir == "RIGHT") then
			local step = at:GetValueStep() or 1
			at:SetValue(at:GetValue() + (dir == "RIGHT" and step or -step))
			return
		end
		local list = PAD.Collect(box, {})
		if #list == 0 then return end
		if not (at and at:IsShown()) then
			-- (the first stop: the topmost control, then the leftmost)
			table.sort(list, function(a, b)
				local at_, bt = a:GetTop(), b:GetTop()
				if math.abs(at_ - bt) > 6 then return at_ > bt end
				return a:GetLeft() < b:GetLeft()
			end)
			PAD.Focus(list[1])
			return
		end
		local x, y = at:GetCenter()
		local best, score
		for _, each in ipairs(list) do
			if each ~= at then
				local ex, ey = each:GetCenter()
				local dx, dy = ex - x, ey - y
				local along, across
				if dir == "UP" then along, across = dy, dx elseif dir == "DOWN" then along, across = -dy, dx
				elseif dir == "LEFT" then along, across = -dx, dy else along, across = dx, dy end
				if along > 1 then
					local cost = along + 4 * math.abs(across)
					if not score or cost < score then best, score = each, cost end
				end
			end
		end
		if best then PAD.Focus(best) end
	end)
	keys:RegisterEvent("PLAYER_REGEN_DISABLED")
	keys:RegisterEvent("PLAYER_REGEN_ENABLED")
	keys:SetScript("OnEvent", function(self, event)
		if event == "PLAYER_REGEN_ENABLED" then PAD.Hear() else self:EnableGamePadButton(false) end
	end)
	return keys
end
function PAD.Drop(box)
	for index = #PAD.open, 1, -1 do
		if PAD.open[index] == box then table.remove(PAD.open, index) end
	end
end
-- A window of ours dressing a window of the game's (a desk in the flight master's, the auction house's, the mail's)
-- stands in it, and is the navigation's as part of it: the game hands its own window over as it opens. Handed over
-- by itself too, ours would be a second frame in the triggers' round, and one the manager keeps after the game's
-- window has closed round it.
--   UI.WindowIn(box, frame)        box (a UI.Window) made to stand in the game's window `frame`
PAD.within = setmetatable({}, { __mode = "k" })
PAD.dressed = setmetatable({}, { __mode = "k" })   -- the game's window -> ours in it (the footer: FOOT.Inside)
function UI.WindowIn(box, frame)
	PAD.within[box] = true
	PAD.dressed[frame] = box
	PAD.Mirror(frame, box)
	box:SetParent(frame)
	if PAD.shown[box] then UI.PadHide(box) end
end
-- A window that stood in a game window for a while (the talents, only in gamepad mode) on its own again.
function UI.WindowOut(box)
	PAD.within[box] = nil
	for frame, ours in pairs(PAD.dressed) do
		if ours == box then PAD.dressed[frame] = nil end
	end
	box:SetParent(UIParent)
end
-- A window of ours in place of a game window that keeps gamepad controls of its own (the talents': its shoulders,
-- its tree jumps and its cursor reset pick its own buttons, past any ignore mark). Ours can't stand in it: it would
-- share the pad with them. So the game's window is let go of (the manager's FrameHidden, run as the game's: the
-- manager switches its controls off) and ours handed over as a window of its own. Its B stays the game's close,
-- pressed securely (the footer's B: FOOT.ArmB), so the game closes its window its own way.
--   UI.PadInstead(theirs, ours)    the game's window `theirs` up, ours in its place (out of a fight, the next frame:
--                                  the game focuses its window as it opens). nil: ours on its own again
PAD.instead = setmetatable({}, { __mode = "k" })   -- ours -> { theirs, its own CloseButton before }
function UI.PadInstead(theirs, ours)
	local was = PAD.instead[ours]
	if not theirs then
		if was then
			PAD.instead[ours] = nil
			ours.CloseButton = was.close
			-- (Its window still up, ours closed some other way: the game's again, pad and all.)
			if was.theirs:IsShown() and UI.PadOn() and not InCombatLockdown() then
				GamepadMode.FrameControlsManager:FrameShown(was.theirs)
			end
		end
		return
	end
	if not UI.PadOn() or InCombatLockdown() then return end
	if not was then PAD.instead[ours] = { theirs = theirs, close = rawget(ours, "CloseButton") } end
	ours.CloseButton = rawget(theirs, "CloseButton")
	C_Timer.After(0, function()
		local now = PAD.instead[ours]
		if InCombatLockdown() or not UI.PadOn() or not (now and now.theirs == theirs and theirs:IsShown() and ours:IsVisible()) then
			return
		end
		PAD.Release(theirs)
		UI.PadShow(ours)
	end)
end
function UI.PadInsteadOf(ours) return PAD.instead[ours] ~= nil end
function PAD.Opened(box)
	-- (Its × is B's: the pad passes over it, onto the first thing in its body, PAD.First.)
	local x = box.head and box.head.close
	if type(x) == "table" and x.GetObjectType then UI.PadSkip(x, true) end
	if PAD.settled and not PAD.within[box] and not PAD.pieces[box] then UI.PadShow(box) end
	if PAD.pieces[box] and UI.PadOn() then PAD.SweepSoon() end   -- (View binds to reach it: PAD.ViewCheck)
	PAD.Drop(box)
	PAD.open[#PAD.open + 1] = box
	PAD.Hear()
end
function PAD.Closed(box)
	-- Out of sight, by its own hiding or the frame's round it: the navigation lets it go (it is handed over again as it
	-- shows). The rest is for its own hiding only.
	if not box:IsVisible() then UI.PadHideSoon(box) end
	if UI.PadOn() then PAD.SweepSoon() end
	if box:IsShown() then return end
	PAD.Drop(box)
	local keys = PAD.keys
	if keys and keys.box == box then
		PAD.Focus(nil)
		keys.box = nil
	end
	PAD.Hear()
end
-- A piece on the screen (`piece`: the farm card) shows up by itself, as a session starts. It never takes the pad as it
-- shows: you may be in another window. View reaches it once nothing else is listed (PAD.Unlisted), and B gives the pad
-- back rather than putting the piece away.
PAD.pieces = setmetatable({}, { __mode = "k" })
-- The pieces View walks (UI.PadPiece): frame -> its opts.
PAD.reach = setmetatable({}, { __mode = "k" })
function PAD.Window(box, close, piece)
	PAD.closes[box] = type(close) == "function" and close or nil
	PAD.pieces[box] = piece and true or nil
	if piece then PAD.reach[box] = PAD.reach[box] or {} end
	-- (Once a window: UI.Window heads its window as UI.Head does, and both say so.)
	if PAD.windows[box] then return end
	PAD.windows[box] = true
	box.SmartNavigationCloseHandler = function() return PAD.Back(box) end
	box:HookScript("OnShow", PAD.Opened)
	box:HookScript("OnHide", PAD.Closed)
	if box:IsShown() then PAD.Opened(box) end
end

-- The HUD's pieces in reach of View. On the world with no window up, View goes to the first piece on the screen. On a
-- piece, View goes on to the next and, after the last, back to the game. B gives the pad back to the game too.
--   UI.PadPiece(frame, opts)        frame (a HUD box: the quest card) is one of them
--       opts.first      where the pad starts on it: a control, or function(frame) -> one (UI.PadFirst)
--       opts.can        function() -> true while it can be reached (nil: whenever it is in sight). Told again as
--                       that changes: View's marks are looked at again, and a piece the pad is on lets it go
--       opts.foot       the frame whose foot its marks stand under, or function(frame) -> one: the housing you see
--                       (a deck's column round a docked card). nil, or out of sight: frame's own
-- Pieces go left to right across the screen, and top to bottom where they stand in one column.
PAD.COLUMN = 120   -- pieces whose middles are this close across stand in one column
function UI.PadPiece(frame, opts)
	opts = opts or {}
	local was = PAD.reach[frame]
	PAD.reach[frame], PAD.pieces[frame] = opts, true
	if opts.first then UI.PadFirst(frame, opts.first) end
	if UI.PadOn() then PAD.SweepSoon() end   -- (View binds to reach it: PAD.ViewCheck)
	if PAD.shown[frame] and opts.can and not opts.can() then UI.PadHide(frame) end
	if was or PAD.windows[frame] then return end
	if rawget(frame, "SmartNavigationCloseHandler") == nil then
		frame.SmartNavigationCloseHandler = function() return PAD.Back(frame) end
	end
	frame:HookScript("OnShow", function() if UI.PadOn() then PAD.SweepSoon() end end)
	frame:HookScript("OnHide", function(self)
		UI.PadHideSoon(self)
		if UI.PadOn() then PAD.SweepSoon() end
	end)
end
function PAD.Reachable()
	local list, at = {}, {}
	for frame, opts in pairs(PAD.reach) do
		local r = frame:IsVisible() and not PAD.within[frame] and (not opts.can or opts.can()) and PAD.Rect(frame)
		if r and r[3] > 4 and r[4] > 4 then
			list[#list + 1] = frame
			at[frame] = { math.floor((r[1] + r[3] / 2) / PAD.COLUMN), r[2] + r[4] }
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = at[a], at[b]
		if pa[1] ~= pb[1] then return pa[1] < pb[1] end
		return pa[2] > pb[2]
	end)
	return list
end
-- The piece after `from` on View's walk, or nil: the last.
function PAD.NextPiece(from)
	local list = PAD.Reachable()
	for i, frame in ipairs(list) do
		if frame == from then return list[i + 1] end
	end
	return list[1] ~= from and list[1] or nil
end
-- View pressed on a piece: the next one has the pad, or after the last the game has it again.
function PAD.Onward(from)
	if InCombatLockdown() or not UI.PadOn() then return end
	local nxt = PAD.NextPiece(from)
	UI.PadHide(from)
	if nxt then UI.PadShow(nxt) end
end

-- The gamepad's shortcuts to the HUD (both shoulders held: the d-pad's up the quest tracker, Y the buffs) hand the
-- game's own piece to its navigation. Where a piece of ours stands in for it (the game's out of sight), ours is
-- handed over in its place: the game's let go of again (its frame manager's FrameHidden, run as the game's), ours
-- given (UI.PadShow), B giving it back. A hook after the game's own press: nothing of its button is written.
--   UI.PadShortcut(key, ours, theirs)   key: "QUESTS" or "BUFFS"; ours: a frame, or function() -> the one up now
--                                       (nil: the game's own, as it ships); theirs: the game's frames it stands in for
PAD.SHORTCUTS = { BAR = "GamepadMainActionBarFramePageUnitShortcutsActionBar", QUESTS = "dpadTopButton", BUFFS = "faceTopButton" }
PAD.shortcut = {}
local function ShortcutBack(box)
	return function()
		UI.PadHide(box)
		return true
	end
end
function PAD.Shortcut(key, down)
	local s = PAD.shortcut[key]
	if not (s and down) or InCombatLockdown() or not UI.PadOn() then return end
	local ours = s.ours
	if type(ours) == "function" then ours = ours() end
	if not (ours and ours:IsVisible()) then return end
	local manager = GamepadMode.FrameControlsManager
	for _, frame in ipairs(s.theirs) do PAD.Release(frame) end
	if not PAD.windows[ours] and rawget(ours, "SmartNavigationCloseHandler") == nil then
		ours.SmartNavigationCloseHandler = ShortcutBack(ours)
		ours:HookScript("OnHide", function(self) UI.PadHideSoon(self) end)
	end
	-- (Heard twice for one press, the button's and the frame's own: handed over once, focused the second time.)
	if PAD.shown[ours] then UI.PadFocus(ours) else UI.PadShow(ours) end
end
function PAD.HookShortcuts()
	local bar = rawget(_G, PAD.SHORTCUTS.BAR)
	if not bar then return false end
	for key, s in pairs(PAD.shortcut) do
		local button = rawget(bar, PAD.SHORTCUTS[key])
		if button and not s.hooked then
			s.hooked = true
			button:HookScript("PostClick", function(_, _, down) PAD.Shortcut(key, down) end)
		end
	end
	return true
end
function UI.PadShortcut(key, ours, theirs)
	if not PAD.SHORTCUTS[key] then error("UI.PadShortcut: no such shortcut " .. tostring(key), 2) end
	PAD.shortcut[key] = PAD.shortcut[key] or {}
	local s = PAD.shortcut[key]
	s.ours, s.theirs = ours, theirs or {}
	-- The game's other ways to the same frames (the main menu's wheel: View Buffs) end in the frame's own
	-- SetGamepadFocus: heard after it runs, so those reach ours too. Only a call the frame holds itself is hooked.
	s.heard = s.heard or {}
	for _, frame in ipairs(s.theirs) do
		if not s.heard[frame] and type(rawget(frame, "SetGamepadFocus")) == "function" then
			s.heard[frame] = true
			hooksecurefunc(frame, "SetGamepadFocus", function() PAD.Shortcut(key, true) end)
		end
	end
	-- (The gamepad's bars may load after this: hooked as they do.)
	if not PAD.HookShortcuts() and not PAD.waitingBars then
		PAD.waitingBars = true
		EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadActionBars", PAD.HookShortcuts)
	end
end

-- An action put on the game's gamepad bars at the button you press next: Bind, as the game's spellbook offers it.
-- The game's own binding screen can't be started by an addon (it sets the pad's interact target, which is the
-- game's alone), so the press is caught by the footer (UI.PadCatch) and the action placed here. The triggers held
-- with it pick the bar as they do in play: none the top bar, the left or right its own, both the bottom. A bar that
-- stands in for another (a stance's) takes the press as it does in play.
--   UI.PadBind(window, name, pickup, ...) -> true when it waits   pickup(...) puts the action on the cursor
--                                       (C_SpellBook.PickupSpellBookItem, slot, bank); name is said while it waits
PAD.BIND = { BUTTONS = 8 }
function PAD.BindSlot(index, left, right)
	local frame = _G.GamepadMainActionBarFrame
	local unit = frame and frame.PageUnit
	local bars = unit and unit.actionBars
	if not bars then return nil end
	local bar = (left and right and bars.bottomBar) or (left and bars.leftBar) or (right and bars.rightBar) or bars.topBar
	local page = unit.PageTracker and unit.PageTracker.currentPage
	if not (left or right) and page == Constants.GamepadActionBarConstants.GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX then
		return nil, GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE
	end
	for _, over in ipairs(unit.overrideBars or PAD.NONE) do
		if over:IsBarActivelyOverridingActionBar(bar) then
			bar = over
			break
		end
	end
	if bar == bars.possessBar then return nil, GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE end
	local button = bar and bar.actionButtons and bar.actionButtons[index]
	local slot = button and button:GetID() or 0
	-- (0: a button the game keeps for itself, Jump or Interact)
	if slot == 0 then return nil, GAMEPAD_BIND_FAILURE_HARCODED_ACTION end
	if not C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot) then return nil, GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT end
	return slot
end
-- The action on the cursor and into the slot. What the slot held goes (still in the spellbook).
function PAD.BindPlace(slot, pickup, ...)
	ClearCursor()
	pickup(...)
	if not GetCursorInfo() then return false end
	PlaceAction(slot)
	ClearCursor()
	return true
end
function UI.PadBind(window, name, pickup, ...)
	if InCombatLockdown() or not (UI.PadOn() and C_GamepadUI and _G.GamepadMainActionBarFrame) then return false end
	local args = { n = select("#", ...), ... }
	local keys, hold = {}, {}
	for index = 1, PAD.BIND.BUTTONS do
		local key = GetBindingKey("GAMEPADACTIONBUTTON" .. index, 1)
		if key then keys[key] = index end
	end
	local left, right = GetBindingKey("GAMEPADLEFTMOD", 1), GetBindingKey("GAMEPADRIGHTMOD", 1)
	if left then hold[#hold + 1] = left end
	if right then hold[#hold + 1] = right end
	return UI.PadCatch({
		window = window,
		text = GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION .. " " .. tostring(name),
		hold = hold,
		press = function(padKey, held)
			local index = keys[padKey]
			if not index then
				UIErrorsFrame:AddMessage(GAMEPAD_BIND_FAILURE_HARCODED_ACTION, RED_FONT_COLOR:GetRGBA())
				return
			end
			local slot, why = PAD.BindSlot(index, left and held[left], right and held[right])
			if not slot then
				UIErrorsFrame:AddMessage(why or GAMEPAD_BIND_FAILURE_GENERIC_FAIL, RED_FONT_COLOR:GetRGBA())
				return
			end
			if not PAD.BindPlace(slot, pickup, unpack(args, 1, args.n)) then
				UIErrorsFrame:AddMessage(GAMEPAD_BIND_FAILURE_NO_ACTION_ON_CURSOR, RED_FONT_COLOR:GetRGBA())
			end
		end,
	})
end

-- Where the gamepad bars keep their actions: the slot PickupAction, PlaceAction and GetActionInfo take for a button
-- on one of the three standard pages. Worked out as the game's own bars do it, from its constants and its first
-- slot; nothing of the bars is read, so it holds out of gamepad mode too. A stance's bar or the possess page that
-- stands in for a bar in play is not followed here (PAD.BindSlot reads the live bar for that).
--   layer   1 no trigger, 2 LT, 3 RT, 4 LT + RT (the game's top, left, right and bottom bars)
--   button  1 d-pad left, 2 up, 3 right, 4 down, 5 face left, 6 top, 7 right, 8 bottom
-- The plain face four (Interact, Inspect, Back, Jump) are the game's own on every page: they have no slot.
--   UI.PadStorage(page, layer, button) -> slot, or nil
--   UI.PadSpotOf(slot) -> page, layer, button, or nil for a slot that isn't one of these
PAD.RESERVED = 5             -- the first reserved button of a page (the game's FIRST_RESERVED_PAGE_UNIT_SLOT_INDEX)
function PAD.Storage()
	local K = Constants.GamepadActionBarConstants
	local reserved = K.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
	local ids = K.NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE
	return K.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR, ids, reserved, ids - reserved, K.NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
end
function UI.PadStorage(page, layer, button)
	local per, ids, reserved, stride, pages = PAD.Storage()
	if type(page) ~= "number" or type(layer) ~= "number" or type(button) ~= "number" then return nil end
	if page < 1 or page > pages or button < 1 or button > per or layer < 1 then return nil end
	local id = (layer - 1) * per + button
	if id > ids or (id >= PAD.RESERVED and id < PAD.RESERVED + reserved) then return nil end
	local first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
	return first + stride * (page - 1) + (id - 1) - (id >= PAD.RESERVED and reserved or 0)
end
function UI.PadSpotOf(slot)
	local per, _, reserved, stride, pages = PAD.Storage()
	if type(slot) ~= "number" then return nil end
	local offset = slot - C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
	if offset < 0 or offset >= stride * pages or offset % 1 ~= 0 then return nil end
	local id = offset % stride + 1
	if id >= PAD.RESERVED then id = id + reserved end
	return math.floor(offset / stride) + 1, math.floor((id - 1) / per) + 1, (id - 1) % per + 1
end
-- A stance's bar (the game's setting GamepadStanceBarOverride puts it over one bar of a page): its eight buttons are
-- kept after the three pages, one stance after another, by the stance's place (GetBonusBarOffset, from 1).
--   UI.PadStanceStorage(offset, button) -> slot, or nil
--   UI.PadStanceOf(slot) -> offset, button, or nil for a slot that isn't one of these
function UI.PadStanceStorage(offset, button)
	local per, _, _, stride, pages = PAD.Storage()
	local bars = Constants.GamepadActionBarConstants.NUM_GAMEPAD_STANCE_ACTION_BARS
	if type(offset) ~= "number" or type(button) ~= "number" then return nil end
	if offset < 1 or offset > bars or button < 1 or button > per then return nil end
	return C_GamepadUI.GetFirstGamepadActionStorageSlotIndex() + stride * pages + per * (offset - 1) + (button - 1)
end
function UI.PadStanceOf(slot)
	local per, _, _, stride, pages = PAD.Storage()
	if type(slot) ~= "number" then return nil end
	local offset = slot - C_GamepadUI.GetFirstGamepadActionStorageSlotIndex() - stride * pages
	if offset < 0 or offset >= per * Constants.GamepadActionBarConstants.NUM_GAMEPAD_STANCE_ACTION_BARS or offset % 1 ~= 0 then return nil end
	return math.floor(offset / per) + 1, offset % per + 1
end

-- (For the parts after this one.)
P.PAD = PAD
