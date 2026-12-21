-- Opening one of the game's windows from a click of ours, in the game's own hands. A toggle called from our code
-- (ToggleCharacter, ToggleTimeManager...) runs the window's scripts in our taint: a secret they read then throws
-- (the character window compares your health as it opens), and what they write stays tainted after. A press of the
-- game's own button for that window runs them as the game's. So a click of ours that opens one is made by a secure
-- button pressing the game's.
--
--   Shy.GameClick.BUTTONS          what -> the game's button that opens it (its name, or a function giving it)
--   Shy.GameClick.Button(what)     that button: a name in BUTTONS, a global name or the button. Nil while it isn't
--                                  there (its part not loaded yet)
--   Shy.GameClick.Attrs(what)      a secure button's attributes that press it: { type = "click", clickbutton = b }.
--                                  The same table while the button is the same; nil while there is none. A table of
--                                  attributes comes back as it is. A menu row takes them as they are (SetSecure)
--   Shy.GameClick.Dress(widget, what, opts)   a widget of ours whose left click presses it. what: as Attrs takes,
--                                  or function(widget) -> one (the same table while it stays the same)
--        A secure button lies over the widget, on UIParent by coordinates. It is never parented or anchored to the
--        widget: a frame a protected one hangs from turns protected too, and ours must move, size and hide in a fight.
--        Attributes and places are set only out of a fight.
--        (default)  laid as the mouse comes onto the widget and put away as a fight begins: nothing stale lies over
--                   a widget that moves in one (words that grow on a bar)
--        opts.stay  it stands while the widget shows, follows it out of a fight and stays put through one (the
--                   minimap's buttons). Returns it; cover:Fit() lays it again now
--        opts.drag  a drag from it is the widget's      opts.hidden(widget) -> true: none over it now (stay)
--        opts.open  it only opens: none lies over the widget while the game's window is up, so the click is the
--                   widget's alone (the game's buttons shut what is open). true: the window in WINDOWS for `what`;
--                   or a window, its name, or function(widget) -> true while it is up. Only read, never touched
--     The widget hears the mouse through it: hover, press, and its clicks as its own OnClick (left and right while
--     laid under the mouse, every one standing), called (widget, button, false, pressed). pressed: the game's button was pressed for this left click. A left click
--     that comes without it came where none lay (a fight, or no such button): never call the game's toggle then.

local UI = Shy.UI

local GC = {}
Shy.GameClick = GC

-- Each checked against the game's own files for this client.
GC.BUTTONS = {
	character = "CharacterMicroButton", professions = "ProfessionMicroButton", spellbook = "SpellbookMicroButton",
	talents = "TalentMicroButton", legacy = "LegacyMicroButton", questlog = "QuestLogMicroButton",
	guild = "GuildMicroButton", groupfinder = "LFDMicroButton", collections = "CollectionsMicroButton",
	journal = "EJMicroButton", menu = "MainMenuMicroButton",
	clock = "TimeManagerClockButton",   -- (its part loads with the minimap's clock)
	calendar = "GameTimeFrame",
	map = function() return MinimapCluster and MinimapCluster.ZoneTextButton end,
}

-- The window each one opens, where it is one frame: what opts.open = true reads.
GC.WINDOWS = {
	character = "CharacterFrame", spellbook = "PlayerSpellsFrame", talents = "PlayerSpellsFrame",
	clock = "TimeManagerFrame", map = "WorldMapFrame",
}

-- Whether a game window is up: a frame, its name, or a function(widget). (A part not loaded yet: shut.)
local function Up(window, widget)
	if type(window) == "function" then return window(widget) == true end
	if type(window) == "string" then window = _G[window] end
	return type(window) == "table" and type(window.IsShown) == "function" and window:IsShown() == true
end

local made = setmetatable({}, { __mode = "k" })    -- the game's button -> the attributes that press it
local lefts = setmetatable({}, { __mode = "k" })   -- attributes -> the same for the left button alone
local dressed = setmetatable({}, { __mode = "k" }) -- widget -> true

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

-- The left button's alone: a right click does nothing secure, and is the widget's.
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

-- What /shy gameclick heard while it listened (nil: it isn't listening).
local probe

local function Named(f)
	if type(f) ~= "table" then return tostring(f) end
	if f.IsForbidden and f:IsForbidden() then return "(walled off)" end
	return tostring((f.GetDebugName and f:GetDebugName()) or (f.GetName and f:GetName()) or f)
end

local function Note(text)
	if probe then probe.lines[#probe.lines + 1] = ("%.2f  %s"):format(GetTime() - probe.at, text) end
end

-- A click the cover took, told to the widget as its own.
local function Heard(widget, button, cover)
	local pressed = button == "LeftButton" and cover:GetAttribute("type1") ~= nil
	if probe then Note(("cover clicked: %s %s on %s, pressed %s"):format(Named(cover), tostring(button), Named(widget), tostring(pressed))) end
	local fn = widget and widget:GetScript("OnClick")
	if fn then fn(widget, button, false, pressed) end
end

---------------------------------------------------------------------------
-- Laid under the mouse
---------------------------------------------------------------------------

-- (Only the two buttons a widget of ours listens for: the cover hears every one.) It stands in a layer above the
-- windows: seen in game, one laid in a window's own layer, levels above it, still let the window's button take the
-- click. It is only ever where the mouse is on the widget, and goes as the mouse leaves.
local over = UI.SecureOver("ShyGameClick", { strata = "FULLSCREEN_DIALOG", level = 200, hover = Of, click = function(widget, button, cover)
	if button == "LeftButton" or button == "RightButton" then Heard(widget, button, cover) end
end })

local function Enter(widget)
	if InCombatLockdown() then return end
	local laid = over:Under(widget)
	if probe then Note(("mouse on %s: %s"):format(Named(widget), laid and ("laid " .. Named(laid)) or "none laid")) end
end

-- The mouse on a dressed widget it never came onto as the widget saw it (a window shown under a still mouse, its
-- OnEnter set again since): the cursor's own look lays one there too. Only on the widget the mouse is really on.
local function Look()
	if InCombatLockdown() or (Shy.HUD and Shy.HUD.InHand()) then return end
	-- (The game is asked once what the mouse is on, not each widget whether it is there.)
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
	-- (Shown under the mouse: laid at once, the mouse needn't move.)
	widget:HookScript("OnShow", OnWidgetShow)
end

---------------------------------------------------------------------------
-- Standing
---------------------------------------------------------------------------

local FOLLOW = 0.25   -- seconds between looks at where its widget is (the minimap can be dragged)
local stays = {}

local function Stay(widget, opts)
	-- (Named: a gamepad's A is bound to it by name while the pad is on its widget, UI.SecureOverOf.)
	local name = "ShyGameClickStay" .. (#stays + 1)
	local cover = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	UI.SecureCover(widget, cover, name)
	cover:RegisterForClicks("AnyUp", "AnyDown")
	-- (It acts as the mouse button is let go: a press that turns into a drag never opens the window.)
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
		-- (Looked at four times a second: only what changed is set.)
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

	-- (A look every FOLLOW while it stands, none between.)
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

-- A fight's end: every standing cover to where its widget now is.
local afterFight = CreateFrame("Frame")
afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
afterFight:SetScript("OnEvent", function()
	for _, cover in ipairs(stays) do cover:Fit() end
end)

function GC.Dress(widget, what, opts)
	opts = opts or {}
	widget.shyGameClick, widget.shyGameClickOpen = what, opts.open
	if opts.stay then return Stay(widget, opts) end
	if not dressed[widget] then
		dressed[widget] = true
		widget:HookScript("OnEnter", Enter)
		Watch(widget)
	end
end

-- The covers laid under the mouse, on the screen now (tests).
function GC.Shown()
	return over:Shown()
end

---------------------------------------------------------------------------
-- Finding faults: /shy gameclick
---------------------------------------------------------------------------
-- Rest the mouse on a button that opens a game window. After a few seconds it reads what lies under the mouse,
-- then hears your clicks for a few more, and shows it all to copy.

local PROBE = { rest = 5, listen = 10 }
local heardGame = setmetatable({}, { __mode = "k" })   -- the game's buttons it listens to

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
