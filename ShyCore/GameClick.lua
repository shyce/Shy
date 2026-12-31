-- Lets a button of ours open one of the game's windows without tainting it.
--
-- Calling the game's toggle (ToggleCharacter, ToggleTimeManager) from our code runs the window's scripts tainted.
-- They then error on secret values, and what they write stays tainted. So an invisible secure button (the "cover")
-- goes over our button, and clicking it presses the game's button for that window.
--
-- A cover is placed on UIParent by coordinates. Anchoring it to our widget would make the widget protected, and it
-- has to move and hide in combat. Covers can only be placed or changed out of combat.
--
--   Shy.GameClick.BUTTONS          name -> the game's button: its global name, or a function that returns it
--   Shy.GameClick.Button(what)     that button. `what` is a name in BUTTONS, a global name or a button. Nil if it
--                                  isn't loaded.
--   Shy.GameClick.Attrs(what)      the secure attributes that press it, or nil. The same table every time. A table of
--                                  attributes passed in comes back unchanged. A menu row takes them with SetSecure.
--   Shy.GameClick.Dress(widget, what, opts)   makes a left click on `widget` press it. `what` can also be a
--                                  function(widget) that returns one; it must return the same table each time.
--        opts.stay      keep a cover there all the time (the minimap's buttons), where combat leaves it. Returns the
--                       cover; cover:Fit() places it again. Without it, a cover is placed when the mouse enters the
--                       widget and removed when combat starts.
--        opts.drag      pass drags on to the widget (stay only)
--        opts.hidden    function(widget): true for no cover now (stay only)
--        opts.open      only open, never close: no cover while the window is up. True looks the window up in WINDOWS
--                       by `what`. Or give a window, its name, or function(widget) that returns true while it's up.
--        opts.before    function(widget): runs just before a left click presses the game's button (not with stay)
--
-- The widget's mouse scripts still run. Its OnClick is called with (widget, button, false, pressed), where
-- `pressed` means the cover pressed the game's button. If a left click comes without it (in combat, or the button
-- isn't there), don't call the game's toggle instead.

local UI = Shy.UI

local GC = {}
Shy.GameClick = GC

GC.BUTTONS = {
	character = "CharacterMicroButton", professions = "ProfessionMicroButton", spellbook = "SpellbookMicroButton",
	talents = "TalentMicroButton", legacy = "LegacyMicroButton", questlog = "QuestLogMicroButton",
	guild = "GuildMicroButton", groupfinder = "LFDMicroButton", collections = "CollectionsMicroButton",
	journal = "EJMicroButton", menu = "MainMenuMicroButton",
	clock = "TimeManagerClockButton",   -- loads on demand
	calendar = "GameTimeFrame",
	map = function() return MinimapCluster and MinimapCluster.ZoneTextButton end,
}

-- The window each one opens, for opts.open = true.
GC.WINDOWS = {
	character = "CharacterFrame", spellbook = "PlayerSpellsFrame", talents = "PlayerSpellsFrame",
	clock = "TimeManagerFrame", map = "WorldMapFrame",
}

-- Whether a window is up. Takes the forms opts.open does. False if it isn't loaded.
local function Up(window, widget)
	if type(window) == "function" then return window(widget) == true end
	if type(window) == "string" then window = _G[window] end
	return type(window) == "table" and type(window.IsShown) == "function" and window:IsShown() == true
end

local made = setmetatable({}, { __mode = "k" })    -- the game's button -> its attributes
local lefts = setmetatable({}, { __mode = "k" })   -- attributes -> the left button's version (Left)
local dressed = setmetatable({}, { __mode = "k" }) -- widgets without opts.stay

local function Frame(value)
	return type(value) == "table" and type(value.Click) == "function"
end

function GC.Button(what)
	if type(what) == "string" then
		local named = GC.BUTTONS[what]
		if type(named) == "function" then
			what = named()
		else
			what = _G[named or what]
		end
	end
	if not Frame(what) or (what.IsForbidden and what:IsForbidden()) then return nil end
	return what
end

function GC.Attrs(what)
	if type(what) == "table" and not Frame(what) then return what end
	local button = GC.Button(what)
	if not button then return nil end
	local attrs = made[button]
	if not attrs then
		attrs = { type = "click", clickbutton = button }
		made[button] = attrs
	end
	return attrs
end

-- Adds the "1" suffix, so only a left click does anything secure.
local function Left(attrs)
	if not attrs then return nil end
	local left = lefts[attrs]
	if not left then
		left = {}
		for key, value in pairs(attrs) do left[key:match("%d$") and key or key .. "1"] = value end
		lefts[attrs] = left
	end
	return left
end

-- Returns the attributes for the widget's cover, or nil if it shouldn't have one now.
local function Of(widget)
	local what = widget.shyGameClick
	if type(what) == "function" then what = what(widget) end
	local open = widget.shyGameClickOpen
	if open then
		if open == true then open = type(what) == "string" and GC.WINDOWS[what] end
		if open and Up(open, widget) then return nil end
	end
	return Left(GC.Attrs(what))
end

-- /shy gameclick's log while it's running, else nil.
local probe

local function Named(f)
	if type(f) ~= "table" then return tostring(f) end
	if f.IsForbidden and f:IsForbidden() then return "(walled off)" end
	return tostring((f.GetDebugName and f:GetDebugName()) or (f.GetName and f:GetName()) or f)
end

local function Note(text)
	if probe then probe.lines[#probe.lines + 1] = ("%.2f  %s"):format(GetTime() - probe.at, text) end
end

-- Passes a click on the cover to the widget's OnClick.
local function Heard(widget, button, cover)
	local pressed = button == "LeftButton" and cover:GetAttribute("type1") ~= nil
	if probe then Note(("cover clicked: %s %s on %s, pressed %s"):format(Named(cover), tostring(button), Named(widget), tostring(pressed))) end
	local fn = widget and widget:GetScript("OnClick")
	if fn then fn(widget, button, false, pressed) end
end

---------------------------------------------------------------------------
-- Covers placed on hover
---------------------------------------------------------------------------

-- Its strata is above the windows. In a window's strata, even at a higher level, the button under it still took
-- the click (seen in game). The cover gets every mouse button; widgets only expect these two.
local over = UI.SecureOver("ShyGameClick", { strata = "FULLSCREEN_DIALOG", level = 200, hover = Of, before = function(widget, button, cover)
	local fn = widget and widget.shyGameClickBefore
	if fn and button == "LeftButton" and cover:GetAttribute("type1") ~= nil then fn(widget) end
end, click = function(widget, button, cover)
	if button == "LeftButton" or button == "RightButton" then Heard(widget, button, cover) end
end })

local function Enter(widget)
	if InCombatLockdown() then return end
	local laid = over:Under(widget)
	if probe then Note(("mouse on %s: %s"):format(Named(widget), laid and ("laid " .. Named(laid)) or "none laid")) end
end

-- Catches a widget that got no OnEnter: a window that opened under a still mouse, or an OnEnter script replaced since.
local function Look()
	if InCombatLockdown() or (Shy.HUD and Shy.HUD.InHand()) then return end
	local foci = GetMouseFoci()
	for i = 1, #foci do
		if dressed[foci[i]] then return Enter(foci[i]) end
	end
end

local looking = false
local shownSoon, shownDue = {}, false
local function CheckShown()
	shownDue = false
	for w in pairs(shownSoon) do
		shownSoon[w] = nil
		if w:IsVisible() and w:IsMouseMotionFocus() then Enter(w) end
	end
end
local function OnWidgetShow(self)
	shownSoon[self] = true
	if not shownDue then
		shownDue = true
		C_Timer.After(0, CheckShown)
	end
end
local function Watch(widget)
	if not looking and Shy.Hover and Shy.Hover.OnCursor then
		looking = true
		Shy.Hover.OnCursor(Shy.Clocked("frame: a game click under the mouse", Look))
	end
	-- For a widget shown under a still mouse.
	widget:HookScript("OnShow", OnWidgetShow)
end

---------------------------------------------------------------------------
-- Covers that stay (opts.stay)
---------------------------------------------------------------------------

local FOLLOW = 0.25   -- seconds between position checks, since the widget can move
local stays = {}

local function Stay(widget, opts)
	-- It needs a name: the gamepad's A is bound to it by name (UI.SecureOverOf).
	local name = "ShyGameClickStay" .. (#stays + 1)
	local cover = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	UI.SecureCover(widget, cover, name)
	cover:RegisterForClicks("AnyUp", "AnyDown")
	-- Act on release, so starting a drag doesn't open the window.
	cover:SetAttribute("useOnKeyDown", false)
	if opts.drag then cover:RegisterForDrag("LeftButton") end
	cover:Hide()
	cover.set = {}
	local function Tell(script)
		return function(_, ...)
			local fn = widget:GetScript(script)
			if fn then fn(widget, ...) end
		end
	end
	cover:SetScript("OnEnter", Tell("OnEnter"))
	cover:SetScript("OnLeave", Tell("OnLeave"))
	cover:HookScript("OnMouseDown", Tell("OnMouseDown"))
	cover:HookScript("OnMouseUp", Tell("OnMouseUp"))
	if opts.drag then
		cover:SetScript("OnDragStart", Tell("OnDragStart"))
		cover:SetScript("OnDragStop", Tell("OnDragStop"))
	end
	cover:SetScript("PostClick", function(self, button, down)
		if not down and not UI.Pull.Dragged(widget) then Heard(widget, button, self) end
	end)

	local at = {}
	function cover:Fit()
		if InCombatLockdown() then return end
		local attrs = Of(widget)
		local left, bottom = widget:GetLeft(), widget:GetBottom()
		if not attrs or (opts.hidden and opts.hidden(widget)) or not (left and bottom and widget:IsVisible()) then
			self:Hide()
			return
		end
		if self.attrs ~= attrs then
			for key in pairs(self.set) do self:SetAttribute(key, nil) end
			wipe(self.set)
			for key, value in pairs(attrs) do
				self:SetAttribute(key, value)
				self.set[key] = true
			end
			self.attrs = attrs
		end
		local scale = widget:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local x, y, w, h = left * scale, bottom * scale, widget:GetWidth() * scale, widget:GetHeight() * scale
		local strata, level = widget:GetFrameStrata(), widget:GetFrameLevel() + 10
		if at.strata ~= strata then
			at.strata = strata
			self:SetFrameStrata(strata)
		end
		if at.level ~= level then
			at.level = level
			self:SetFrameLevel(level)
		end
		if not (at.x == x and at.y == y and at.w == w and at.h == h) then
			at.x, at.y, at.w, at.h = x, y, w, h
			self:ClearAllPoints()
			self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
			self:SetSize(w, h)
		end
		self:Show()
	end

	local Look = Shy.Clocked("frame: a game button's cover", function() cover:Fit() end)
	cover:SetScript("OnShow", function()
		if not cover.ticker then cover.ticker = C_Timer.NewTicker(FOLLOW, Look) end
		UI.SecureCoverMoved()
	end)
	cover:SetScript("OnHide", function()
		if cover.ticker then
			cover.ticker:Cancel()
			cover.ticker = nil
		end
		UI.SecureCoverMoved()
	end)
	stays[#stays + 1] = cover
	cover:Fit()
	return cover
end

-- Widgets may have moved in combat.
local afterFight = CreateFrame("Frame")
afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
afterFight:SetScript("OnEvent", function()
	for _, cover in ipairs(stays) do cover:Fit() end
end)

function GC.Dress(widget, what, opts)
	opts = opts or {}
	widget.shyGameClick, widget.shyGameClickOpen, widget.shyGameClickBefore = what, opts.open, opts.before
	if opts.stay then return Stay(widget, opts) end
	if not dressed[widget] then
		dressed[widget] = true
		widget:HookScript("OnEnter", Enter)
		Watch(widget)
	end
end

-- Returns the hover covers showing now.
function GC.Shown()
	return over:Shown()
end

---------------------------------------------------------------------------
-- /shy gameclick: a report for when a click doesn't open its window
---------------------------------------------------------------------------
-- After `rest` seconds it lists what's under the mouse, logs your clicks for `listen` more, then opens the report in a
-- box to copy.

local PROBE = { rest = 5, listen = 10 }
local heardGame = setmetatable({}, { __mode = "k" })   -- the game's buttons already hooked

local function Where(f)
	if type(f) ~= "table" or not f.GetFrameStrata then return Named(f) end
	local l, b, w, h = f:GetRect()
	local function N(v) return type(v) == "number" and not issecretvalue(v) and ("%.1f"):format(v) or "?" end
	return ("%s  %s/%s  at %s,%s  %sx%s  shown %s  seen %s  protected %s"):format(Named(f), tostring(f:GetFrameStrata()),
		tostring(f:GetFrameLevel()), N(l), N(b), N(w), N(h), tostring(f:IsShown()), tostring(f:IsVisible()), tostring(f:IsProtected()))
end

local function Buttons(lines)
	for _, what in ipairs({ "spellbook", "character" }) do
		local named = GC.BUTTONS[what]
		local b = GC.Button(what)
		if not b then
			lines[#lines + 1] = ("game button %s (%s): not there"):format(what, tostring(named))
		else
			lines[#lines + 1] = ("game button %s: %s  enabled %s  limits %s  state %s"):format(what, Where(b), tostring(b:IsEnabled()),
				tostring(b.HasAccessConstraints and b:HasAccessConstraints()), tostring(b:GetButtonState()))
			if not heardGame[b] then
				heardGame[b] = true
				b:HookScript("OnClick", function(self, button)
					Note(("game button %s clicked with %s"):format(Named(self), tostring(button)))
				end)
			end
		end
		local window = GC.WINDOWS[what]
		lines[#lines + 1] = ("  its window %s: up %s"):format(tostring(window), tostring(Up(window)))
	end
end

local function Under(lines)
	lines[#lines + 1] = "under the mouse:"
	for _, f in ipairs(GetMouseFoci() or {}) do lines[#lines + 1] = "  " .. Where(f) end
	local n = 0
	for widget in pairs(dressed) do
		n = n + 1
		if widget:IsVisible() then
			local attrs = Of(widget)
			lines[#lines + 1] = ("dressed %s: presses %s  mouse on it %s  motion focus %s"):format(Where(widget),
				attrs and Named(attrs.clickbutton1) or "nothing now", tostring(widget:IsMouseOver()), tostring(widget:IsMouseMotionFocus()))
		end
	end
	lines[#lines + 1] = ("dressed widgets: %d (the hidden ones not listed)"):format(n)
	for _, b in ipairs(over:Shown()) do
		lines[#lines + 1] = ("cover %s  type1 %s  presses %s  over %s"):format(Where(b), tostring(b:GetAttribute("type1")),
			Named(b:GetAttribute("clickbutton1")), Named(b.widget))
	end
	if #over:Shown() == 0 then lines[#lines + 1] = "no cover on the screen" end
end

local function Probe()
	if probe then return end
	probe = { lines = {}, at = GetTime() }
	local lines = probe.lines
	lines[#lines + 1] = ("game click  client %s  in a fight %s"):format(table.concat({ GetBuildInfo() }, " "), tostring(InCombatLockdown()))
	Buttons(lines)
	Shy.core:Print(("rest your mouse on the button. In %d seconds it reads what's under it, then click it."):format(PROBE.rest))
	C_Timer.After(PROBE.rest, function()
		Note("read:")
		Under(lines)
		Shy.core:Print(("click the button now. Listening for %d seconds."):format(PROBE.listen))
		C_Timer.After(PROBE.listen, function()
			Note("after the clicks:")
			Under(lines)
			Buttons(lines)
			local text = table.concat(lines, "\n")
			probe = nil
			UI.ShowCopyBox("Game click", text)
		end)
	end)
end

local commands = CreateFrame("Frame")
commands:RegisterEvent("PLAYER_LOGIN")
commands:SetScript("OnEvent", function()
	if Shy.Command then Shy.Command("gameclick", nil, Probe) end
end)
