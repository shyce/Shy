-- The map window. It holds the map view (View.Host), the breadcrumb, the button bar and the map menu.
--
-- Blizzard's map isn't changed, but only one of the two is open at a time. Bind points Blizzard's map and quest log
-- keys at our secure buttons. Those click Blizzard's close button first, because closing its map from addon code
-- would taint it. Then our window opens or closes.
--
--   Window.Set(on)          opens or closes it
--   Window.Shown()
--   Window.Toggle()         the quest list button in the map's corner, or nil
--   Window.Room()           -> box, body, top, pad: where the space under the header starts
--   Window.Box()            the window
--   Window.Tell(fn)         calls fn("shown"), fn("hidden") or fn("sized")

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local Window = {}
ns.Window = Window

local KEY = "ShyMapsWindowKey"
_G["BINDING_NAME_CLICK " .. KEY .. ":LeftButton"] = "Map window"
local QUEST_KEY = "ShyMapsQuestKey"   -- secure button for the quest log keys

local HEAD = UI.HEAD.window
local L = {
	least = { 520, 380 },     -- smallest size
	shape = 1.5,              -- width / height of the map art (1002 x 668)
	gap = 12,                 -- from the action bars and the screen's edges at the default size
	w = 1100, h = 680,        -- largest default size
	head = HEAD.line + HEAD.lip,   -- header height
	row = 30,                 -- the row under the header: breadcrumb, bar and menu
	plate = 22,               -- button size on the row. Same as TALL in Controls.lua.
	apart = 4,                -- between buttons. Same as SLOT_GAP in Controls.lua.
	pad = 6,                  -- around the map
	nav = 34,                 -- height of the strip that holds the breadcrumb
	bar = 11,                 -- the bar's offset from the strip. Same as BAR_X and -BAR_Y in Controls.lua.
	home = 3,                 -- version of Home. Raise it to reset everyone's saved size and position.
	corner = 10,              -- the quest list button, in from the map's corner. Same as INSET in Controls.lua.
}
L.inset = (L.row - L.plate) / 2   -- centers a button in the row

local box, well, strip
local told = {}

local function GameShown()
	local map = rawget(_G, "WorldMapFrame")
	return map ~= nil and map:IsShown() == true
end

local function Say(what)
	for _, fn in ipairs(told) do
		local ok, err = pcall(fn, what)
		if not ok then geterrorhandler()(err) end
	end
end

function Window.Tell(fn) told[#told + 1] = fn end

-- Gamepad navigation has to let go before the hide, or Blizzard's cleanup runs inside our call and gets tainted.
local function Close()
	UI.PadLetGo(box)
	box:Hide()
end

-- Grows a rect to include the horizontal action bars that overlap it vertically. Takes and returns left, bottom,
-- right, top in UIParent units. Bars with a secret rect are skipped.
local function Bars(left, bottom, right, top)
	local unit = UIParent:GetEffectiveScale()
	for _, listed in ipairs(Shy.Bars.List()) do
		local bar = listed.kind == "action" and listed.frame
		if bar and bar:IsVisible() then
			local ok, l, b, r, t, k = pcall(function() return bar:GetLeft(), bar:GetBottom(), bar:GetRight(), bar:GetTop(), bar:GetEffectiveScale() end)
			if ok and l and not (issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) or issecretvalue(k)) then
				k = k / unit
				l, b, r, t = l * k, b * k, r * k, t * k
				if r - l >= t - b and b < top and t > bottom then
					left, bottom, right, top = math.min(left, l), math.min(bottom, b), math.max(right, r), math.max(top, t)
				end
			end
		end
	end
	return left, bottom, right, top
end

-- Returns the default width, height and anchor. The window and the quest list beside it are centered together.
--
-- With ShyDock, it sits above the action bars, chat and the damage meter (Roof), and it's just wide enough for the
-- map to fill its height.
local function Home()
	local quest = Shy.addons.Quest
	local beside = quest and quest.QuestListRoom and quest:QuestListRoom() or 0
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local left, bottom, width, height = Shy.Console.Housing()
	if not (left and width and width > 0) then
		local w = math.min(L.w, wide - 2 * L.gap - beside)
		local h = math.min(L.h, tall - 2 * L.gap)
		return math.floor(w), math.floor(h), { "CENTER", "CENTER", -math.floor(beside / 2), 0 }
	end
	local _, _, _, t = Bars(left, bottom, left + width, bottom + height)
	local roof = Shy.Console.Roof() or 0
	local foot = math.max(t, roof) + L.gap
	local h = math.max(L.least[2], math.min(L.h, tall - foot - L.gap))
	local map = h - L.head - L.row - L.pad   -- height left for the map
	local w = math.max(L.least[1], math.min(L.w, wide - 2 * L.gap - beside, map * L.shape + 2 * L.pad))
	return math.floor(w), math.floor(h), { "BOTTOM", "BOTTOMLEFT", math.floor((wide - beside) / 2), math.floor(foot) }
end

local function Make()
	if box then return box end
	local w, h, point = Home()
	box = UI.Window({
		id = "shymaps.window",
		name = "ShyMapsWindow",
		title = "Map",
		width = w, height = h,
		point = point,
		shown = function() return false end,
		grip = { flow = true, min = L.least },
		strata = "HIGH",
		maximize = true,
		portrait = false,   -- the native look would draw one over the row
		fold = true,
		head = { size = "window", icon = T.mark, title = "Map" },
	})
	-- Drops a size and position saved before the default last changed.
	if (T.db.windowHome or 0) < L.home then
		T.db.windowHome = L.home
		Shy.HUD.Forget(box, true)
	end
	-- The body is the area inside the look's border art.
	local body = UI.Body(box)
	local top = -L.head
	-- Dark background behind the row.
	local band = box:CreateTexture(nil, "BACKGROUND", nil, 2)
	band:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, top)
	band:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", -L.pad, top - L.row)
	band:SetColorTexture(0, 0, 0, 0.85)
	-- The menu button, at the right end of the row.
	local plate = CreateFrame("Frame", nil, box)
	plate:SetSize(L.plate, L.plate)
	plate:SetPoint("TOPRIGHT", body, "TOPRIGHT", -L.pad, top - L.inset)
	plate:SetFrameLevel(ns.View.Level("PIN_FRAME_LEVEL_TOPMOST") + 200)
	UI.Skin(plate, C.bgHot)
	local menu = CreateFrame("Button", nil, plate)
	menu:SetAllPoints()
	menu.glyph = menu:CreateTexture(nil, "ARTWORK")
	UI.Mipped(menu.glyph, Shy.MEDIA .. "GlyphFunnel")
	menu.glyph:SetSize(12, 12)
	menu.glyph:SetPoint("CENTER")
	UI.Tint(menu.glyph, C.text)
	UI.Press(menu, { fill = C.bgHot, bare = true, sink = { menu.glyph } })
	menu:SetScript("OnClick", function(self) UI.DropMenu(self, function(root) T:MapMenu(root) end) end)
	-- Nav.lua fills this strip with the breadcrumb. Controls.lua anchors the bar L.bar past its top right corner, which
	-- puts the bar just left of the menu button.
	strip = CreateFrame("Frame", nil, box)
	strip:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, top - L.inset + L.bar)
	strip:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(L.pad + L.plate + L.apart + L.bar), top - L.inset + L.bar)
	strip:SetHeight(L.nav)
	-- The well is the area the map fills.
	well = CreateFrame("Frame", nil, box)
	well:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, top - L.row)
	well:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -L.pad, L.pad)
	Window.Dock()
	box:HookScript("OnShow", function()
		ns.View.Host({ box = box, well = well, strip = strip })
		local quest = Shy.addons.Quest
		if quest and quest.QuestListFollow then quest:QuestListFollow(true) end
		Window.Dock()
		Say("shown")
	end)
	box:HookScript("OnHide", function()
		ns.View.Host(nil)
		local quest = Shy.addons.Quest
		if quest and quest.QuestListFollow then quest:QuestListFollow(false) end
		-- It may have closed while faded (Fade).
		box:SetAlpha(1)
		if box.flat then
			box.flat = false
			box:SetIsFrameBuffer(false)
		end
		Say("hidden")
	end)
	box:HookScript("OnSizeChanged", function() Say("sized") end)
	Window.PadKeys(box)
	Shy.HUD.SetScale(box, T.db.windowScale or 1)
	return box
end

-- Gamepad buttons. X does what a right-click does, and Y does what clicking your coordinates does. A nil text turns a button
-- off: on the dungeon side the map is hidden, and the journal has other actions on these buttons (DungeonWindow.lua).
-- These would still apply there while the pad is on the title bar or on no control.
local function OnWorld(text)
	return function()
		if ns.Sides and ns.Sides.Now() == "dungeons" then return nil end
		if type(text) == "function" then return text() end
		return text
	end
end
local function PadZoom(dir) return function() ns.View.ZoomAt(ns.View.WHEEL ^ dir, true) end end
function Window.PadKeys(frame)
	UI.PadAction(frame, "LB", { pair = "Zoom", text = OnWorld("Out"), run = PadZoom(-1) })
	UI.PadAction(frame, "RB", { pair = "Zoom", text = OnWorld("In"), run = PadZoom(1) })
	UI.PadAction(frame, "X", { text = OnWorld(function() return ns.Nav.CanOut() and "Back" or nil end),
		run = function() ns.Nav.Click("RightButton") end })
	UI.PadAction(frame, "Y", { text = OnWorld("Me"), run = function() if ns.FindMe then ns.FindMe() end end })
end

-- Built a while after login, so the first opening is quick.
if ns.Ahead then ns.Ahead(function() Make() end) end

function Window.Shown() return box ~= nil and box:IsShown() end

-- Returns the quest list button, or nil. It doesn't toggle anything.
function Window.Toggle() return box and box.questToggle or nil end

-- Returns the window, its body, the header's height and the padding around the map, or nil before the window is built.
function Window.Room()
	if not box then return nil end
	return box, UI.Body(box), L.head, L.pad
end

-- Use this when you only need the window. Room calls UI.Body, which can move the body.
function Window.Box() return box end

function Window.Set(on)
	if not T.db.on then return end
	if on then
		Make():Show()
		box:Raise()
	elseif box then
		Close()
	end
end

-- The quest log key opens the map with your quests beside it, and closes both on the next press. If only the map is
-- open, it adds the quests. `opening` is true when Blizzard's map was open, so ours always opens.
local function QuestKey(opening)
	local quest = Shy.addons.Quest
	if not (quest and quest.QuestList) then return Window.Set(opening or not Window.Shown()) end
	if opening or not Window.Shown() then
		Window.Set(true)
		quest:QuestList(true)
	elseif quest:QuestListShown() then
		Window.Set(false)
	else
		quest:QuestList(true)
	end
end
-- Makes a secure button that clicks Blizzard's close button (set in Arm), then calls after(was).
local was = false   -- Blizzard's map was open before the click
local function Key(name, after)
	local key = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	key:RegisterForClicks("AnyUp")
	key:SetAttribute("type", "click")
	key:SetAttribute("useOnKeyDown", false)
	key:Hide()
	key:SetScript("PreClick", function() was = GameShown() end)
	key:SetScript("PostClick", function()
		after(was)
		was = false
	end)
	return key
end
local key = Key(KEY, function(open) Window.Set(open or not Window.Shown()) end)
local questKey = Key(QUEST_KEY, QuestKey)
-- Covers the quest log button on the micro menu, so clicking it does the same as the key.
local questCover = Key(nil, QuestKey)
questCover:SetScript("OnEnter", function(self)
	local micro = rawget(_G, "QuestLogMicroButton")
	if micro then micro:LockHighlight() end
	UI.Tip(self, MicroButtonTooltipText(QUESTLOG_BUTTON, "TOGGLEQUESTLOG"))
end)
questCover:SetScript("OnLeave", function(self)
	local micro = rawget(_G, "QuestLogMicroButton")
	if micro then micro:UnlockHighlight() end
	UI.TipHide(self)
end)

-- Points the secure buttons at Blizzard's close button, once its map has loaded and you're out of combat.
local armed = false
local Cover
local function Arm()
	if armed or InCombatLockdown() then return end
	local map = rawget(_G, "WorldMapFrame")
	local close = map and type(map.BorderFrame) == "table" and map.BorderFrame.CloseButton
	if type(close) ~= "table" then return end
	key:SetAttribute("clickbutton", close)
	questKey:SetAttribute("clickbutton", close)
	questCover:SetAttribute("clickbutton", close)
	armed = true
	Cover(questCover.want)
end

-- Shows or hides the micro menu cover. It's secure, so only call this out of combat. `want` is kept for when Arm runs.
function Cover(on)
	questCover.want = on
	local micro = rawget(_G, "QuestLogMicroButton")
	if not micro then return end
	if on and armed then
		questCover:ClearAllPoints()
		questCover:SetAllPoints(micro)
		questCover:SetFrameStrata(micro:GetFrameStrata())
		questCover:SetFrameLevel(micro:GetFrameLevel() + 5)
		questCover:Show()
	else
		questCover:Hide()
		micro:UnlockHighlight()
	end
end

-- Closes our window when Blizzard's map opens some other way.
local function Watch()
	local map = rawget(_G, "WorldMapFrame")
	if not map or Window.watching then return end
	Window.watching = true
	map:HookScript("OnShow", function()
		if Window.Shown() then Close() end
	end)
	Arm()
end

-- The gamepad's radial menu clicks the quest log button directly, past our cover, and opens Blizzard's map. Out of
-- combat, this closes that map again and opens ours instead. The close waits a frame, so the map is made invisible
-- until then.
local wheeled
local function Wheel()
	local micro = rawget(_G, "QuestLogMicroButton")
	if wheeled or not micro then return end
	wheeled = true
	local ours   -- our window was open before the click
	micro:HookScript("PreClick", function() ours = Window.Shown() end)
	micro:HookScript("PostClick", function()
		-- PadNote writes to the gamepad log.
		if InCombatLockdown() then return UI.PadNote("map wheel: in a fight, the game's map kept") end
		if not T.db.on then return end
		local map = rawget(_G, "WorldMapFrame")
		if not map then return end
		map:SetAlpha(0)
		C_Timer.After(0, function()
			local close = map:IsShown() and type(map.BorderFrame) == "table" and map.BorderFrame.CloseButton
			if close and not InCombatLockdown() then
				close:Click()
				if not ours then QuestKey(true) end
			end
			map:SetAlpha(1)
			UI.PadNote(("map wheel: game's map %s, ours %s"):format(map:IsShown() and "still up" or "closed",
				Window.Shown() and "up" or "shut"))
		end)
	end)
end
local watch = Watch
function Watch() watch() Wheel() end

-- Fades the window while you move, like Blizzard's map (its mapFade setting), unless the mouse is on it. If you open
-- it while moving, it stays solid until you stop and start again. Blizzard's does the same.
local FADE = { least = 0.5, speed = 4 }
local fader = CreateFrame("Frame")
-- Draws the window into one image before fading it. The map tiles overlap slightly, so without this every overlap
-- would show as a line.
local function Flat(on)
	if box.flat == on then return end
	box.flat = on
	box:SetIsFrameBuffer(on)
end
local Fade = Shy.Clocked("map window: fade", function(_, dt)
	if not (box and box:IsShown()) then
		fader:SetScript("OnUpdate", nil)
		return
	end
	local want = (IsPlayerMoving() and GetCVarBool("mapFade") and not box:IsMouseOver()) and FADE.least or 1
	local now = box:GetAlpha()
	if math.abs(now - want) < 0.01 then
		box:SetAlpha(want)
		Flat(want < 1)
		if want == 1 and not IsPlayerMoving() then fader:SetScript("OnUpdate", nil) end
		return
	end
	Flat(true)
	box:SetAlpha(now + (want - now) * math.min(1, dt * FADE.speed))
end)
fader:RegisterEvent("PLAYER_STARTED_MOVING")
fader:RegisterEvent("PLAYER_STOPPED_MOVING")
fader:SetScript("OnEvent", function()
	if box and box:IsShown() then fader:SetScript("OnUpdate", Fade) end
end)

local bound, pending = "", false   -- the keys last bound, and whether Bind has to wait for combat to end
-- Makes the quest list button the first time ShyQuest is on, and shows it while it stays on.
function Window.Dock()
	if not box then return end
	local quest = Shy.addons.Quest
	if not box.questToggle and quest and quest.QuestList then
		local toggle = CreateFrame("Button", nil, box)
		toggle:SetSize(L.plate, L.plate)
		toggle:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -L.corner, L.corner)
		toggle:SetFrameLevel(ns.View.Level("PIN_FRAME_LEVEL_TOPMOST") + 200)
		UI.Skin(toggle, C.bgHot)
		toggle.glyph = toggle:CreateTexture(nil, "ARTWORK")
		UI.Mipped(toggle.glyph, Shy.Skin.GLYPH.caret)
		toggle.glyph:SetSize(12, 12)
		toggle.glyph:SetPoint("CENTER")
		UI.Tint(toggle.glyph, C.text)
		UI.Press(toggle, { fill = C.bgHot, sink = { toggle.glyph } })
		-- Points right while the list is closed, left while it's open.
		function toggle:Point()
			self.glyph:SetRotation(quest:QuestListShown() and -math.pi / 2 or math.pi / 2)
		end
		toggle:SetScript("OnClick", function(self)
			quest:QuestList()
			self:Point()
		end)
		box.questToggle = toggle
		Shy:On("SHY_QUEST_LIST", function() toggle:Point() end)
	end
	local toggle = box.questToggle
	if not toggle then return end
	toggle:SetShown(quest ~= nil and quest.QuestList ~= nil)
	if toggle:IsShown() then toggle:Point() end
	if ns.PlacePanel then ns.PlacePanel() end
end

-- Points Blizzard's map and quest log keys at our secure buttons. This fires UPDATE_BINDINGS, which calls Bind again,
-- so `bound` stops it when the keys haven't changed.
local function Bind()
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = false
	local on = T.db and T.db.on
	local quest = Shy.addons.Quest
	local maps = on and { GetBindingKey("TOGGLEWORLDMAP") } or {}
	local ours = on and quest and quest.QuestList and true or false
	local log = ours and { GetBindingKey("TOGGLEQUESTLOG") } or {}
	Cover(ours)
	local said = table.concat(maps, " ") .. "|" .. table.concat(log, " ")
	if said == bound then return end
	bound = said
	ClearOverrideBindings(key)
	for _, each in ipairs(maps) do SetOverrideBindingClick(key, false, each, KEY, "LeftButton") end
	for _, each in ipairs(log) do SetOverrideBindingClick(key, false, each, QUEST_KEY, "LeftButton") end
end
Window.Bind = Bind

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
Shy.Entered(events)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UPDATE_BINDINGS")
events:SetScript("OnEvent", function(_, event)
	Watch()
	Arm()
	if event == "PLAYER_LOGIN" or event == "UPDATE_BINDINGS" or (event == "PLAYER_REGEN_ENABLED" and pending) then Bind() end
end)

-- One of our addons was turned on or off.
local function Again()
	Bind()
	Window.Dock()
end
Shy:On("SHY_JOINED", Again)
Shy:On("SHY_SLEPT", Again)


ns.OnApply(function()
	if not T.db.on and Window.Shown() then Close() end
	if box and math.abs(box:GetScale() - (T.db.windowScale or 1)) > 0.001 then Shy.HUD.SetScale(box, T.db.windowScale or 1) end
	Bind()
end)
