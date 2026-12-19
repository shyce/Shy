-- The small bars' housings.
--
-- The pet deck: with the console's layout in use, a piece of the housing's make round the pet bar's ten buttons,
-- which are the bars' own size, each under a button of the bar above (Console.Build's g.pet). Under the main
-- housing: under the experience bar while that stands there, right under the bars when it doesn't. Every class
-- has it: a hunter's or a warlock's own pet, or one you have for a while (a mind you took over). The deck slides
-- out from under the piece above it as the game shows the bar and back as it hides it. Its room is kept all the
-- while, so nothing else ever moves.
--
-- The slim piece: round the pet bar wherever else it stands (until the console's layout is in use, or in one
-- written before the deck), and round the stance bar until then (in use, the cooldown manager holds your stances).
--
-- On bars of ours (ShyBars) neither is drawn: the pet and stance bars stand in the core's group housings
-- (Shy.Housings.Groups), their own hung from the bar, or the group's they are docked in.
--
-- Like the racks, each follows its bar by reading its rectangle: never anchored to it (the bar is protected) and
-- never drawn on it (a bar measures its regions to lay out). The deck stands where the layout in use wrote the
-- pet bar, never where a newer plan would: a layout waiting for its update keeps what it has.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console

local B = {}
ns.PetBar = B

local SETTLE = 0.3
local NEAR = 1      -- the bar is in its deck when it stands this close to where the layout wrote it
local SLIDE = 0.18  -- seconds the deck takes out or back
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PET_BAR_UPDATE", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_REGEN_ENABLED" }

-- Each bar, its piece's name and whether it wears one now.
local BARS = {
	{ bar = "PetActionBar", name = "ShyDockPetBar",
		-- The console's layout in use: only where the layout put the bar, and never where it has a deck.
		wears = function(active)
			if not active then return true end
			return not B.at and ns.Layout.InPlace(Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.PetActionBar)
		end },
	{ bar = "StanceBar", name = "ShyDockStanceBar", level = 31,   -- over the housing's lip, which it stands on
		wears = function(active) return not active end },
}
local PANEL = { hud = true, mini = true, slim = true, brackets = false, line = false }   -- the slim pieces' make
local driver, pending
local shutter, deck   -- the deck, and the window it slides in (its top edge is the piece above's foot)

local function Measure(def)
	local piece = def.piece
	local left = Console.Rect(_G[def.bar])
	if left == false then return end   -- secret rect: keep the last place
	if not left or not ns.Housed() or ns.Housing.Grouped() or not def.wears(ns.Layout.IsActive()) then
		piece:Hide()
		return
	end
	-- Held by the bar's own corners: it goes where the bar goes (a cast moving the stance bar down, a fight's end
	-- bringing it back up), in a fight too, with nothing measured again.
	local pad, bar = Console.PET.pad, _G[def.bar]
	-- (Its look is made the first time it shows: many never do, a bar the class doesn't have.)
	if not piece.shyLook then
		UI.Panel(piece, PANEL)
		UI.SetFill(piece, ns.Graphite)
	end
	piece:ClearAllPoints()
	piece:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -pad, -pad)
	piece:SetPoint("TOPRIGHT", bar, "TOPRIGHT", pad, pad)
	-- The buttons are its content: a look with a well sinks them, its rim round them.
	UI.LookContent(piece.shyLook, { pad, pad, pad, pad })
	piece:Show()
end

-- Where the deck stands: its left and right edges from the screen's middle and the pet buttons' foot, as the
-- layout in use wrote it; nil when it has no deck. The foot is the one written, not today's plan's: the plan
-- moves when the experience bar comes to stand under the bars or leaves, and the pet bar only at the next setup.
-- (A layout from before the deck has a slim bar in those places: not a deck. L.SHAPE 3 brought it.)
-- Read out of a fight only (a fight keeps what there was).
local function Written()
	local L = ns.Layout
	if not (ns.Housed() and L.IsActive() and (ns.char.shape or 0) >= ns.Layout.SINCE.pet) or ns.Housing.Grouped() then
		return nil
	end
	local point, x, y = L.PlacedAt(Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.PetActionBar)
	local wide = Console.PET.row.width
	if point == "BOTTOM" then return { x - wide / 2 - Console.PAD, x + wide / 2 + Console.PAD, y, home = x - wide / 2 } end
end

local function Find()
	if InCombatLockdown() then return end
	local was = B.at and B.at[3]
	B.at = Written()
	-- (What stands round the console is told when it comes, goes or moves.)
	if (B.at and B.at[3] or nil) ~= (was or nil) then Shy:Fire("SHY_CONSOLE") end
end

-- How far out the deck is, 0 to 1: it hangs from the window's top and comes down into it.
local function Slide(t)
	deck.t = t
	local out = t * (2 - t)   -- quick away from under the piece above, easing into its place
	deck:ClearAllPoints()
	deck:SetPoint("TOPLEFT", shutter, "TOPLEFT", 0, (1 - out) * deck:GetHeight())
	-- Cut to the window only while it moves: out, it is whole, with what its look draws past its edge (a glow).
	shutter:SetClipsChildren(t < 1)
	shutter:SetShown(t > 0)
end

local function Tick(_, elapsed)
	local step = elapsed / SLIDE
	local t = deck.open and math.min(1, deck.t + step) or math.max(0, deck.t - step)
	Slide(t)
	if t == (deck.open and 1 or 0) then shutter.driver:SetScript("OnUpdate", nil) end
end

-- Out while the bar stands in it: a pet out, and the bar where the layout has it. `now`: with no slide.
local function Open(now)
	if not (deck and B.at) then return end
	local left, bottom = Console.Rect(PetActionBar)
	if left == false then return end   -- secret rect: as it was
	local home = UIParent:GetWidth() / 2 + B.at.home
	local open = left ~= nil and math.abs(left - home) < NEAR and math.abs(bottom - B.at[3]) < NEAR
	deck.open = open
	local goal = open and 1 or 0
	if now or deck.t == goal then
		shutter.driver:SetScript("OnUpdate", nil)
		Slide(goal)
	else
		shutter.driver:SetScript("OnUpdate", Tick)
	end
end
B.Open = Open

local function Deck()
	local at = B.at
	if not at then
		if shutter then
			shutter.driver:SetScript("OnUpdate", nil)
			shutter:Hide()
			deck.laid = nil
		end
		return
	end
	-- (Laid out again only where it stands anew.)
	local laid = ("%.2f %.2f %.2f %.2f"):format(at[1], at[2], at[3], UIParent:GetWidth())
	if deck and deck.laid == laid then
		Open()
		return
	end
	local row, rim = Console.PET.row, Console.RIM
	if not deck then
		-- LOW, at the housing's level: under the bar's buttons. What is outside the window isn't drawn while it slides.
		shutter = CreateFrame("Frame", "ShyDockPetDeck", UIParent)
		shutter:SetFrameStrata("LOW")
		shutter:SetFrameLevel(Console.HOUSING_LEVEL)
		shutter:SetClipsChildren(true)
		shutter:EnableMouse(false)
		shutter.driver = CreateFrame("Frame")   -- (a hidden window has no updates of its own)
		deck = CreateFrame("Frame", nil, shutter)
		deck:EnableMouse(false)
		-- The housing's make.
		UI.Panel(deck, { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS })
		UI.SetFill(deck, ns.Graphite)
		deck.t = 0
		B.deck, B.shutter = deck, shutter
	end
	local half = UIParent:GetWidth() / 2
	local wide, tall = at[2] - at[1], row.button + 2 * rim
	local side = (wide - row.width) / 2
	shutter:ClearAllPoints()
	shutter:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", half + at[1], at[3] - rim + tall)
	shutter:SetSize(wide, tall)
	deck:SetSize(wide, tall)
	-- The buttons are its content: a look with a well sinks them, its rim round them.
	UI.LookContent(deck.shyLook, { side, rim, side, rim })
	deck.laid = laid
	Open(true)
end

-- following = true while Edit Mode is open and this runs every frame: the deck stays where the layout has it.
function B.Measure(following)
	if following ~= true then Find() end
	Deck()
	for _, def in ipairs(BARS) do
		if def.piece then Measure(def) end
	end
end

function B.Touch()
	if pending or not B.frame then return end
	pending = true
	C_Timer.After(0, B.Measure)
	C_Timer.After(SETTLE, function()
		pending = nil
		B.Measure()
	end)
end

function B.Apply()
	if not B.frame then return end
	for _, def in ipairs(BARS) do
		if def.piece.shyLook then UI.SetFill(def.piece, ns.Graphite) end
	end
	if deck then UI.SetFill(deck, ns.Graphite) end
	B.Measure()
end

function B.Start()
	local function SafeHook(frame, method, fn)
		if frame and type(frame[method]) == "function" then hooksecurefunc(frame, method, fn) end
	end
	for _, def in ipairs(BARS) do
		-- LOW, like the housing and the racks: under the bar's buttons.
		local piece = CreateFrame("Frame", def.name, UIParent)
		piece:SetFrameStrata("LOW")
		piece:SetFrameLevel(def.level or Console.HOUSING_LEVEL)
		piece:EnableMouse(false)
		piece:Hide()
		def.piece = piece
		-- Follow protected game bars via safe method post-hooks and events, never HookScript.
		local bar = _G[def.bar]
		local function OnHide() piece:Hide() end
		local function OnSetShown(_, shown)
			if issecretvalue(shown) then
				B.Touch()
			elseif shown then
				B.Touch()
			else
				piece:Hide()
			end
		end
		SafeHook(bar, "Show", B.Touch)
		SafeHook(bar, "Hide", OnHide)
		SafeHook(bar, "SetShown", OnSetShown)
	end
	local function PetOpen() Open() end
	SafeHook(PetActionBar, "Show", PetOpen)
	SafeHook(PetActionBar, "Hide", PetOpen)
	SafeHook(PetActionBar, "SetShown", PetOpen)
	B.frame, B.stances = BARS[1].piece, BARS[2].piece

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:RegisterUnitEvent("UNIT_PET", "player")
	driver:SetScript("OnEvent", function(_, event)
		if event == "UNIT_PET" or event == "PET_BAR_UPDATE" then Open() end
		B.Touch()
	end)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", B.Touch, B)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		driver:SetScript("OnUpdate", function() B.Measure(true) end)
	end, B)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		B.Touch()
	end, B)
	Shy:On("SHY_CONSOLE", B.Touch)
	-- (Bars of ours came or went: the core's housings take over, or give back. A page turned alone changes nothing here.)
	Shy:On("SHY_BARS", function(what)
		if not ns.Paged(what) then B.Touch() end
	end)
	B.Apply()
end
