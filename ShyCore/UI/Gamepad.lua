-- Part of Shy.UI: lets a gamepad use our frames. UI.lua lists all the parts.
--
-- In the game's gamepad mode, its navigation (SmartNavigation) moves from control to control on frames handed to its
-- frame manager (GamepadMode.FrameControlsManager). "The pad" below means that navigation. Outside gamepad mode, PAD.Keys
-- does a simpler version for windows.

local _, ns = ...
local P = ns.ui
local UI = Shy.UI

-- What we may touch without taint, always out of combat:
--   - The manager's FrameShown, FrameHidden and popup functions, and the ignore marks. The game makes them safe to call.
--   - SmartNavigationCloseHandler, CloseButton and OnSmartNavClick on our frames. The game reads them securely.
-- Never set the manager's flags on a frame of ours (skipGamepadAutoFocus, dismissOnUnfocus, useCustomNavigation...).
-- It reads those directly, which taints its key bindings, and then the game blocks the gamepad keys
-- (SetPreferredGamepadInteractTarget).
--
-- A `first` or `to` below is a control, or a function that returns one.
--   UI.PadOn()                     whether the game is in gamepad mode
--   UI.PadShow(frame, popup, first)  hands over a frame that just showed and moves the pad to it. When a popup closes,
--                                  the pad returns to the frame before it. False in combat or outside gamepad mode
--   UI.PadHide(frame)              takes it back. In combat this waits for the end of the fight
--   UI.PadHideSoon(frame)          for OnHide scripts: does it a frame later
--   UI.PadLetGo(frame)             call before our code hides a frame. Takes back it and any frame inside it
--   UI.PadFirst(frame, first)      sets where the pad starts on a frame, and moves it there if it's shown. Nil: the
--                                  first control in reading order
--   UI.PadFirstOf(frame)           where that is now
--   UI.PadStart(frame)             the first control in reading order, or one set by PadFirst on a page inside the frame.
--                                  Skips the title bar
--   UI.PadAim(frame, to)           moves the pad to `to`, next frame. frame: ours, or the game window ours sits in
--   UI.PadCard(card, first, close) hands over a card whenever it shows. B calls close()
--   UI.PadWindow(frame, close)     the same for a frame that is a window but isn't made by UI.Window
--   UI.PadFocus(frame)             gives the pad to one of the game's frames
--   UI.PadSkip(frame, skip, all)   makes the pad pass over a frame. all: and everything on it
--   UI.PadStop(frame)              makes the pad stop on a frame that has no click, such as a row with a tooltip
--   UI.PadAt()                     the control the pad is on, or nil
--   UI.PadNavPress()               whether A would be pressed by the navigation instead of by the player. Things that
--                                  need a real click or key, like a search, must wait for one
--   UI.PadEdge(fn)                 fn(direction) runs when the pad is pushed past the last control ("LEFT", "UP"...).
--                                  Return true if you used it. If nobody does, the pad moves on to the window docked
--                                  on that side
--   UI.PadGo(frame, to)            moves the pad to one of our windows, next frame. Nil `to`: where it starts
--   UI.PadTo(frame, to)            moves the pad to `to` in the window that `frame` is in, next frame. Does nothing unless
--                                  that window was handed over
--   UI.PadPiece(frame, opts)       lets the View button reach a HUD piece
--   UI.PadAsk(card, opts)          the same for a card with a question, such as a ready check. View goes there first
--   UI.PadQuiet(fn, ...)           runs fn. Windows it opens don't take the pad from the one that has it
--   UI.PadShortcut(key, ours, theirs)  points one of the game's HUD shortcuts at our frame
--   UI.WindowIn(box, frame), UI.WindowOut(box)   puts our window inside one of the game's, or takes it out again
--   UI.PadInstead(theirs, ours)    replaces a game window that has built-in gamepad controls
--   UI.PadStorage(page, layer, button), UI.PadSpotOf(slot)   a gamepad bar button to its action slot, and back
--   UI.PadStanceStorage(offset, button), UI.PadStanceOf(slot)   the same for a stance bar

-- shown: the frames handed over, each "frame" or "popup". owed: those to take back after combat. skip and all: PadSkip.
-- ROW: controls whose tops are this close count as one row.
local PAD ={ shown = {}, owed = {}, skip = setmetatable({}, { __mode = "k" }), all = setmetatable({}, { __mode = "k" }),
	first = setmetatable({}, { __mode = "k" }), edges = {}, ROW = 6, NONE = {} }
function UI.PadOn()
	return GamepadMode ~= nil and GamepadMode.FrameControlsManager ~= nil and InputUtil ~= nil
		and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() == true
end
-- Whether the navigation would stop on f. Follows the game's SmartNavigation_CanFocusFrame.
function PAD.Stop(f)
	if not (f:IsObjectType("Button") or f:IsObjectType("EditBox") or f:GetScript("OnMouseUp") or f:GetScript("OnMouseDown")) then
		return false
	end
	local w, h = f:GetSize()
	return w > 4 and h > 4 and f:GetTop() ~= nil
end
-- Whether a frame is shown. False for one that can't be read, like an aura button while auras are secret.
function PAD.Seen(f)
	if not Shy.CanReach(f) then return false end
	local shown = f:IsShown()
	return not issecretvalue(shown) and shown
end
function PAD.Stops(frame, list)
	for _, each in ipairs({ frame:GetChildren() }) do
		if PAD.Seen(each) and not PAD.all[each] then
			if not PAD.skip[each] and PAD.Stop(each) then list[#list + 1] = each end
			PAD.Stops(each, list)
		end
	end
	return list
end
-- Whether f is in the title bar. The pad never starts there, but can move up to it.
function PAD.InHead(f, head, frame)
	while f and f ~= frame do
		if f == head then return true end
		f = f:GetParent()
	end
	return false
end
-- Returns the first control that a shown child, such as a page, set with UI.PadFirst.
function PAD.Named(frame)
	for _, each in ipairs({ frame:GetChildren() }) do
		if PAD.Seen(each) then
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
-- Moves the pad to `first`, or to where the frame starts.
function PAD.Target(frame, first)
	UI.PadAim(frame, function() return PAD.shown[frame] and (first or PAD.First(frame)) or nil end)
end
-- Waits a frame because a frame that just showed isn't laid out yet. A control that isn't visible then is tried again for
-- PAD.TRIES frames. A newer aim at the same frame replaces an older one that is still trying.
PAD.TRIES = 5
PAD.aims = setmetatable({}, { __mode = "k" })   -- frame -> the number of its newest aim
function UI.PadAim(frame, to)
	if not UI.PadOn() then return end
	local this = (PAD.aims[frame] or 0) + 1
	PAD.aims[frame] = this
	local tries = 0
	local function Try()
		if PAD.aims[frame] ~= this or InCombatLockdown() then return end
		if not (SmartNavigation and SmartNavigation.SetTargetButtonForFrame) then return end
		local at = to
		if type(at) == "function" then at = at() end
		if at and at:IsVisible() then
			SmartNavigation:SetTargetButtonForFrame(frame, at)
			if UI.PadAt() == at and UI.PadFootNow then UI.PadFootNow() end
			return
		end
		tries = tries + 1
		if tries < PAD.TRIES and frame:IsVisible() then C_Timer.After(0, Try) end
	end
	C_Timer.After(0, Try)
end
function UI.PadFirst(frame, first)
	PAD.first[frame] = first
	if PAD.shown[frame] and UI.PadOn() then PAD.Target(frame) end
end
function UI.PadFirstOf(frame) return PAD.First(frame) end
-- Jump hints: button icons at a window's bottom edge. View marks the window it takes you back to from the world. LT and RT
-- mark the previous and next window. The manager calls ShowFocusJumpHint and so on securely, so our windows
-- define those methods and show our icons.
PAD.HINTS = { FocusJumpHint = "PADBACK", LeftJumpHint = "PADLTRIGGER", RightJumpHint = "PADRTRIGGER" }
-- The icon's size, whatever the window's scale, and its center's distance from the bottom edge.
PAD.HINT, PAD.HINT_Y = 24, -4
PAD.hinted = setmetatable({}, { __mode = "k" })   -- frame -> { [hint] = its icon }
-- The frame whose bottom edge the hints sit on (opts.foot in UI.PadPiece).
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
-- For our window inside a game window (UI.WindowIn): shows our hints when the game shows hints, and hides the game's.
PAD.mirrored = setmetatable({}, { __mode = "k" })
function PAD.Mirror(theirs, ours)
	-- Only hooks functions the window has itself. Hooking an inherited one would add a field to the game's window.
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

-- Hands over a frame without moving the pad to it. The triggers go there. Returns false when no window has the pad: the
-- manager would then count the interface as focused with nothing focused in it.
function PAD.List(frame)
	if not UI.PadOn() or InCombatLockdown() then return false end
	local manager = GamepadMode.FrameControlsManager
	local list = rawget(manager, "shownFrames")
	if not manager.isUIFocused or type(list) ~= "table" or #list == 0 then return false end
	PAD.owed[frame] = nil
	if PAD.shown[frame] then return true end
	PAD.Settle()
	PAD.Hinted(frame)
	PAD.shown[frame] = "frame"
	manager:FrameShown(frame, false, false)   -- isPopup, shouldFocusFrame
	PAD.Target(frame)   -- only where the pad will start: it stays where it is
	PAD.Listen()
	if PAD.FootWake then PAD.FootWake() end
	return true
end
function UI.PadQuiet(fn, ...)
	local was = PAD.quiet
	PAD.quiet = true
	local ok, err = pcall(fn, ...)
	PAD.quiet = was
	if not ok then geterrorhandler()(err) end
end
function UI.PadShow(frame, popup, first)
	if not UI.PadOn() or InCombatLockdown() then return false end
	if PAD.quiet and not popup and PAD.List(frame) then return true end
	PAD.Settle()
	PAD.Hinted(frame)
	local manager = GamepadMode.FrameControlsManager
	PAD.owed[frame] = nil
	PAD.shown[frame] = popup and "popup" or "frame"
	if popup then manager:HandlePopupShown(frame) else manager:FrameShown(frame) end
	PAD.Target(frame, first)
	PAD.Listen()
	if PAD.FootWake then PAD.FootWake() end   -- UI\Footer.lua
	C_Timer.After(0.5, function() PAD.Keep("up") end)
	return true
end
-- A log for finding faults: ShyCoreDB.padKept has the last few UI.PadAudit reports, taken as frames are handed over and
-- taken back.
PAD.KEPT = 6
-- Adds a line of text to that log. Only in gamepad mode.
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
-- FrameShown only focuses a frame the manager doesn't have yet, so one it has is taken back first. Returns whether the
-- frame has the pad: false in combat, outside gamepad mode, or when it isn't visible.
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
	-- B closes the card, so the pad doesn't need to stop on the ×.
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
-- Takes a frame back from the manager. The hide functions need securecallfunction: called from tainted code, their cleanup
-- of the gamepad bars' interact target is blocked.
local clean = securecallfunction or function(f, ...) return f(...) end
function PAD.Release(frame, popup)
	local manager = GamepadMode.FrameControlsManager
	clean(popup and manager.HandlePopupHide or manager.FrameHidden, manager, frame)
	-- The manager won't hide the hints of a frame it no longer has, and a HUD piece stays on screen.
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
-- For OnHide scripts. The hide may be running tainted, which would block the manager's cleanup, so this waits a frame and
-- checks that the frame is still hidden.
function UI.PadHideSoon(frame)
	if not PAD.shown[frame] then return end
	C_Timer.After(0, function()
		if not frame:IsVisible() then UI.PadHide(frame) end
	end)
end
-- Call before hiding a frame from our code. If the navigation is still on it, its cleanup runs inside our hide, tainted, and
-- the game blocks it (SetPreferredGamepadInteractTarget).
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
-- The View button. The game's View only reaches frames the manager has. When it has none, we bind View to a button of
-- ours that hands over a window the manager missed (one opened in combat or before login), or else the first HUD piece.
PAD.view = CreateFrame("Frame")
-- The newest open window the manager doesn't have.
function PAD.Unlisted()
	for i = #PAD.open, 1, -1 do
		local box = PAD.open[i]
		if not PAD.shown[box] and not PAD.within[box] and box:IsVisible() then return box end
	end
end
-- The card with a question for you (UI.PadAsk), or nil.
function PAD.Asking()
	for frame in pairs(PAD.asks) do
		local can = PAD.reach[frame].can
		if frame:IsVisible() and (not can or can()) then return frame end
	end
end
function PAD.ViewTarget()
	return PAD.Asking() or PAD.Unlisted() or PAD.Reachable()[1]
end
function PAD.ViewButton()
	local b = PAD.viewButton
	if b then return b end
	b = CreateFrame("Button", "ShyPadView", UIParent)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function()
		local box = PAD.ViewTarget()
		if box and PAD.shown[box] then
			UI.PadFocus(box)   -- FrameShown does nothing for a frame the manager already has
			PAD.Target(box)
		elseif box then
			UI.PadShow(box)
		end
		PAD.ViewCheck()
	end)
	PAD.viewButton = b
	return b
end
PAD.viewMarks = { on = setmetatable({}, { __mode = "k" }), now = {} }   -- frames showing View's hint, and those that should
-- Binds or unbinds View, and shows its hint on everything it can reach.
function PAD.ViewCheck()
	if InCombatLockdown() then return end
	local manager = UI.PadOn() and PAD.settled and GamepadMode.FrameControlsManager
	local list = manager and rawget(manager, "shownFrames")
	local none = type(list) ~= "table" or #list == 0
	local ask = manager and PAD.Asking() or nil
	local target
	if manager and manager.isUIFocused then
		if ask then PAD.List(ask) end
	elseif manager then
		target = ask or (none and PAD.ViewTarget()) or nil
	end
	local want = target ~= nil
	local marks = PAD.viewMarks
	wipe(marks.now)
	if target then
		marks.now[target] = true
		if none then
			for _, piece in ipairs(PAD.Reachable()) do marks.now[piece] = true end
		end
	end
	-- With windows open and the pad in the world, the game marks the window View goes back to. A question comes before it,
	-- so its mark is hidden until you've answered.
	local back = manager and not manager.isUIFocused and not none and rawget(manager, "focusedFrame") or nil
	if ask and back and back ~= ask and PAD.hinted[back] then
		PAD.Hint(back, "FocusJumpHint", false)
		marks.away = back
	elseif marks.away then
		if marks.away == back then PAD.Hint(back, "FocusJumpHint", true) end
		marks.away = nil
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
		PAD.Hint(frame, "FocusJumpHint", true)   -- even if it's on already: the piece may have moved or changed scale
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
-- UI.PadSkip calls made in combat or outside gamepad mode: frame -> "all", "frame" or "none". PAD.Settle applies them.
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
-- On our buttons (P.NavClick, UI\Buttons.lua) A is bound to the button, so it's a real press. Menu rows aren't bound.
-- With the mouse on the control, assume a real click.
function UI.PadNavPress()
	local at = UI.PadAt()
	if not (at and at:IsVisible()) then return false end
	if rawget(at, "OnSmartNavClick") == P.NavClick and rawget(at, "item") == nil then return false end
	return not at:IsMouseOver()
end
function UI.PadEdge(fn)
	PAD.edges[#PAD.edges + 1] = fn
	PAD.Listen()   -- UI.PadShow does this too, but a window inside a game window never goes through it
end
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
-- The navigation stops on any frame with a mouse script, even an empty one.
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
function UI.PadTo(frame, to)
	while frame and not PAD.shown[frame] do frame = frame:GetParent() end
	if frame then UI.PadAim(frame, to) end
end

-- Moving between docked windows. Pushed past a window's last control, the pad goes to the nearest window on that side of the
-- same docked group (Shy.HUD), onto the control nearest to where it was. Not from a menu, a confirmation or a popup.

-- Returns the HUD box a frame is or sits in, or nil. boxes: a set of all HUD boxes.
function PAD.BoxOf(frame, boxes)
	while frame do
		if boxes[frame] then return frame end
		frame = frame:GetParent()
	end
end
-- Returns the set of boxes docked to start's box, directly or through others, and the set of all boxes. Nil if `start`
-- isn't in a HUD box.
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
-- Returns how far `r` is from `from` in a direction, and how far it is sideways from the point (x, y). Nil if it isn't on
-- that side. Rects are { left, bottom, width, height } on the screen. Being on that side means past from's middle, not its
-- edge, because docked windows can overlap a little.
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
	-- x, y: the middle of the control the pad is on, or of the window.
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
	-- Picks the control nearest the edge it enters by (`into`) and level with x, y (`side`).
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
-- PAD.settled turns true two seconds after login. Windows that open before then (because they were open last time) aren't
-- handed over, or they'd take the pad as you log in. View reaches them.
PAD.watch = CreateFrame("Frame")
PAD.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
PAD.watch:RegisterEvent("PLAYER_ENTERING_WORLD")
PAD.watch:RegisterEvent("PLAYER_LOGIN")
PAD.watch:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_DISABLED" then
		-- The last chance to give View back. Bindings can't change in combat.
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
		if type(ShyCoreDB) == "table" then ShyCoreDB.padChat = nil end   -- an old saved log
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		self:UnregisterEvent(event)
		C_Timer.After(2, function()
			PAD.settled = true
			PAD.ViewCheck()
		end)
		return
	end
	for frame in pairs(PAD.owed) do
		if frame:IsVisible() then PAD.owed[frame] = nil else UI.PadHide(frame) end
	end
	PAD.ViewCheck()   -- for windows opened in combat
end)
PAD.watch:RegisterEvent("PLAYER_REGEN_DISABLED")

-- The sweep: takes hidden frames off the manager's list. It keeps a frame that was hidden along with its parent, since that
-- runs no FrameHidden. While any frame is listed, the game blocks A and the d-pad in the world: no jumping or talking. The
-- triggers stop at the hidden frame too.
-- A frame has to be hidden in two checks in a row. Checks only run after something changed (PAD.SweepSoon), and never in
-- combat.
PAD.SWEEP = 0.5
function PAD.SweepSoon()
	if PAD.sweepDue then return end
	PAD.sweepDue = true
	C_Timer.After(PAD.SWEEP, PAD.Sweep)
end
function PAD.Sweep()
	PAD.sweepDue = nil
	PAD.SweepList()
	PAD.ViewCheck()
end
function PAD.SweepList()
	local manager = UI.PadOn() and not InCombatLockdown() and GamepadMode.FrameControlsManager
	local list = manager and rawget(manager, "shownFrames")
	-- With the whole interface hidden (Alt-Z, a cinematic), nothing is really gone.
	if type(list) ~= "table" or #list == 0 or not UIParent:IsVisible() then
		PAD.hidden = nil
		return
	end
	local was, now, gone = PAD.hidden, nil, nil
	for _, frame in ipairs(list) do
		-- IsVisible, not IsShown: some of the game's windows are kept shown under a hidden parent while ours replaces them.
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
	for _, frame in ipairs(gone or PAD.NONE) do
		PAD.shown[frame], PAD.owed[frame] = nil, nil
		UI.PadNote("let go of a frame gone unsaid: " .. tostring(frame:GetName() or frame))
		PAD.Release(frame)
	end
	if now then PAD.SweepSoon() end
end
-- Checks after the game shows or hides a window too. SweepSoon runs later, so nothing of ours runs inside the game's code.
if EventRegistry and EventRegistry.RegisterCallback then
	local function Soon() if UI.PadOn() then PAD.SweepSoon() end end
	for _, event in ipairs({ "UIParentPanelManager.ShowUIPanel", "UIParentPanelManager.HideUIPanel", "UIParentPanelManager.ForcePanelHide" }) do
		EventRegistry:RegisterCallback(event, Soon, PAD)
	end
end

-- The report for /shy pad: the state of the navigation, its manager and the key bindings. "secure" means the game wrote a
-- value; "ours" means it's tainted by an addon, and the game will block what reads it.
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
		Say("navigation fields:", "activeInfo", Secure(nav, "activeInfo"), "currentButton", Secure(nav, "currentButton"))
		local info = rawget(nav, "activeInfo")
		if type(info) == "table" then Say("its panel's buttons:", Secure(info, "buttonGroups")) end
	end
	local fcm = GamepadMode and GamepadMode.FrameControlsManager
	if fcm then
		local shown = {}
		for i, frame in ipairs(fcm.shownFrames or {}) do shown[i] = Name(frame) end
		Say("frames:", table.concat(shown, ", "), "| focused:", Name(fcm.focusedFrame), "| UI focused:", tostring(fcm.isUIFocused),
			"| suspended:", Name(fcm.topSuspendedFrame))
		Say("manager fields:", "focusedFrame", Secure(fcm, "focusedFrame"), "isUIFocused", Secure(fcm, "isUIFocused"),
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

-- Gamepad for our windows (PAD.Window). In gamepad mode a window is handed to the game's navigation when it opens. With a
-- gamepad on but not in that mode, PAD.Keys works the newest window: the d-pad or left stick moves a focus ring to the
-- nearest control that way, or changes a slider. A clicks, B closes. Off in combat, where key propagation is locked.
PAD.DIR = { PADDUP = "UP", PADLSTICKUP = "UP", PADDDOWN = "DOWN", PADLSTICKDOWN = "DOWN",
	PADDLEFT = "LEFT", PADLSTICKLEFT = "LEFT", PADDRIGHT = "RIGHT", PADLSTICKRIGHT = "RIGHT" }
-- open: the shown windows, oldest first. closes: window -> its close function; without one, the navigation presses the
-- window's CloseButton. windows: all of them.
PAD.open, PAD.closes, PAD.windows = {}, setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function PAD.Collect(frame, list)
	for _, each in ipairs({ frame:GetChildren() }) do
		if PAD.Seen(each) then
			local kind = each:IsObjectType("Button") or each:IsObjectType("Slider") or each:IsObjectType("EditBox")
			if kind and each:IsMouseEnabled() and each:GetCenter() and each:GetWidth() > 4 and each:GetHeight() > 4 then
				list[#list + 1] = each
			end
			PAD.Collect(each, list)
		end
	end
	return list
end
-- What B does: closes an open menu or confirmation, else the window. Returns false when it couldn't, and the navigation then
-- presses the window's CloseButton securely. That's for windows with a secure × and protected windows in combat.
function PAD.Back(box)
	if UI.MenuOwner() then
		UI.CloseMenu()
		return true
	end
	if UI.ConfirmOf() then
		UI.ConfirmClose()
		return true
	end
	-- On a HUD piece, B only leaves it.
	if PAD.pieces[box] and UI.PadOn() then
		UI.PadHide(box)
		return true
	end
	local close = PAD.closes[box]
	if not close or (InCombatLockdown() and box:IsProtected()) then
		local x = box.head and box.head.close
		if type(x) == "table" and x.Click and rawget(box, "CloseButton") == nil then box.CloseButton = x end
		return false
	end
	close()
	return true
end
-- Turns PAD.Keys on or off.
function PAD.Hear()
	if InCombatLockdown() then return end
	local on = #PAD.open > 0 and not UI.PadOn() and C_GamePad ~= nil and C_GamePad.IsEnabled() == true
	if not (on or PAD.keys) then return end
	PAD.Keys():EnableGamePadButton(on)
end
-- Puts the ring and arrow on a control and runs its OnEnter. Nil hides them.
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
	local top = CreateFrame("Frame")   -- a separate frame, because a window's textures draw below its children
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
			-- Starts on the topmost control, then the leftmost.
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
-- UI.WindowIn(box, frame): puts our window inside the game's, such as the flight master's or the mail. The game hands over its
-- own window, and ours is navigated as part of it. Handed over too, ours would be a second stop for the triggers, and the
-- manager would keep it after the game's window closed.
-- Fires "SHY_WINDOW_IN" (box, frame). The box becomes a child of the frame, so the frame's scale applies to it too.
PAD.within = setmetatable({}, { __mode = "k" })    -- our windows inside one
PAD.dressed = setmetatable({}, { __mode = "k" })   -- the game's window -> ours
function UI.WindowIn(box, frame)
	PAD.within[box] = true
	PAD.dressed[frame] = box
	PAD.Mirror(frame, box)
	box:SetParent(frame)
	if PAD.shown[box] then UI.PadHide(box) end
	Shy:Fire("SHY_WINDOW_IN", box, frame)
end
-- Returns our window inside this game window, shown or not, or nil.
function UI.WindowInside(frame) return PAD.dressed[frame] end
function UI.WindowOut(box)
	PAD.within[box] = nil
	for frame, ours in pairs(PAD.dressed) do
		if ours == box then PAD.dressed[frame] = nil end
	end
	box:SetParent(UIParent)
end
-- UI.PadInstead(theirs, ours): for a game window with built-in gamepad controls, like the talents. They'd still act on the
-- game's buttons if ours sat inside it. So the game's window is taken back, which turns its controls off, and ours is handed
-- over. Ours borrows the game's CloseButton, so B still closes the game's window securely (FOOT.ArmB in UI\Footer.lua).
-- Call it when the game's window opens, and with nil for `theirs` when ours closes.
PAD.instead = setmetatable({}, { __mode = "k" })   -- ours -> { theirs = , close = the CloseButton it had before }
function UI.PadInstead(theirs, ours)
	local was = PAD.instead[ours]
	if not theirs then
		if was then
			PAD.instead[ours] = nil
			ours.CloseButton = was.close
			-- The game's window is still open, so it gets the pad back.
			if was.theirs:IsShown() and UI.PadOn() and not InCombatLockdown() then
				GamepadMode.FrameControlsManager:FrameShown(was.theirs)
			end
		end
		return
	end
	if not UI.PadOn() or InCombatLockdown() then return end
	if not was then PAD.instead[ours] = { theirs = theirs, close = rawget(ours, "CloseButton") } end
	ours.CloseButton = rawget(theirs, "CloseButton")
	-- Next frame, because the game focuses its window while opening it.
	C_Timer.After(0, function()
		local now = PAD.instead[ours]
		if InCombatLockdown() or not UI.PadOn() or not (now and now.theirs == theirs and theirs:IsShown() and ours:IsVisible()) then
			return
		end
		PAD.Release(theirs)
		UI.PadShow(ours)
	end)
end
function PAD.Opened(box)
	-- B closes the window, so the pad doesn't need to stop on the ×.
	local x = box.head and box.head.close
	if type(x) == "table" and x.GetObjectType then UI.PadSkip(x, true) end
	-- A HUD piece never takes the pad by itself.
	if PAD.pieces[box] then
		if UI.PadOn() then PAD.SweepSoon() end   -- binds View to reach it
		return
	end
	if PAD.settled and not PAD.within[box] then UI.PadShow(box) end
	PAD.Drop(box)
	PAD.open[#PAD.open + 1] = box
	PAD.Hear()
end
function PAD.Closed(box)
	-- OnHide also runs when a parent hides. The navigation gives it up either way, but the window only counts as closed when it
	-- was hidden itself.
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
PAD.pieces = setmetatable({}, { __mode = "k" })   -- the HUD pieces
PAD.reach = setmetatable({}, { __mode = "k" })    -- the HUD pieces View can reach -> their opts (UI.PadPiece)
PAD.asks = setmetatable({}, { __mode = "k" })     -- those of them with a question (UI.PadAsk)
-- Sets up the gamepad for a window. piece: true for a HUD piece with a window's title bar, like the farm card. Those show
-- by themselves, so they don't take the pad. View reaches them, and B leaves them without closing them.
function PAD.Window(box, close, piece)
	PAD.closes[box] = type(close) == "function" and close or nil
	PAD.pieces[box] = piece and true or nil
	if piece then PAD.reach[box] = PAD.reach[box] or {} end
	-- UI.Head and UI.Window both call this for the same window.
	if PAD.windows[box] then return end
	PAD.windows[box] = true
	box.SmartNavigationCloseHandler = function() return PAD.Back(box) end
	box:HookScript("OnShow", PAD.Opened)
	box:HookScript("OnHide", PAD.Closed)
	if box:IsShown() then PAD.Opened(box) end
end
function UI.PadWindow(frame, close) PAD.Window(frame, close) end

-- UI.PadPiece(frame, opts): lets View reach a HUD piece. With no window open, View goes to the first piece, then the next one,
-- and after the last back to the game. B goes back to the game too. The order is left to right, and top to bottom in a
-- column.
--   opts.first   where the pad starts (see UI.PadFirst)
--   opts.can     function() -> whether it can be reached now. Without it, whenever it's visible. Call UI.PadPiece again when
--                the answer changes.
--   opts.foot    the frame whose bottom edge the hints sit on, or function(frame) -> one. The piece itself if nil or hidden
PAD.COLUMN = 120   -- the screen is cut into columns this wide; a piece belongs to the one its center is in
function UI.PadPiece(frame, opts)
	opts = opts or {}
	local was = PAD.reach[frame]
	PAD.reach[frame], PAD.pieces[frame] = opts, true
	if opts.first then UI.PadFirst(frame, opts.first) end
	if UI.PadOn() then PAD.SweepSoon() end   -- binds View to reach it
	if PAD.shown[frame] and opts.can and not opts.can() then UI.PadHide(frame) end
	if PAD.windows[frame] then
		-- UI.Head may have opened it as a window already.
		PAD.Drop(frame)
		PAD.Hear()
	end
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
-- UI.PadAsk(card, opts): for a card that asks you something while you play. Like the game's cards, it never takes the pad by
-- itself, or a press meant for the world could answer it. View goes to it before any piece. With a window open, the
-- triggers go to it. opts are UI.PadPiece's. Call it again when the answer of opts.can changes, before you hide the
-- controls the pad may be on.
function UI.PadAsk(card, opts)
	PAD.asks[card] = true
	UI.PadPiece(card, opts)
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
		if PAD.asks[a] ~= PAD.asks[b] then return PAD.asks[a] == true end
		local pa, pb = at[a], at[b]
		if pa[1] ~= pb[1] then return pa[1] < pb[1] end
		return pa[2] > pb[2]
	end)
	return list
end
-- Returns the piece View goes to after `from`, or nil after the last.
function PAD.NextPiece(from)
	local list = PAD.Reachable()
	for i, frame in ipairs(list) do
		if frame == from then return list[i + 1] end
	end
	return list[1] ~= from and list[1] or nil
end
-- View pressed on a piece.
function PAD.Onward(from)
	if InCombatLockdown() or not UI.PadOn() then return end
	local nxt = PAD.NextPiece(from)
	UI.PadHide(from)
	if nxt then UI.PadShow(nxt) end
end

-- UI.PadShortcut(key, ours, theirs): with both shoulder buttons held, d-pad up goes to the game's quest tracker and Y to its
-- buffs. Where our frame has replaced the game's, this sends the pad to ours instead, right after the game's press.
--   key      "QUESTS" or "BUFFS"
--   ours     a frame, or function() -> the one showing now. Nil leaves the shortcut to the game
--   theirs   a list of the game's frames that ours replaces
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
	-- One press can get here twice, from the button's hook and from the frame's.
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
	-- The main menu's wheel (View Buffs) goes to the same frames through their SetGamepadFocus, so that's hooked too. Only
	-- where the frame has the function itself: hooking an inherited one would add a field to it.
	s.heard = s.heard or {}
	for _, frame in ipairs(s.theirs) do
		if not s.heard[frame] and type(rawget(frame, "SetGamepadFocus")) == "function" then
			s.heard[frame] = true
			hooksecurefunc(frame, "SetGamepadFocus", function() PAD.Shortcut(key, true) end)
		end
	end
	-- The gamepad bars may not be loaded yet.
	if not PAD.HookShortcuts() and not PAD.waitingBars then
		PAD.waitingBars = true
		EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadActionBars", PAD.HookShortcuts)
	end
end

-- The action slots behind the gamepad bars, for PickupAction, PlaceAction and GetActionInfo. Computed the way the game does
-- it, without reading the bars, so it works outside gamepad mode too. It doesn't know about a stance or possess bar that's
-- replacing one right now.
--   page    1 to 3
--   layer   1 no trigger, 2 LT, 3 RT, 4 LT + RT (the game's top, left, right and bottom bars)
--   button  1 d-pad left, 2 up, 3 right, 4 down, 5 face left, 6 top, 7 right, 8 bottom
-- The face buttons without a trigger (Interact, Inspect, Back, Jump) belong to the game and have no slot.
--   UI.PadStorage(page, layer, button) -> slot, or nil
--   UI.PadSpotOf(slot) -> page, layer, button, or nil
PAD.RESERVED = 5             -- the first of those face buttons (the game's FIRST_RESERVED_PAGE_UNIT_SLOT_INDEX)
-- Returns: buttons per layer, button ids per page, how many of them are reserved, slots per page, number of pages.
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
-- Stance bars replace one bar of a page (the GamepadStanceBarOverride setting). Their slots come after the three pages.
--   offset  the stance's number, from GetBonusBarOffset (starts at 1)
--   UI.PadStanceStorage(offset, button) -> slot, or nil
--   UI.PadStanceOf(slot) -> offset, button, or nil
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

P.PAD = PAD
