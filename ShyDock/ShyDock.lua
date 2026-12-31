-- ShyDock lays out the whole screen: action bars, chat, damage meter, cooldown manager and everything around them.
--
-- Names used throughout the addon:
--   housing   the frame behind the bottom action bars
--   wings     chat and the damage meter, left and right of the bars. The roof is their top edge
--   racks     the frames behind the two side bars
--   cockpit   the cooldown manager under your character. The plate is its background
--   deck      the panel that holds the quest guide and group status
--
-- Files:
--   Console.lua   sizes and positions of each layout, as pure math
--   Bars.lua      places ShyBars' bars
--   Housing.lua   the housing and the gryphons
--   Slab.lua      the stone background some looks draw behind the game's bottom row
--   Rack.lua      the racks
--   PetBar.lua    the frames behind the pet and stance bars
--   Cockpit.lua   draws the cockpit
--   Fight.lua     the ability cost and mana regen marks on the cockpit's power bar
--   Layout.lua    writes the Edit Mode layout, and plans the cockpit
--   Vessel.lua    names of the cockpit's sizes and sides
--   Parts.lua     the planned screen as a list of rectangles
--   Deck.lua      the deck
--   Arrange.lua   places the HUD boxes while a layout is in use
--   Drawers.lua   the menu and side bars that tuck away
--   Auras.lua     buffs and debuffs beside the minimap
--   Extras.lua    the extra ability button and encounter bar
--   Move.lua      Edit Mode for the cockpit
--   Pieces.lua    the cockpit's parts: taking them out and putting them back
--   NextSwing.lua, Coatings.lua   generated spell data
--   Swing.lua     the swing timer
--   Meter.lua     places the damage meter while no layout is in use
--   Offer.lua, Picker.lua   setup's pages
--   Grow.lua      offers another bar when you outgrow yours
--   Pad.lua       the gamepad screen
--   Update.lua    offers an older layout the changes of a new release
--   Preview.lua   the drawings of each layout
--
-- ShyDockDB is account-wide. ShyDockCharDB is per character, because Edit Mode's active layout is too.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyDock\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Dock",
	category = "interface",
	icon = MEDIA .. "ShyDock",
	smallIcon = MEDIA .. "ShyDockSmall",
	savedVariables = "ShyDockDB",
	-- What a shared setup code includes. `mine` is never changed by someone else's code.
	share = { console = "housing gryphons arrange deck blades cockpitFollow swing cooldownsInCombat menuDrawer joined cooldowns utility "
		.. "trackedBuffs trackedBars display barsSide cockpitScale cockpitPlate rowOrder", places = "cockpit", mine = "cockpitX",
		range = { cockpit = { 0, 100 }, cockpitScale = { 0.75, 1.5 } }, items = { barsSide = { "left", "right" }, rowOrder = { "cooldowns", "utility" } } },
	-- cockpit: its top edge, as a percent of the screen's height. cockpitX: its center, in units from the screen's.
	-- cockpitFollow: use the theme's background opacity. Off: solid.
	-- cockpitPlate: draw the background behind the cooldown manager and the tracked bars.
	-- rowOrder: the cooldown row on top, "cooldowns" (essential) or "utility".
	-- cooldownsInCombat: the essential and utility rows only show in combat.
	-- joined: the tracked bars (classic layouts only) and the pings are attached to the cockpit.
	-- cooldowns, utility, trackedBuffs, trackedBars: rows of the game's cooldown manager. display: the personal
	-- resource display. L.Switch turns these on and off.
	-- gryphons: only matters on our layouts. Anywhere else they follow Edit Mode's setting.
	--
	-- Saved without a default:
	-- gryphonsAsked: the player chose the gryphons, so picking a layout doesn't turn them off.
	-- swingWas, swingEditWas, editShownWas: game settings we changed, to put back later (Swing.lua, Move.lua).
	defaults = { housing = false, gryphons = true, arrange = true, deck = true, blades = true, cockpit = 36, cockpitX = 0,
		cockpitFollow = true, swing = false, cooldownsInCombat = true, menuDrawer = true,
		cockpitScale = 0.85, cockpitPlate = true, rowOrder = "cooldowns", barsSide = "left", joined = false, cooldowns = true, utility = true, trackedBuffs = true, trackedBars = true, display = false },
	-- For characters set up before these were settings, when both were always on.
	before = { housing = true, swing = true },
	-- Flags of the one-time updates to old saves (T:Once).
	keep = { frameWithTheme = true, frameBack = true, swingRetake = true, vesselSmall = true },
})
ns.T = T

-- ShyBars turned on mid-session: place its bars without a reload.
T:With("ShyBars", nil, function()
	if ns.Arrange and ns.Arrange.Soon then ns.Arrange.Soon("bars") end
end)

-- Saved per character:
-- loose: cockpit pieces moved off it, in Pieces.lua or Edit Mode.
-- shown: each cooldown row's visibility before "in combat only" changed it. seen: a row's last size on screen.
-- meterHad: the damage meter was already on before setup, so it's left alone. meterPlaced: the player asked us to
-- place it anyway. meterAcross: line it up with chat.
-- preset: the game layout our cooldown manager was added to.
-- style, size: the layout and its size. grow: offer more bars as you learn abilities. asked: the last offer made.
local CHAR_DEFAULTS = { placed = {}, loose = {}, shown = {}, seen = {} }

local started   -- logged in
local unsaved   -- this character had no ShyDockCharDB: its first time with this addon
local served    -- every file's Start has run. T:Apply does nothing before that

-- Background colors, for UI.SetFill.
function ns.Graphite()
	local c = Shy.UI.colors.hud
	return c[1], c[2], c[3], c[4]
end

function ns.CockpitGraphite()
	local c = Shy.UI.colors.hud
	return c[1], c[2], c[3], T.db.cockpitFollow and c[4] or 1
end

-- Whether the player moved or docked this box. If so, layouts leave it alone and keep no room for it.
function ns.Placed(box)
	return Shy.HUD.IsPlaced(box) or Shy.HUD.DockedByHand(box) ~= nil
end

-- Whether a SHY_BARS message is only a page change, so nothing needs measuring again.
function ns.Paged(what)
	return type(what) == "table" and what.slots == true and not (what.list or what.shown or what.grid or what.switched)
end

local left   -- went back to the game's UI (Shy.Leave): no housing or racks until a reload
function ns.Left() return left == true end

-- Whether the gryphons are on. After leaving we still draw them where the game's are missing until a reload.
function ns.Gryphons()
	if left then return not ns.Layout.CapsHidden() end
	return T.db.gryphons ~= false
end

-- Turns the gryphons on or off. Returns whether that changed anything. The caller lays the bars out again to fit them.
-- `asked`: the player chose this, so picking a layout won't undo it.
function ns.SetGryphons(on, asked)
	on = on and true or false
	if asked then T.db.gryphonsAsked = true end
	if ns.Gryphons() == on then return false end
	T.db.gryphons = on
	if started then ns.Housing.Apply() end
	Shy.Settings.Refresh()
	return true
end

-- Turns the gryphons off when a new layout is picked, unless the player chose them. Returns whether they went off.
function ns.GryphonsOff(style)
	if T.db.gryphonsAsked or not ns.Gryphons() then return false end
	if ns.Layout.IsActive() and style == ns.Layout.Style() then return false end
	return ns.SetGryphons(false)
end

-- Whether the housing is drawn.
function ns.Housed()
	-- A look that keeps the game's art uses the game's bar background instead. Our layouts hide that background and
	-- ShyBars' bars never had it, so those still need the housing.
	return T.db.housing == true and not left
		and (not Shy.UI.LookGameArt() or ns.Layout.IsActive() or (ns.Bars ~= nil and ns.Bars.Ours()))
end

-- Whether the side bars get racks. ShySkin's themed bars get them even without the housing.
function ns.Racked()
	if ns.Housed() then return true end
	if left or Shy.UI.LookGameArt() then return false end
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.Dressed ~= nil and skin:Dressed("bars") == true
end

-- Theme changes. A color change only recolors the housings and gryphons. A new look also moves things, because its borders
-- have another width. All of that happens in the frame of the switch, after the other listeners have changed the look:
-- spread over several frames with Shy.Turns, like the painting of icons, the bars would visibly shift.
local gameArt      -- the last look kept the game's art
local worn = {}    -- the look, its stamp and the layout plan at the last change
local function RedoOptions()
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.Vessel and ns.Vessel.Refresh then ns.Vessel.Refresh() end
end

Shy:After("SHY_THEME", function()
	if not started then return end
	local Theme = Shy.Theme
	local look, stamp = Theme.Look(), Theme.LookStamp()
	local same = worn.look == look and worn.stamp == stamp
	worn.look, worn.stamp = look, stamp
	local now = Shy.UI.LookGameArt() == true
	if gameArt ~= nil and now ~= gameArt then
		gameArt = now
		if not served then return end
		ns.Housing.Apply()
		ns.Rack.Apply()
		if ns.PetBar then ns.PetBar.Apply() end
		ns.Cockpit.Apply()
		if ns.Swing then ns.Swing.Apply() end
		ns.Arrange.Apply("settings")
		if ns.Drawers then ns.Drawers.Apply() end
		if ns.Meter then ns.Meter.Soon() end
		ns.Layout.Rehouse()
		Shy.Turns.Do(RedoOptions, "dock.options", Shy.Turns.RANK.late)
		return
	end
	gameArt = now
	local L = ns.Layout
	local g = L.IsActive() and L.Plan() or false
	local planned = g == worn.g
	worn.g = g
	if same and planned then return ns.Housing.Recolor() end
	ns.Housing.Apply()
	if not planned and g then ns.Arrange.Apply("look") end
	ns.Move.Now()
	L.Rehouse()
end)

function T:Apply()
	if not served then return end
	ns.Housing.Apply()
	ns.Rack.Apply()
	if ns.PetBar then ns.PetBar.Apply() end
	ns.Cockpit.Apply()
	if ns.Swing then ns.Swing.Apply() end
	if ns.Meter then ns.Meter.Apply() end
	ns.Arrange.Apply("settings")
	if ns.Drawers then ns.Drawers.Apply() end
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.Vessel and ns.Vessel.Refresh then ns.Vessel.Refresh() end
end

-- The next few are for setup's Start page (ShyCore's Features.lua).

-- Our cooldown manager in place of the game's, with or without one of our layouts. Applies live while setup is open.
function T:Plated()
	return ns.Layout.Plated()
end
function T:Plate(on)
	local L = ns.Layout
	local live = Shy.Setup ~= nil and Shy.Setup.IsOpen ~= nil and Shy.Setup.IsOpen()
	if ns.Pad then ns.Pad.Picked(on) end
	if on then
		if L.Plated() then return true end
		return L.Report(L.PlateUp({ live = live }))
	end
	return L.PlateDown({ live = live })
end

-- Our swing timer in place of the game's. Without our cooldown manager to hold it, it's a loose piece.
function T:SwingOwned()
	return T.db.swing == true and (ns.Layout.Plated() or (ns.char ~= nil and ns.char.loose.swing == true))
end
function T:OwnSwing(on)
	on = on and true or false
	if ns.char and not ns.Layout.Plated() then ns.char.loose.swing = on or nil end
	Shy.Settings.Change("Dock", "swing", on)
	if ns.Swing then ns.Swing.Apply() end
end

-- The damage meter placed opposite chat while no layout of ours is in use.
function T:MeterPlaced()
	return ns.char ~= nil and ns.char.meterPlaced == true
end
function T:PlaceMeter(on)
	if not ns.char then return end
	ns.char.meterPlaced = on and true or nil
	if on then ns.char.meterAcross = true end
	if ns.Meter then ns.Meter.Apply() end
end

-- Whether Meter.lua has the damage meter in its place now.
function T:MeterHomed()
	return ns.Meter ~= nil and ns.Meter.Homed()
end

-- Lets another addon color the swing bar or draw on it. See Swing.lua for a module's fields.
function T:AddSwingModule(module)
	return ns.Swing.Add(module)
end

-- The answers behind ShyCore's Shy.Console, documented there. Wrapped in functions because the files that define these
-- methods load after this one.
Shy.Console.Provide(T, {
	Active = function() return T:ConsoleActive() == true end,
	Fixed = function() return T:ConsoleActive() == true and ns.Places.Holds() end,
	NewPlaces = function() return ns.char ~= nil and ns.char.newPlaces == true end,
	Housing = function() return T:HousingRect() end,
	Roof = function() return T:Roof() end,
	WingEdges = function() return T:WingEdges() end,
	Seam = function() return T:Seam() end,
	Reach = function() return T:Reach() end,
	UnderSpan = function() return T:UnderSpan() end,
	UnderNest = function(tall) return T:UnderNest(tall) end,
	UnderWidth = function() return T:UnderWidth() end,
	UnderFitsGame = function() return T:UnderFitsGame() end,
	Cockpit = function() return T:Cockpit() end,
	CockpitHolds = function(key) return T:CockpitHolds(key) == true end,
	CockpitCast = function() return T:CockpitCast() end,
	BarsHousing = function() return T:BarsHousing() end,
	StripBays = function() return T:StripBays() end,
	PiecesOut = function() if ns.char and ns.Pieces then return ns.Pieces.Out() end end,
	TakeOut = function(keys) if ns.char and ns.Pieces then ns.Pieces.TakeOut(keys) end end,
	CockpitWing = function(out, rider) return T:CockpitWing(out, rider) end,
	Exit = function() if ns.Extras then return ns.Extras.Exit() end end,
	MapLow = function() return T:MapLow() == true end,
	MapMiddle = function() return T:MapMiddle() == true end,
	MeterRows = function() return T:MeterRows() end,
	ChatHome = function() return T:ChatHome() end,
	Character = function() return T:Character() end,
	UnitHomes = function() return T:UnitHomes() end,
	GroupRoom = function() return T:GroupRoom() end,
	BossRoom = function() return T:BossRoom() end,
	PartyRoom = function() return T:PartyRoom() end,
	DeckHeader = function() return T:DeckHeader() end,
	SideBars = function() return T:SideBars() end,
	Layout = function() return T:Layout() end,
	GameLayout = function() return ns.Layout.OnGame() end,
	PanelPlace = function() return T:PanelPlace() end,
	LayoutFits = function(style) return T:LayoutFits(style) end,
	LayoutName = function(style) return T:LayoutName(style) end,
	SetLayout = function(style, size, grow, words) return T:SetLayout(style, size, grow, words) end,
	LayoutBack = function() return T:LayoutBack() end,
	Plated = function() return T:Plated() == true end,
	Plate = function(on) return T:Plate(on) end,
	SwingOwned = function() return T:SwingOwned() == true end,
	OwnSwing = function(on) return T:OwnSwing(on) end,
	MeterPlaced = function() return T:MeterPlaced() == true end,
	PlaceMeter = function(on) return T:PlaceMeter(on) end,
	MeterHomed = function() return T:MeterHomed() == true end,
	AddSwingModule = function(module) return T:AddSwingModule(module) end,
})

function T:OnLoad()
	unsaved = ShyDockCharDB == nil
	ShyDockCharDB = Shy.MergeDefaults(ShyDockCharDB or {}, CHAR_DEFAULTS)
	ns.char = ShyDockCharDB
	if unsaved then ns.char.newPlaces = true end   -- see NewPlaces in Layout.lua
	if ns.Auras then ns.Auras.Split(ns.char) end
	-- Layouts that were merged into another are renamed to it.
	ns.char.style = ns.char.style and ns.Console.Known(ns.char.style)
	ns.char.styled = ns.char.styled and ns.Console.Known(ns.char.styled)
	-- Must run before anything is planned.
	if ns.Layout.Designs then ns.Layout.Designs.Load() end
	ns.Places.Load()

	-- One-time fixes for older saved settings.
	-- Characters already set up get the housing, which used to come with every theme.
	self:Once("frameWithTheme", function(db)
		if Shy.Setup and Shy.Setup.Done and Shy.Setup.Done() then db.housing = true end
	end)
	-- An old release turned both of these off by mistake.
	self:Once("frameBack", function(db)
		if db.frameUnasked then db.housing, db.gryphons, db.frameUnasked = true, true, nil end
	end)
	-- Setup could turn the swing timer back off after a layout had turned it on. Clearing this lets TakeSwing run again.
	self:Once("swingRetake", function(db)
		if db.swing ~= true then db.swingTaken = nil end
	end)
	-- Medium used to be the default size.
	self:Once("vesselSmall", function(db)
		if db.cockpitScale == ns.Vessel.SCALES.medium then db.cockpitScale = ns.Vessel.SCALES.small end
	end)
	-- Opacity and look moved to ShyCore's theme.
	if type(self.db.strength) == "number" then
		Shy.Theme.SetStrength(self.db.strength)
		self.db.strength = nil
	end
	local look = self.db.cockpitLook
	self.db.cockpitLook = nil
	if (look == "clear" or look == "eclipse") and not Shy.Theme.LookChosen() then Shy.Theme.SetLook(look) end
	self.db.cockpitLayout = nil   -- no longer a setting
end

-- Starts each file at login, in this order. The first ones run at once, because other addons ask about them as they
-- log in. The rest are spread over frames of the loading screen, and any left finish before it goes away.
local LOGIN = { "Housing", "Rack", "PetBar", "Cockpit", "Deck", "Arrange", "Drawers", "Move", "Pieces", "Swing" }
-- FIRST: how many run at once. TURN: ms a frame for the rest.
local login = { FIRST = 7, TURN = 4, next = 1 }
local function Served()
	served = true
	worn.look, worn.stamp = Shy.Theme.Look(), Shy.Theme.LookStamp()
	gameArt = Shy.UI.LookGameArt() == true
	if ns.Layout.IsActive() then ns.Layout.TakeSwing() end
	if ns.Meter then ns.Meter.Start() end
	Shy.Clocked("ShyDock login: the screen dressed and arranged", T.Apply)(T)
	worn.g = ns.Layout.IsActive() and ns.Layout.Plan() or false
end
-- `how`: "first" runs the first ones, "all" runs all that's left, nil runs at least one and stops after TURN ms.
function login.Serve(how)
	if served then return end
	local from, first = debugprofilestop(), login.next
	while login.next <= #LOGIN do
		local i = login.next
		if (how == "first" and i > login.FIRST) or (how == nil and i > first and debugprofilestop() - from >= login.TURN) then
			if not login.later then
				login.later = true
				C_Timer.After(0, login.Later)
			end
			return
		end
		login.next = i + 1
		local part = LOGIN[i]
		local start = ns[part] and ns[part].Start
		if start then Shy.Clocked("ShyDock login: " .. part, start)() end
	end
	Served()
end
login.Later = Shy.Clocked("ShyDock login: the rest served", function()
	login.later = false
	login.Serve()
end)
function T:OnLogin()
	started = true
	if unsaved then ns.Places.StartGame() end   -- before anything is placed
	-- Our layouts already keep clear of bars docked to the screen's edges, so the HUD mustn't move those frames twice.
	Shy.HUD.EdgeLaid(ns.Layout.Laid)
	if Shy.Loading() then
		login.Serve("first")
		Shy.AfterLoading(function() login.Serve("all") end)
	else
		login.Serve("all")   -- turned on mid-session
	end
	-- Waits for the bars to finish laying out.
	C_Timer.After(5, function()
		if InCombatLockdown() then return end
		ns.Layout.Settle()
		if not ns.char.toldCombat and ns.Layout.CooldownsWaiting() then
			ns.char.toldCombat = true
			T:Print("\"Cooldowns in combat only\" isn't in your layout yet. Type /shy setup to add it.")
		end
	end)
end

-- The Screen page of the /shy window: its Layouts, Size and Edit Mode tabs.
Shy.HubSection("screen", function(page, top)
	local section = ns.Preview.Section(page, page.width, 400)
	section:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
	function page:Fit(height) section:Fit(height) end
	return section, function() section:Refresh() end
end, 5, "Layouts")
-- Builds the page before it's opened, because its pictures are slow to make.
if Shy.HubAhead then Shy.HubAhead("screen") end

Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, "Layout size", { open = true })
	local section = ns.Preview.SizeSection(holder, page.width)
	head:Hold(section)
	return holder, function() section:Refresh() end
end, 30, "Size")

Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, "Start over", { open = true })
	local section = ns.Preview.ResetSection(holder, page.width)
	head:Hold(section)
	return holder, function() section:Refresh() end
end, 70, "Edit Mode")

-- The layout's name, shown with the page in the window's list. It's cached until HubBriefStale, which Layout.lua's
-- Forget calls too.
Shy.HubBrief("screen", function()
	if not ns.Layout.IsActive() then return nil end
	return ns.Preview.STYLES[ns.Layout.Style()]
end, true)
Shy:On("SHY_SCREEN", function() Shy.HubBriefStale("screen") end)

Shy:On("SHY_WINGS", function()
	if not started then return end
	if ns.RefreshOptions then ns.RefreshOptions() end
end)

-- Another addon was turned on or off.
local function PartsChanged()
	if not started or T.asleep then return end
	ns.Housing.Touch()
	ns.Rack.Touch()
	ns.Arrange.Soon("parts")
end
Shy:On("SHY_SLEPT", function(a) if a ~= T then PartsChanged() end end)
Shy:On("SHY_JOINED", PartsChanged)

-- /shy dock setup [layout] [size], in either order. A layout is given by its shown name, with or without spaces, or by
-- its key ("centerlow").
local typed   -- what can be typed -> layout key
local function Typed(word)
	if not typed then
		typed = {}
		-- Old names go first, so a current name wins if they clash.
		for old, into in pairs(ns.Console.MERGED) do typed[old] = into end
		for _, key in ipairs(ns.Console.STYLE_ORDER) do typed[key] = key end
		for _, key in ipairs(ns.Console.OFFERED) do typed[((ns.Preview.STYLES[key] or key):lower():gsub("%s", ""))] = key end
	end
	return word and typed[word] or nil
end
local function SetUp(rest)
	local size, style
	local words = {}
	for word in rest:lower():gmatch("%a+") do words[#words + 1] = word end
	local i = 1
	while i <= #words do
		local word = words[i]
		local pair = words[i + 1] and Typed(word .. words[i + 1])
		if pair then
			style, i = pair, i + 1
		elseif ns.Console.SIZES[word] then
			size = word
		elseif Typed(word) then
			style = Typed(word)
		else
			local names = {}
			for n, key in ipairs(ns.Console.OFFERED) do names[n] = (ns.Preview.STYLES[key] or key):lower() end
			T:Print(("\"%s\" isn't a layout or a size. Layouts: %s. Sizes: %s."):format(word,
				table.concat(names, ", "), table.concat(ns.Console.SIZE_ORDER, ", ")))
			return
		end
		i = i + 1
	end
	if style then
		local fits, why = T:LayoutFits(style)
		if not fits then
			T:Print(("%s doesn't fit your screen: %s."):format(ns.Preview.STYLES[style] or style, why:lower()))
			return
		end
	end
	local L, trying = ns.Layout, ns.Layout.Previewing()
	L.Report(L.Wear(size, style, {}, function()
		if not trying then L.Keep(true) end
		T:Apply()
		if ns.RefreshOptions then ns.RefreshOptions() end
	end))
end
T:Command("setup", "reset your layout, or pick another layout or size (open grand)", SetUp)
T:Command("reset", nil, SetUp)
T:Command("back", "go back to the layout you had before", function()
	ns.Layout.Report(ns.Layout.GoBack())
	if ns.RefreshOptions then ns.RefreshOptions() end
end)
-- For debugging: the last times the screen was arranged, newest first, and why.
T:Command("arranges", nil, function()
	local log, now = ns.Arrange.log, GetTime()
	local shown = math.min(log.n, log.MOST)
	T:Print(("the last %d of %d arranges:"):format(shown, log.n))
	for k = 0, shown - 1 do
		local row = log.rows[(log.n - 1 - k) % log.MOST + 1]
		T:Print(("%5.1f s ago  %s%s  plan %s  %.1f KB  %.2f ms"):format(now - row.at, row.why,
			row.what and (" (" .. tostring(row.what) .. ")") or "", row.plan and ("new: " .. row.plan) or "kept", row.kb, row.ms))
	end
end)

-- Going back to the game's UI: restores the old layout and game settings, and deletes ours.
if Shy.Leave then
	Shy.Leave.Part({ id = "dock", order = 10, title = Shy.Leave.PLACES,
		has = function()
			return ns.Layout.Exists() or T.db.swingWas ~= nil or T.db.editShownWas ~= nil or ns.Housed()
				or (started and not left and ns.Gryphons() and ns.Housing.GryphonRect(1) ~= nil)
		end,
		back = function()
			left = true
			T.db.gryphons = true
			ns.Layout.Leave()
			if ns.Swing and ns.Swing.Leave then ns.Swing.Leave() end
			T:Apply()
		end })
end
