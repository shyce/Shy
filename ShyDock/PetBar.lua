-- Backgrounds behind the game's pet and stance bars. ShyBars' bars get theirs from ShyCore (Shy.Housings.Groups), so
-- nothing is drawn here for those.
--
-- The pet deck: in our layouts, a panel under the main bars that matches their housing. It slides out when the pet bar
-- shows and back when it hides. Its space is always kept, so nothing else moves. It goes where the current layout
-- saved the pet bar, not where a newer plan would put it.
--
-- The slim piece: a thin panel behind either bar while none of our layouts is in use. In our layouts the stance bar is
-- in the cooldown manager. Old layouts from before the pet deck use a slim piece for the pet bar.
--
-- Never create regions on the bars themselves: the game measures those to lay a bar out.

local ADDON, ns = ...
local UI, Console = Shy.UI, ns.Console

local B = {}
ns.PetBar = B

local SETTLE = 0.3  -- seconds before measuring again, once the bars have finished moving
local NEAR = 1      -- how close the bar must be to its saved place to count as in the deck
local SLIDE = 0.18  -- seconds
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PET_BAR_UPDATE", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_REGEN_ENABLED" }

-- wears(active): whether the bar gets a slim piece. `active` is true while one of our layouts is in use.
local BARS = {
	{ bar = "PetActionBar", name = "ShyDockPetBar",
		wears = function(active)
			if not active then return true end
			return not B.at and ns.Layout.InPlace(Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.PetActionBar)
		end },
	{ bar = "StanceBar", name = "ShyDockStanceBar", level = 31,   -- above the housing's top edge, which it overlaps
		wears = function(active) return not active end },
}
local PANEL = { hud = true, mini = true, slim = true, brackets = false, line = false }   -- the slim pieces' look
local driver, pending
local shutter, deck   -- shutter: clips the deck while it slides. Its top edge is where the deck comes out from.

-- Shows, hides and places a slim piece.
local function Measure(def)
	local piece = def.piece
	local left = Console.Rect(_G[def.bar])
	if left == false then return end   -- secret, so leave it where it is
	if not left or not ns.Housed() or ns.Housing.Grouped() or not def.wears(ns.Layout.IsActive()) then
		piece:Hide()
		return
	end
	local pad, bar = Console.PET.pad, _G[def.bar]
	-- Made on first use: many classes never see one of these bars.
	if not piece.shyLook then
		UI.Panel(piece, PANEL)
		UI.SetFill(piece, ns.Graphite)
	end
	-- Anchored to the bar so it follows in combat too.
	piece:ClearAllPoints()
	piece:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -pad, -pad)
	piece:SetPoint("TOPRIGHT", bar, "TOPRIGHT", pad, pad)
	UI.LookContent(piece.shyLook, { pad, pad, pad, pad })
	piece:Show()
end

-- The size of the pet bar's row (Console.PetRow) in the layout in use. Written places can have smaller buttons.
local function Row()
	local L, PL = ns.Layout, ns.Places
	local set = PL and not PL.old and PL.Set(L.Style(), L.Size(), UIParent:GetWidth(), UIParent:GetHeight())
	return Console.PetRow(set and set.pet and set.pet.icon)
end

-- Returns { left, right, bottom, home =, row = } from the current layout, or nil when it has no deck. Left, right and home
-- are from the screen's middle. `bottom` and `home` are the buttons' bottom and left edges. `row`: see Row.
-- Layouts older than SINCE.pet put a slim bar there instead.
local function Written()
	local L = ns.Layout
	if not (ns.Housed() and L.IsActive() and (ns.char.shape or 0) >= ns.Layout.SINCE.pet) or ns.Housing.Grouped() then
		return nil
	end
	local point, x, y = L.PlacedAt(Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.PetActionBar)
	local row = Row()
	local wide = row.width
	if point == "BOTTOM" then
		return { x - wide / 2 - Console.PAD, x + wide / 2 + Console.PAD, y, home = x - wide / 2, row = row }
	end
end

local function Find()
	if InCombatLockdown() then return end
	local was = B.at and B.at[3]
	B.at = Written()
	if (B.at and B.at[3] or nil) ~= (was or nil) then Shy:Fire("SHY_CONSOLE") end
end

-- t: 0 is hidden, 1 is all the way out.
local function Slide(t)
	deck.t = t
	local out = t * (2 - t)   -- eases out
	deck:ClearAllPoints()
	deck:SetPoint("TOPLEFT", shutter, "TOPLEFT", 0, (1 - out) * deck:GetHeight())
	-- Not clipped once it's out, because some looks draw a glow past its edge.
	shutter:SetClipsChildren(t < 1)
	shutter:SetShown(t > 0)
end

local function Tick(_, elapsed)
	local step = elapsed / SLIDE
	local t = deck.open and math.min(1, deck.t + step) or math.max(0, deck.t - step)
	Slide(t)
	if t == (deck.open and 1 or 0) then shutter.driver:SetScript("OnUpdate", nil) end
end

-- Slides the deck out if the pet bar is showing in its place, or back in if not. `now` skips the slide.
local function Open(now)
	if not (deck and B.at) then return end
	local left, bottom = Console.Rect(PetActionBar)
	if left == false then return end   -- secret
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

-- Creates, places or hides the deck to match B.at.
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
	local laid = ("%.2f %.2f %.2f %.2f %.2f"):format(at[1], at[2], at[3], at.row.button, UIParent:GetWidth())
	if deck and deck.laid == laid then
		Open()
		return
	end
	local row, rim = at.row, Console.RIM
	if not deck then
		-- Same layer as the housing, under the bar's buttons.
		shutter = CreateFrame("Frame", "ShyDockPetDeck", UIParent)
		shutter:SetFrameStrata("LOW")
		shutter:SetFrameLevel(Console.HOUSING_LEVEL)
		shutter:SetClipsChildren(true)
		shutter:EnableMouse(false)
		shutter.driver = CreateFrame("Frame")   -- separate, because a hidden shutter gets no OnUpdate
		deck = CreateFrame("Frame", nil, shutter)
		deck:EnableMouse(false)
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
	UI.LookContent(deck.shyLook, { side, rim, side, rim })
	deck.laid = laid
	Open(true)
end

-- `following` is true from the OnUpdate that runs while Edit Mode is open. It keeps the last saved place.
function B.Measure(following)
	if following ~= true then Find() end
	Deck()
	for _, def in ipairs(BARS) do
		if def.piece then Measure(def) end
	end
end

-- Measures next frame, and again after SETTLE.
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
		-- LOW is under the bar's buttons.
		local piece = CreateFrame("Frame", def.name, UIParent)
		piece:SetFrameStrata("LOW")
		piece:SetFrameLevel(def.level or Console.HOUSING_LEVEL)
		piece:EnableMouse(false)
		piece:Hide()
		def.piece = piece
		-- Never HookScript a game bar: the game then refuses to show or hide it in combat.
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
	-- ShyBars turned on or off. A page change doesn't matter here.
	Shy:On("SHY_BARS", function(what)
		if not ns.Paged(what) then B.Touch() end
	end)
	B.Apply()
end
