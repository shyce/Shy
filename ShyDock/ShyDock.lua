-- ShyDock: the console along the bottom of the screen. Action bars in a housing,
-- chat as the left wing (skinned by ShyChat), the damage meter as the right (ShySkin).
--
--   Housing.lua   frame behind the bottom bars; follows their rectangles, never anchored to them
--   Rack.lua      end pieces behind the side bars
--   Cockpit.lua   box under the character: cooldowns, tracked buffs, health and power; its looks
--   Console.lua   pure geometry: sizes and positions from which bars are on, for both layouts
--   Layout.lua    the Edit Mode layout "Shy", written through C_EditMode; bars that grow; the cockpit's plan
--   Vessel.lua    the names and words of the cockpit's choices (its size, the tracked bars' side)
--   Parts.lua     the planned screen as a list of rectangles, for the preview and the ghost; touches no frame
--   Arrange.lua   homes for the HUD boxes while the layout is in use
--   Drawers.lua   the rows under the minimap and the racks as drawers (Shy.Drawer): tucked to a pull, out under the mouse
--   Deck.lua      panel for the docked boxes: a tab per box, the level at its foot
--   Extras.lua    the extra ability's slot over the cockpit, an encounter's bar under the column at the top
--   Move.lua      layout mode: dragging and sizing the cockpit, picking the console's size
--   Pieces.lua    taking the cockpit apart: a mover per piece, sockets, loose pieces; its editor panel
--   NextSwing.lua next-swing abilities by class (generated)
--   Coatings.lua  temporary weapon enchants: poisons, stones, oils (generated)
--   Swing.lua     swing timer row in the cockpit; other addons add to it (T:AddSwingModule)
--   Meter.lua     the damage meter as chat's pair at the bottom right while no layout of ours is in use
--   Offer.lua     the console's step in the setup window (ShyCore's Setup.lua)
--   Picker.lua    the cockpit's size and bars' side: its setup step, /shy section and drawing
--   Grow.lua      offers another bar when the abilities known outgrow the bars
--   Pad.lua       the gamepad's screen: our cooldown manager over its bars, offered; the console offered back after
--   Update.lua    offers a console set up before the new places a release gives what setup wrote (Layout.lua, L.SHAPE)
--   Preview.lua   scaled drawing of the screen with the layouts and sizes to pick from
--
-- ShyDockDB is account-wide; ShyDockCharDB is per character, matching Edit
-- Mode's per-character active layout (its layout, size and bars too).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyDock\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Dock",
	category = "interface",
	icon = MEDIA .. "ShyDock",
	smallIcon = MEDIA .. "ShyDockSmall",
	savedVariables = "ShyDockDB",
	-- What a code of your setup carries, with the console's layout. `mine` stays yours: how far off the middle your cockpit is.
	share = { console = "housing gryphons arrange deck blades cockpitFollow swing cooldownsInCombat menuDrawer joined cooldowns utility "
		.. "trackedBuffs trackedBars display barsSide cockpitScale", places = "cockpit", mine = "cockpitX",
		range = { cockpit = { 0, 100 }, cockpitScale = { 0.75, 1.5 } }, items = { barsSide = { "left", "right" } } },
	-- cockpit: the cockpit's top edge as a percent of screen height; cockpitX: its centre, in units from the screen's.
	-- cockpitFollow: the cockpit uses the core's background opacity (Theme.Strength); off, it is solid.
	-- swingWas (not a default): the showSwingTimer CVar as it was before the swing row took it;
	-- swingEditWas: Edit Mode's "Swing Timer" switch as it was. editShownWas: Edit Mode's "Cast Bar" and "Cooldown
	-- Viewer" switches as they were before the console turned them on (Move.lua), by setting.
	-- cooldownsInCombat: the console's layout shows essential and utility cooldowns only in combat (Layout.lua).
	-- menuDrawer: the micro menu and the bag bar tuck away to a pull under the minimap (Drawers.lua).
	-- cockpitScale: the cockpit's size (0.75 to 1.5) about its top edge's middle, Small (Vessel.lua) as it ships; barsSide: the tracked bars'
	-- wing, "left" or "right". (Its look is the theme's: ShyCore.)
	-- joined: the tracked bars (in a classic layout) and the pings and markers stand on the cooldown manager's plate,
	-- the bars in a flap joined by a rib, the pings in a bay at its end; off, each has a place of its own.
	-- cooldowns, utility, trackedBuffs, trackedBars: the cooldown manager's rows, each written hidden while off (Layout.lua,
	-- L.ROW_ON); the game's cooldown manager is on while any is. display: the personal resource display. Both switched
	-- as the console is set up and as they change (L.Switch).
	-- (housing and swing are off as they ship: the bars stand as the game draws them until you ask for more.)
	-- gryphons: the game's gryphons at the main bar's ends, in every look (Housing.lua). On as it ships; a layout of ours
	-- picked turns them off (setup's Screen page, the Screen room, Edit Mode's strip, the Settings row: ns.GryphonsOff),
	-- unless you turned them on yourself, which stands (gryphonsAsked). Off counts only on a layout of ours: on the
	-- game's bars, and yours, they always show where the game stands its own.
	defaults = { housing = false, gryphons = true, arrange = true, deck = true, blades = true, cockpit = 36, cockpitX = 0,
		cockpitFollow = true, swing = false, cooldownsInCombat = true, menuDrawer = true,
		cockpitScale = 0.85, barsSide = "left", joined = false, cooldowns = true, utility = true, trackedBuffs = true, trackedBars = true, display = false },
	-- (A character set up before these were switches had the housing and the swing timer.)
	before = { housing = true, swing = true },
})
ns.T = T

-- Bars of ours coming in play (the console brings them on as it is set up): laid out at once, no reload asked.
T:With("ShyBars", nil, function()
	if ns.Arrange and ns.Arrange.Soon then ns.Arrange.Soon("bars") end
end)

-- loose: cockpit pieces the player took out (Pieces.lua) or dragged off in Edit Mode (Move.lua).
-- meterHad: the damage meter was on before setup started: yours, left where you have it (Meter.lua). meterPlaced: you
-- picked ours for it (setup's Start page): placed as chat's pair all the same. meterAcross: it stands across from
-- chat where chat is (false: a character from before that rule, until its meter is placed anew).
-- shown: each cooldown row's own visibility before "in combat only" took it; seen: a row's size when last on screen (Layout.lua).
-- preset: the game's own layout our cooldown manager was laid over (Layout.lua's UsePreset), while it is.
-- style, size: the layout and its size. grow: bars come as the abilities need them;
-- asked: the last step offered (Grow.lua).
local CHAR_DEFAULTS = { placed = {}, loose = {}, shown = {}, seen = {} }

local started   -- logged in
local served    -- every part started (T:Apply waits for it)

-- Color functions for UI.SetFill: the HUD background at the core's opacity.
function ns.Graphite()
	local c = Shy.UI.colors.hud
	return c[1], c[2], c[3], c[4]
end

function ns.CockpitGraphite()
	local c = Shy.UI.colors.hud
	return c[1], c[2], c[3], T.db.cockpitFollow and c[4] or 1
end


-- A piece you put somewhere yourself: placed, or docked to another piece than the one it was made for. Nothing of
-- ours seats it, plans room for it where it was, or takes it back.
function ns.Placed(box)
	return Shy.HUD.IsPlaced(box) or Shy.HUD.DockedByHand(box) ~= nil
end

-- Whether what the bars said (SHY_BARS) is a page turned and nothing else: no bar came, went, showed, hid or changed
-- its shape, so nothing round them is measured again.
function ns.Paged(what)
	return type(what) == "table" and what.slots == true and not (what.list or what.shown or what.grid or what.switched)
end

-- Whether the gryphons stand at the main bar's ends. (A "look" kept from before, when they followed the look: on.)
local left   -- (given back to the game's UI, Shy.Leave: no frame of ours for the rest of the session)
function ns.Left() return left == true end

-- Given back, ours only stand in for the game's own: the game shows those again only after a reload when the layout
-- you go back to has no word on them. A layout of yours that hides them keeps them hidden.
function ns.Gryphons()
	if left then return not ns.Layout.CapsHidden() end
	return T.db.gryphons ~= false
end

-- The gryphons on or off now, as setup's Screen page puts them: the setting, and the gryphons drawn again. The layout
-- that keeps room for them is the page's to lay out. -> whether it changed.
-- asked: the player's own choice of them (the Gryphons setting, setup's choice): no layout picked after undoes it.
function ns.SetGryphons(on, asked)
	on = on and true or false
	if asked then T.db.gryphonsAsked = true end
	if ns.Gryphons() == on then return false end
	T.db.gryphons = on
	if started then ns.Housing.Apply() end
	Shy.Settings.Refresh()
	return true
end

-- A layout of ours picked in place of what stood (`style`: the one picked): its gryphons off, as setup's Screen page
-- has it. Not the ones you turned on yourself, nor for the layout already in use. -> whether they went off.
function ns.GryphonsOff(style)
	if T.db.gryphonsAsked or not ns.Gryphons() then return false end
	if ns.Layout.IsActive() and style == ns.Layout.Style() then return false end
	return ns.SetGryphons(false)
end

-- Whether the bar frame stands round your bars: on, and the look one of ours. A look that keeps the game's own art (the
-- game's look) leaves the bars the game's band, the micro menu its band and the gryphons the game's.
function ns.Housed()
	-- (The game's look stands aside only for the game's own band, which a layout of ours hides: on one, the frame stays,
	-- in that look's make, or the bars would have nothing behind them. So with bars of ours, which have no band of the
	-- game's behind them.)
	return T.db.housing == true and not left
		and (not Shy.UI.LookGameArt() or ns.Layout.IsActive() or (ns.Bars ~= nil and ns.Bars.Ours()))
end

-- Whether the side bars stand in racks where the game or your layout has them (Rack.lua's Loose): with the bar frame,
-- and wherever your action bars wear your theme (ShySkin's bars part) in a look of ours, the bottom bars kept as the
-- game draws them or not. (The game's own look keeps the game's: its side bars have no frame.)
function ns.Racked()
	if ns.Housed() then return true end
	if left or Shy.UI.LookGameArt() then return false end
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.Dressed ~= nil and skin:Dressed("bars") == true
end

-- Theme changes: a color-only change in the same look only recolors visible housings and gryphons.
-- A look change or gameArt toggle queues each subsystem update through Shy.Turns so no single frame hitches.
local gameArt
local worn = {}
local themeJobs = {}
function themeJobs.housing() ns.Housing.Apply() end
function themeJobs.rack() ns.Rack.Apply() end
function themeJobs.pet() if ns.PetBar then ns.PetBar.Apply() end end
function themeJobs.cockpit() ns.Cockpit.Apply() end
function themeJobs.swing() if ns.Swing then ns.Swing.Apply() end end
function themeJobs.meter() if ns.Meter then ns.Meter.Soon() end end
function themeJobs.pieces() if ns.Pieces then ns.Pieces.Apply() end end
function themeJobs.drawers() if ns.Drawers then ns.Drawers.Apply() end end
function themeJobs.arrangeSettings() ns.Arrange.Apply("settings") end
function themeJobs.arrangeLook() ns.Arrange.Apply("look") end
function themeJobs.move() ns.Move.Touch() end
function themeJobs.options()
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.Vessel and ns.Vessel.Refresh then ns.Vessel.Refresh() end
end

local function QueueTurn(fn, key, rank)
	if Shy.Turns and Shy.Turns.Do then
		Shy.Turns.Do(fn, key, rank)
	else
		fn()
	end
end

Shy:On("SHY_THEME", function()
	if not started then return end
	local Theme = Shy.Theme
	local look, stamp = Theme.Look(), Theme.LookStamp()
	local same = worn.look == look and worn.stamp == stamp
	worn.look, worn.stamp = look, stamp
	local now = Shy.UI.LookGameArt() == true
	local RANK = Shy.Turns and Shy.Turns.RANK
	local piece = RANK and RANK.piece
	local late = RANK and RANK.late
	if gameArt ~= nil and now ~= gameArt then
		gameArt = now
		if not served then return end
		QueueTurn(themeJobs.housing, "dock.housing", piece)
		QueueTurn(themeJobs.rack, "dock.rack", piece)
		QueueTurn(themeJobs.pet, "dock.pet", piece)
		QueueTurn(themeJobs.cockpit, "dock.cockpit", piece)
		QueueTurn(themeJobs.swing, "dock.swing", piece)
		QueueTurn(themeJobs.pieces, "dock.pieces", piece)
		QueueTurn(themeJobs.arrangeSettings, "dock.arrange", late)
		QueueTurn(themeJobs.drawers, "dock.drawers", late)
		QueueTurn(themeJobs.meter, "dock.meter", late)
		QueueTurn(themeJobs.options, "dock.options", late)
		return
	end
	gameArt = now
	local L = ns.Layout
	local g = L.IsActive() and L.Plan() or false
	local planned = g == worn.g
	worn.g = g
	if same and planned then return ns.Housing.Recolor() end
	QueueTurn(themeJobs.housing, "dock.housing", piece)
	if not planned and g then QueueTurn(themeJobs.arrangeLook, "dock.lookArrange", late) end
	QueueTurn(themeJobs.move, "dock.move", late)
end)

function T:Apply()
	if not served then return end
	ns.Housing.Apply()
	ns.Rack.Apply()
	if ns.PetBar then ns.PetBar.Apply() end
	ns.Cockpit.Apply()
	if ns.Swing then ns.Swing.Apply() end
	if ns.Meter then ns.Meter.Apply() end
	if ns.Pieces then ns.Pieces.Apply() end
	ns.Arrange.Apply("settings")
	if ns.Drawers then ns.Drawers.Apply() end
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.Vessel and ns.Vessel.Refresh then ns.Vessel.Refresh() end
end

-- For other addons (ShyPaladin's seal, ShyRogue's poisons): a color or something drawn on the swing bar,
-- see Swing.lua's modules. Returns a handle with Overlay().
-- For setup's Start page (ShyCore's Features.lua): our cooldown manager under your character, the console's or the
-- plate alone (Layout.lua's L.PlateUp), live while setup is open; off, the game's again.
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

-- For setup's Start page (ShyCore's Features.lua): our swing timer in the game's place, on its own while no layout of
-- ours seats it in the cooldown manager (a piece taken out: Pieces.lua). The game's bars fade for it (Swing.lua).
function T:SwingOwned()
	return T.db.swing == true and (ns.Layout.Plated() or (ns.char ~= nil and ns.char.loose.swing == true))
end
function T:OwnSwing(on)
	on = on and true or false
	if ns.char and not ns.Layout.Plated() then ns.char.loose.swing = on or nil end
	Shy.Settings.Change("Dock", "swing", on)
	if ns.Swing then ns.Swing.Apply() end
end

-- For setup's Start page: the damage meter placed as chat's pair on the game's own bars (Meter.lua), asked for.
function T:MeterPlaced()
	return ns.char ~= nil and ns.char.meterPlaced == true
end
function T:PlaceMeter(on)
	if not ns.char then return end
	ns.char.meterPlaced = on and true or nil
	-- (Placed anew: across from chat where chat stands.)
	if on then ns.char.meterAcross = true end
	if ns.Meter then ns.Meter.Apply() end
end

-- For ShySkin: the damage meter stands as chat's pair on the game's own bars now (Meter.lua).
function T:MeterHomed()
	return ns.Meter ~= nil and ns.Meter.Homed()
end

function T:AddSwingModule(module)
	return ns.Swing.Add(module)
end

-- What the rest of the family asks of the console (ShyCore's Shy.Console). Each answer is this addon's method of the
-- same use, read when asked: the files that define them load after this one.
Shy.Console.Provide(T, {
	Active = function() return T:ConsoleActive() == true end,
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
	CockpitWing = function(out, rider) return T:CockpitWing(out, rider) end,
	Exit = function() if ns.Extras then return ns.Extras.Exit() end end,
	MapLow = function() return T:MapLow() == true end,
	MeterRows = function() return T:MeterRows() end,
	ChatHome = function() return T:ChatHome() end,
	Character = function() return T:Character() end,
	UnitHomes = function() return T:UnitHomes() end,
	GroupRoom = function() return T:GroupRoom() end,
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
	ShyDockCharDB = Shy.MergeDefaults(ShyDockCharDB or {}, CHAR_DEFAULTS)
	ns.char = ShyDockCharDB
	-- (A layout folded into another: this character wears the one it went into.)
	ns.char.style = ns.char.style and ns.Console.Known(ns.char.style)
	ns.char.styled = ns.char.styled and ns.Console.Known(ns.char.styled)
	-- (Each layout in the design this character is on, before anything is planned.)
	if ns.Layout.Designs then ns.Layout.Designs.Load() end
	-- (The bar frame is the theme's now: every look dresses the bars. Set up already, a theme was picked: once, on.)
	self:Once("frameWithTheme", function(db)
		if Shy.Setup and Shy.Setup.Done and Shy.Setup.Done() then db.housing = true end
	end)
	-- (A profile a cleanup turned the frame and the gryphons off on, before it was taken out: both back, once.)
	self:Once("frameBack", function(db)
		if db.frameUnasked then db.housing, db.gryphons, db.frameUnasked = true, true, nil end
	end)
	-- (Setup's Add more page wrote back the swing row it saw as setup opened, so one a layout had just taken was off
	-- again and the game's bars stayed. Once, every profile: taken anew at login while a layout of ours is in use.)
	self:Once("swingRetake", function(db)
		if db.swing ~= true then db.swingTaken = nil end
	end)
	-- (The cooldown manager ships Small now. Medium was the old default, never a pick: once, Small.)
	self:Once("vesselSmall", function(db)
		if db.cockpitScale == ns.Vessel.SCALES.medium then db.cockpitScale = ns.Vessel.SCALES.small end
	end)
	-- An opacity saved here is the core's: handed to it once per profile.
	if type(self.db.strength) == "number" then
		Shy.Theme.SetStrength(self.db.strength)
		self.db.strength = nil
	end
	-- So was the cockpit's look, which is the whole theme's now: one picked here is handed on once (the
	-- old default was never a pick, so it is dropped).
	local look = self.db.cockpitLook
	self.db.cockpitLook = nil
	if (look == "clear" or look == "eclipse") and not Shy.Theme.LookChosen() then Shy.Theme.SetLook(look) end
	-- The cooldown manager's layout is no setting: one saved in a profile is dropped.
	self.db.cockpitLayout = nil
end

-- The login's steps in their order, each on a clock of its own: the task manager says which of them the login's time
-- went to. Under the loading screen the parts others ask about as they log in start at once (up to FIRST); the rest
-- (Edit Mode's stand-ins, taking the cockpit apart, the swing row) in turns of TURN ms a frame, and whatever is left
-- as the screen comes down, before a frame of it is seen. Then the screen is dressed and arranged, once.
local LOGIN = { "Housing", "Rack", "PetBar", "Cockpit", "Deck", "Arrange", "Drawers", "Move", "Pieces", "Swing" }
local login = { FIRST = 7, TURN = 4, next = 1 }
local function Served()
	served = true
	worn.look, worn.stamp = Shy.Theme.Look(), Shy.Theme.LookStamp()
	gameArt = Shy.UI.LookGameArt() == true
	-- (A layout of ours set up before the swing row took the game's place: it does now, once.)
	if ns.Layout.IsActive() then ns.Layout.TakeSwing() end
	if ns.Meter then ns.Meter.Start() end
	Shy.Clocked("ShyDock login: the screen dressed and arranged", T.Apply)(T)
	worn.g = ns.Layout.IsActive() and ns.Layout.Plan() or false
end
-- how: "first" the parts up to FIRST, "all" every part left; nil as many as a turn holds (one at least). What is left
-- waits for the next frame.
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
	Shy.HUD.EdgeLaid(ns.Layout.Laid)   -- (the console stands off the edges' bars already: the game's frames add only the rest)
	if Shy.Loading() then
		login.Serve("first")
		Shy.AfterLoading(function() login.Serve("all") end)
	else
		login.Serve("all")   -- (no loading screen up: turned on in play)
	end
	-- (The delay lets the bars lay out.)
	C_Timer.After(5, function()
		if InCombatLockdown() then return end
		ns.Layout.Settle()
		if not ns.char.toldCombat and ns.Layout.CooldownsWaiting() then
			ns.char.toldCombat = true
			T:Print("\"Cooldowns in combat only\" isn't in your layout yet. Type /shy setup to add it.")
		end
	end)
end

-- The /shy window's Screen room. Its first tab, the layouts: a card each right under the tabs, scrolling in the room.
Shy.HubSection("screen", function(page, top)
	local section = ns.Preview.Section(page, page.width, 400)
	section:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
	function page:Fit(height) section:Fit(height) end
	return section, function() section:Refresh() end
end, 5, "Layouts")
-- (Made ahead while the window is open, its cards and their pictures too: it comes up at once.)
if Shy.HubAhead then Shy.HubAhead("screen") end

-- Under the size of everything: the console's size.
-- (Each under the core's fold, open the first time.)
Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, "Layout size", { open = true })
	local section = ns.Preview.SizeSection(holder, page.width)
	head:Hold(section)
	return holder, function() section:Refresh() end
end, 30, "Size")

-- Under Edit Mode's button: the console as it was laid out.
Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, "Start over", { open = true })
	local section = ns.Preview.ResetSection(holder, page.width)
	head:Hold(section)
	return holder, function() section:Refresh() end
end, 70, "Edit Mode")

-- (Asked again once the game's layouts changed or ours was written, Layout.lua's Forget, and once the screen's size
-- changed: a console too wide for it stands down.)
Shy.HubBrief("screen", function()
	if not ns.Layout.IsActive() then return nil end
	return ns.Preview.STYLES[ns.Layout.Style()]
end, true)
Shy:On("SHY_SCREEN", function() Shy.HubBriefStale("screen") end)

-- The screen's size as the console last saw it. (Its pieces are docked: they follow their hosts on any screen, and
-- nothing asks you to lay them out again.)
function ns.Screen()
	return math.floor(UIParent:GetWidth() + 0.5) .. "x" .. math.floor(UIParent:GetHeight() + 0.5)
end

-- ShyXP's bars moved under the action bars, or away from there: the room kept for them is no longer the room
-- the console was laid out with. (Not while setup is open: it fits the console itself.)
-- What's under your action bars changed, or ShyPanel's bars split or joined: the console fits round it at once.
local function UnderMoved()
	if started then C_Timer.After(0, ns.Layout.FitUnder) end
end
Shy:On("SHY_XP_PLACE", UnderMoved)
Shy:On("SHY_PANEL_PLACE", UnderMoved)
-- (A bar docked to the screen's top or bottom edge, or gone from it: the console stands clear of the stack there.)
Shy:On("SHY_HUD_STACK", function(host)
	if host and host.edge then UnderMoved() end
end)

-- A wing's art changed size: what is docked to it follows it, and the settings read it again.
Shy:On("SHY_WINGS", function()
	if not started then return end
	if ns.RefreshOptions then ns.RefreshOptions() end
end)

-- A part turned off or on (your frames, buffs, bags, the game's bars dressed): the housing, the racks and the pieces
-- round them stand again.
local function PartsChanged()
	if not started or T.asleep then return end
	ns.Housing.Touch()
	ns.Rack.Touch()
	ns.Arrange.Soon("parts")
end
Shy:On("SHY_SLEPT", function(a) if a ~= T then PartsChanged() end end)
Shy:On("SHY_JOINED", PartsChanged)

-- /shy dock setup, then a layout, a size, or both, in either order. "reset" is the same, said of a console in
-- use: every piece back in its place and at its size. A word that is neither sets nothing up.
-- A layout goes by its name as you see it, in one word or two ("healer side", "healerside"), or by its key (a way's
-- too: "centerlow").
local typed
local function Typed(word)
	if not typed then
		typed = {}
		-- (Old names first: a layout's key or its name today wins over a retired name that is the same word.)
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
	-- Live, as a pick in setup or Settings is: on the screen at once, no reload.
	local L, trying = ns.Layout, ns.Layout.Previewing()
	L.Report(L.Wear(size, style, {}, function()
		if not trying then L.Keep(true) end
		T:Apply()
		if ns.RefreshOptions then ns.RefreshOptions() end
	end))
end
T:Command("setup", "set your layout up again, or pick another layout or size (open grand)", SetUp)
T:Command("reset", nil, SetUp)
T:Command("back", "go back to the layout you had before", function()
	ns.Layout.Report(ns.Layout.GoBack())
	if ns.RefreshOptions then ns.RefreshOptions() end
end)
-- For finding faults: the last arranges, newest first. What asked, the plan (kept, or made new by what changed), KB, ms.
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

-- Going back to the game's UI (Shy.Leave): the layout you had before, ours deleted, what the swing timer and the
-- console's pieces switched in Edit Mode as it was, and the bar frame and our gryphons gone from round your own bars.
if Shy.Leave then
	Shy.Leave.Part({ id = "dock", order = 10, title = Shy.Leave.PLACES,
		has = function()
			return ns.Layout.Exists() or T.db.swingWas ~= nil or T.db.editShownWas ~= nil or ns.Housed()
				or (started and not left and ns.Gryphons() and ns.Housing.GryphonRect(1) ~= nil)
		end,
		back = function()
			left = true
			T.db.gryphons = true   -- (your own layout again: the gryphons with it, as setup's Screen page has them on yours)
			ns.Layout.Leave()
			if ns.Swing and ns.Swing.Leave then ns.Swing.Leave() end
			T:Apply()
		end })
end
