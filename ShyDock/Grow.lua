-- For characters whose bars grow as they level (ns.char.grow): a card that offers more bars once you know more
-- abilities than your bars have room for. The steps are L.STEPS in Layout.lua. ns.char.asked is the last step
-- offered, so each is offered once. Adding bars rewrites the layout, which needs a reload.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local G = {}
ns.Grow = G

local W, H = 360, 118
-- y: above the screen's center. inset, top: the drawing's offsets. gap, up, right: the text's gap from the drawing,
-- its rise and its right margin. noteFoot: the note's bottom offset. add, later: button widths. edge: the buttons'
-- margin from the corner.
G.CARD = { y = 160, inset = 12, top = 32, text = UI.TYPE.body, gap = 14, up = 2, right = 10, note = UI.TYPE.small, noteFoot = 14,
	add = 96, later = 76, edge = 8, between = 6 }
G.WAIT = 10   -- seconds after login, so the setup window can open first
local WAIT = 1.5     -- seconds after a spell is learned, since a level up fires several events
local ROWS = { "a second row of bars", "a third row of bars" }

local card, editing, pending

-- Returns the step you need, the step you have and your ability count, or nil when there's nothing to offer.
function G.Want()
	if not (ns.char.grow and ns.Layout.IsActive()) then return nil end
	local L = ns.Layout
	local abilities = L.Abilities()
	local need, now = L.StepFor(abilities), L.StepNow()
	-- ShyKeys' layouts use every bar, however few abilities you know.
	if Shy.Keys and Shy.Keys.Wanted and Shy.Keys.Wanted() then need = math.max(need, L.KEYED) end
	if need <= now or need <= (ns.char.asked or 0) then return nil end
	return need, now, abilities
end

-- Example: "You know 23 abilities. A third row of bars gives them room."
function G.Words(need, now, abilities)
	local L = ns.Layout
	local want, have = L.STEPS[need], L.STEPS[now]
	local more = {}
	local rows = want.rows - have.rows
	if rows == 1 then more[#more + 1] = ROWS[want.rows - 1] elseif rows > 1 then more[#more + 1] = "two more rows of bars" end
	if want.sides > have.sides then more[#more + 1] = "a second side bar" end
	local room = table.concat(more, " and "):gsub("^%l", string.upper)
	local many = #more > 1 or rows > 1
	return ("You know %d abilities. %s%sthem room."):format(abilities, room, many and " give " or " gives ")
end

-- Keeps the HUD from fading out while the card is up.
local function Hold(on)
	local I = Shy.Immersion
	if I and I.Hold then I.Hold("shydock-grow", on) end
end

function G.Hide()
	if card and card:IsShown() then
		card:Hide()
		Hold(false)
	end
end

local function Build()
	card = CreateFrame("Frame", "ShyDockGrow", UIParent)
	card:SetSize(W, H)
	card:SetPoint("CENTER", UIParent, "CENTER", 0, G.CARD.y)
	card:EnableMouse(true)   -- so clicks don't fall through to the world
	card:Hide()
	Shy.Layers.Window(card, "toast")
	UI.Head(card, { title = "More room" })
	local body = UI.Body(card)
	UI.BodyFit(card, W, H)   -- W and H are the body's size; the card grows by what the theme's border needs
	card.drawing = ns.Preview.BarsDrawing(body)
	card.drawing:SetPoint("TOPLEFT", G.CARD.inset, -G.CARD.top)
	card.words = UI.Text(body, "", G.CARD.text)
	card.words:SetPoint("TOPLEFT", card.drawing, "TOPRIGHT", G.CARD.gap, G.CARD.up)
	card.words:SetWidth(W - G.CARD.gap - card.drawing:GetWidth() - G.CARD.gap - G.CARD.right)
	card.words:SetWordWrap(true)
	local later = UI.Text(body, "Turn this off in /shy screen.", G.CARD.note, false, C.dim)
	later:SetPoint("BOTTOMLEFT", G.CARD.right, G.CARD.noteFoot)

	card.add = UI.Button(body, "Add bars", G.CARD.add, function()
		if InCombatLockdown() then return end
		local need = card.need
		ns.char.asked = math.max(ns.char.asked or 0, need)
		G.Hide()
		ns.Layout.Report(ns.Layout.SetUp(nil, nil, { step = need, words = "Your new bars are ready. Reload to show them." }))
	end)
	card.add:SetPoint("BOTTOMRIGHT", -G.CARD.edge, G.CARD.edge)
	UI.SetFill(card.add, C.fill)
	card.later = UI.Button(body, "Not now", G.CARD.later, function()
		ns.char.asked = math.max(ns.char.asked or 0, card.need or 0)
		G.Hide()
	end)
	card.later:SetPoint("RIGHT", card.add, "LEFT", -G.CARD.between, 0)
	UI.PadCard(card, card.add, G.Hide)   -- B only hides it, so it can be offered again
end

local function Busy()
	return InCombatLockdown() or editing or Shy.HUD.IsUnlocked() or (Shy.Setup and Shy.Setup.IsOpen())
end

function G.Check()
	pending = nil
	if Busy() then
		if InCombatLockdown() then
			G.Hide()
			G.asked = true   -- check again after combat
		end
		return
	end
	local need, now, abilities = G.Want()
	if not need then
		G.Hide()
		return
	end
	if not card then Build() end
	card.need = need
	local L = ns.Layout
	card.drawing:Paint(L.STEPS[now], L.STEPS[need])
	card.words:SetText(G.Words(need, now, abilities))
	card.add.text:SetText((L.STEPS[need].rows - L.STEPS[now].rows) + (L.STEPS[need].sides - L.STEPS[now].sides) > 1 and "Add bars" or "Add a bar")
	if not card:IsShown() then
		card:Show()
		Hold(true)
	end
end

function G.Soon()
	if pending then return end
	pending = true
	C_Timer.After(WAIT, G.Check)
end

local started

function G.Start()
	if started then return end
	started = true
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }) do
		events:RegisterEvent(event)
	end
	Shy:On("SHY_SPELLS", function() G.Soon() end)
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	local owed   -- combat hid the card
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			owed = card ~= nil and card:IsShown()
			G.Hide()
		elseif event == "PLAYER_REGEN_ENABLED" then
			if owed or G.asked then G.Soon() end
			owed, G.asked = nil, nil
		else
			G.Soon()
		end
	end)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editing = true
		G.Hide()
	end, G)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = nil
		G.Soon()
	end, G)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on then G.Hide() else G.Soon() end
	end)
	C_Timer.After(G.WAIT, G.Soon)
end

Shy:On("SHY_LOGIN", function() G.Start() end)
