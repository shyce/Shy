-- Setup's Screen step: keep your screen, or pick one of our layouts and its size, bars, gryphons and menu.
--
-- Picks are kept in plan.screen:
--   on         true for one of our layouts, false for your own ("Yours") or one of the game's (`game`)
--   style, size, rows, drawer, bags, gryphons
--   sides      { left =, right = }: true is out, false tucked in its drawer, "off" no bar
--   own        your own layout's bars, used while `on` is false
--   set        which bars you changed by hand. Those are kept when you pick another layout.
--   custom     "own" if you made your layout, "changed" if it's one of ours you've changed, else nil
--   chosen     you picked the layout, so changing your build won't replace it
--   keysWas    the Keys step's pick, saved here while a layout with fewer bars turns your keys off
--
-- Every pick is applied at once (O.Wear). Closing setup without Finish undoes it (the step's PutBack).
-- Hovering only changes text and small drawings. Planning a layout is too slow for that.

local ADDON, ns = ...
local UI = Shy.UI
local S = Shy.Setup
local C = UI.colors
local min, max = math.min, math.max

local O = {}
ns.Offer = O

-- The plan in use, for helpers that only get plan.screen. Every entry point sets it.
local planned
-- Whether your keys (ShyKeys) will be laid out after Finish. They need every action bar. plan.keys.pick is "shy" or
-- "own" to lay them out, "off" to put the old ones back, "skip" to leave them alone.
function O.KeysOn(plan)
	local K = Shy.Keys
	if not K then return false end
	local pick = plan and plan.keys and plan.keys.pick
	if pick == "off" then return false end
	if pick == "shy" or pick == "own" then return true end
	if ns.Preview.Keys.Laid() then return true end
	return K.Wanted ~= nil and K.Wanted() or false
end
local function Keyed() return O.KeysOn(planned) end
-- Whether the page should mention your keys at all.
function O.KeysAbout(plan)
	if not Shy.Keys then return false end
	return O.KeysOn(plan) or ns.Preview.Keys.Laid() or (plan ~= nil and plan.screen ~= nil and plan.screen.keysWas ~= nil)
end
-- Restores the keys pick saved in keysWas. Returns false if there was none.
function O.KeysBack(plan)
	local pick = plan.screen
	if not (pick and pick.keysWas ~= nil and plan.keys) then return false end
	plan.keys.pick, pick.keysWas = pick.keysWas, nil
	return true
end
-- Turns your keys off for a layout with too few bars, and back on for one that has them all. `keep` is the Keep keys
-- switch: true or false. nil decides by the layout.
function O.KeysFor(plan, keep)
	local pick = plan.screen
	if not (pick and pick.on and Shy.Keys and plan.keys) then return end
	local style = pick.style or ns.Layout.Style()
	if keep == nil then keep = ns.Preview.HoldsKeys(style) and pick.keysWas ~= nil or nil end
	if keep then
		if not O.KeysBack(plan) and not O.KeysOn(plan) then
			plan.keys.pick = ns.Preview.Keys.Laid() and "skip" or "shy"
		end
	elseif not ns.Preview.HoldsKeys(style) and O.KeysOn(plan) then
		pick.keysWas = plan.keys.pick or "skip"
		plan.keys.pick = "off"
	end
end

local ROWS = { "One", "Two", "Three" }
local LOCKED = 0.4   -- alpha of a choice you can't change
local function Rows(pick)
	return Keyed() and #ROWS or pick.rows or #ROWS
end
local function SideOff(pick, side)
	return not Keyed() and pick.sides ~= nil and pick.sides[side] == "off"
end

-- Returns the picked bars as a P.Steps table, which is the same table for the same bars, so drawings can compare it with
-- ==.
local function Bars(pick)
	local P, rows = ns.Preview, Rows(pick)
	local right, left = not SideOff(pick, "right"), not SideOff(pick, "left")
	if not Keyed() then
		local look = planned and planned.theme and planned.theme.look
		right, left = P.SidesFit(pick.size, pick.style or ns.Layout.Style(), rows, P.From(look), right, left, P.Used())
	end
	return P.Steps(rows, right, left)
end

-- Returns how many rows are on now, and marks side bars that are off in `sides`.
local function BarsNow(sides)
	local on = ns.Layout.Toggles()
	local rows = on[2] and 3 or on[1] and 2 or 1
	if not on[3] then sides.right = "off" end
	if not on[4] then sides.left = "off" end
	return rows
end

-- Your own layout's bars. `right` is action bar 4 and `left` is 5, though the game puts both at the right.
local function OwnNow()
	local on = ns.Layout.Toggles()
	return { bar2 = on[1] and true or false, bar3 = on[2] and true or false, right = on[3] and true or false,
		left = on[4] and true or false }
end
local function OwnRows(own) return own.bar3 and 3 or own.bar2 and 2 or 1 end
-- Switches the game's bars to match `own`. Returns true if any changed.
local function OwnBars(own)
	if not own or InCombatLockdown() then return false end
	if Keyed() then own = { bar2 = true, bar3 = true, right = true, left = true } end
	local Bars = Shy.Bars
	local want = { bar2 = own.bar2 and true or false, bar3 = own.bar3 and true or false, bar4 = own.right and true or false,
		bar5 = own.left and true or false }
	local differ = false
	for id, on in pairs(want) do
		if Bars.On(id) ~= on then differ = true end
	end
	if not differ then return false end
	-- The bars only show once the server confirms, so arrange things round them then.
	Bars.Want(want, { by = "console", done = function()
		if not InCombatLockdown() then ns.T:Apply() end
	end })
	return true
end

-- Whether the game's bars already match the picks.
local function BarsStand(pick)
	local want = Bars(pick)
	local on = ns.Layout.Toggles()
	return (on[1] and true or false) == want.bar2 and (on[2] and true or false) == want.bar3
		and (on[3] and true or false) == want.right and (on[4] and true or false) == want.left
end

-- Returns the row of the picked game layout, or of your own version of a layout (Preview.FirstCards), or nil.
local rowsById
local function Game(pick)
	if not pick.game then return nil end
	if not rowsById then
		local _, rows = ns.Preview.FirstCards(function() return ns.Layout.Previewing() end)
		rowsById = rows
	end
	return rowsById[pick.game]
end

-- Returns what's yours about the layout you're on: "own" and its name if you made it in Edit Mode, "changed" if it's
-- your version of one of ours or the game's, else nil. Don't call it while another one is being tried.
local function Mine()
	local L = ns.Layout
	local custom, named = L.Custom()
	return custom or L.Changed() and "changed" or nil, named
end

-- Returns the warning for this pick, or nil.
function O.Costs(pick)
	if not pick.on then return nil end
	local ok, why = ns.Layout.CanSetUp()
	if not ok then return ns.Layout.Words(why) end
	return pick.custom == "own" and "This replaces your layout. Yours stays in Edit Mode's list." or nil
end

-- Page sizes.
--   ROOM, ROOM_LEAST  default and least page height
--   BODY              top of the page to below the tabs
--   GAP               below the row over the cards
--   STRIPS            least rows of cards in view
--   SMALL             fewer cards per row on pages narrower than `under`
--   CAPTION, GROUP    a caption's height, the space before the next group
--   NAMES             width of the label column
--   CHOICE, PAIR      a choice's width, and one with two options
--   SEG, BETWEEN      a choice's height, the space between two
--   NOTE, EACH        the space above a note, a note line's height
--   DRAWING           space between a choice and its small drawing
--   SNAP              seconds to wait for the game to show or hide a bar before drawing your screen
local M = { ROOM = 480, ROOM_LEAST = 240, BODY = 48, GAP = 12, STRIPS = 1, CAPTION = 26,
	GROUP = 22, NAMES = 96, CHOICE = 320, PAIR = 214, SEG = 26, BETWEEN = 8, NOTE = 6, EACH = 15, DRAWING = 28, SNAP = 0.5 }

-- `drawers` and `tries` are what hovering a menu or bags choice previews, by index.
local BAGS = { { key = "window", text = "In my bags" }, { key = "screen", text = "With the menu" },
	drawers = { { drawer = false }, { drawer = true } }, tries = { { bags = "window" }, { bags = "screen" } } }

-- Returns ShyBags if it's running, or nil.
local function Keeper()
	local bags = Shy.addons.Bags
	return bags and bags.BagButtons and bags.SetBagButtons and bags or nil
end

local function MenuWords(drawer)
	return drawer and "The menu tucks under the guide until you point at it." or "The menu stays out under the minimap."
end
local function BagWords(keeper, where, drawer)
	if where == "screen" then
		return (drawer and "The bag bar tucks into the drawer with the menu." or "The bag bar sits under the menu.")
			.. " Click a bag to open them all."
	end
	local key = keeper.BagsKey and keeper:BagsKey()
	return "Each bag gets a slot beside your items. " .. (key and (key .. " opens your bags.") or "No key opens your bags yet.")
end

local SIDES = { { key = "left", text = "Left" }, { key = "right", text = "Right" } }
-- A side bar's choices. The keys are the values in plan.screen.sides.
local OUT = { { key = "off", text = "Off" }, { key = false, text = "Toggle" }, { key = true, text = "On" } }
function OUT.At(key)
	for i, out in ipairs(OUT) do
		if out.key == key then return i end
	end
end
O.SIDE_CHOICES = OUT

local function SidesThere(size, style, rows, from)
	return ns.Preview.SidesThere(size, style, rows, from)
end

-- `out` and `there` have left and right. there.rows is true when the side bars are extra rows over the main ones.
local function SideWords(out, there)
	if not (there.left or there.right) then return "This layout has no side bars." end
	local both = there.left and there.right
	local tucked = (there.left and not out.left) or (there.right and not out.right)
	if there.rows then
		local words = both and "Your side bars are rows over your bars." or "Your side bar is a row over your bars."
		return tucked and (words .. " Rows have no drawer, so it stays out.") or words
	end
	if tucked then return "Tucked away, it slides out when you point at its handle." end
	return both and "Both side bars are beside your bars." or "The side bar is beside your bars."
end

-- UI.Segmented that also calls look(index) on hover, and look(nil) when the mouse leaves.
local function Choice(parent, labels, width, get, set, look)
	local seg = UI.Segmented(parent, labels, get, set, { width = width, height = M.SEG })
	for i, b in ipairs(seg.buttons) do
		b:HookScript("OnEnter", function() look(i) end)
		b:HookScript("OnLeave", function() look(nil) end)
	end
	return seg
end

local function Label(parent, text)
	return UI.Text(parent, text, UI.TYPE.note, false, C.text)
end

-- Sets the picked layout's rows and side bars, except those in pick.set. Bars with buttons on them are included.
function O.Dress(pick)
	pick.sides = pick.sides or {}
	local sides = pick.sides
	local rows, left, right = ns.Console.Carry(pick.style or ns.Layout.Style(), pick.rows, sides.left ~= nil and sides.left ~= "off",
		sides.right ~= nil and sides.right ~= "off", pick.set, ns.Preview.Used())
	pick.rows = rows
	-- A side bar you had tucked away stays tucked.
	for key, there in pairs({ left = left, right = right }) do
		if not there then
			sides[key] = "off"
		elseif sides[key] ~= false then
			sides[key] = true
		end
	end
end

-- Fills pick.set: bars that differ from the layout's were changed by hand.
local function Yours(pick)
	local sides = pick.sides
	pick.set = ns.Console.SetByHand(pick.style or ns.Layout.Style(), pick.rows, sides.left ~= "off", sides.right ~= "off",
		ns.Preview.Used())
end

-- The drawing of your own screen. Shared by every page, since one built while another layout is tried can't draw it.
local LIVE = { pages = setmetatable({}, { __mode = "k" }) }

-- Builds the page. `room` is the height in view. f:Fit(height) changes it.
function O.Build(parent, width, plan, room)
	local L, P = ns.Layout, ns.Preview
	local f = CreateFrame("Frame", nil, parent)
	planned = plan
	room = max(M.ROOM_LEAST, room or M.ROOM)
	local pointing, pointed                    -- the group ("bars" or "menu") and the choice under the mouse
	local st = {}                              -- what the last Refresh worked out, for hovers to read
	local tried = {}
	local function Look() return plan.theme and plan.theme.look end
	local function Pick(field, value)
		local pick = plan.screen
		pick.game = nil
		-- Our layouts start without gryphons, unless you chose them here.
		if field == "gryphons" then
			pick.gryphonsSet = true
		elseif not pick.gryphonsSet and (field == "style" or not pick.on) then
			pick.gryphons = false
		end
		local fresh = field == "style" or not pick.on
		pick.on, pick[field] = true, value
		if field == "style" then pick.chosen = true end
		if field == "rows" then
			pick.set = pick.set or {}
			pick.set.rows = true
		end
		if fresh then O.Dress(pick) end
		if field == "style" then O.KeysFor(plan) end
		O.Wear(plan)
		f:Refresh()
	end
	-- Nothing is lit for choices only our layouts have.
	local function Lit(i) return plan.screen.on and i end
	plan.screen.own = plan.screen.own or OwnNow()
	local function Own() return not plan.screen.on end

	-- Draws your screen for the Yours card. Skipped while another layout is tried: the screen isn't yours then.
	local gallery
	local function Snap()
		if L.Previewing() then return end
		LIVE.list, LIVE.wide, LIVE.tall = P.Blocks.Live(LIVE.list)
		gallery:Live(LIVE.list, LIVE.wide, LIVE.tall)
	end
	local function OwnWear()
		O.Wear(plan)
		f:Refresh()
		-- The game waits for the server before it shows or hides a bar.
		C_Timer.After(M.SNAP, function()
			if f:IsVisible() then Snap() end
		end)
	end

	local first, games = P.FirstCards(function() return L.Previewing() end)
	local function TryGame(game)
		if InCombatLockdown() or game.here and game.here() then return end
		plan.screen.on, plan.screen.chosen, plan.screen.game = false, nil, game.id
		O.KeysBack(plan)
		O.Wear(plan)
		f:Refresh()
	end
	-- The first card: back to what you had, whether that's one of our layouts as designed or a screen of your own.
	local function Yours()
		local pick, had = plan.screen, plan.screen.had
		if had and had.active and not pick.custom then
			pick.size = had.size
			return Pick("style", had.style)
		end
		pick.on, pick.game = false, nil
		O.KeysBack(plan)
		O.Wear(plan)
		f:Refresh()
	end

	local TABS = { "Layouts", "Size", "Bars and menu" }
	local own = Shy.Pieces and Shy.Pieces.Of("Dock") or {}
	if #own > 0 then TABS[#TABS + 1] = "Extras" end
	local pages, open = {}, 1
	for i = 1, #TABS do
		local page = CreateFrame("Frame", nil, f)
		page:SetPoint("TOPLEFT", 0, -M.BODY)
		page:SetSize(width, 1)
		page:Hide()
		pages[i] = page
	end
	local layoutsPage, sizePage, barsPage, extrasPage = pages[1], pages[2], pages[3], pages[4]
	-- The last group on the bars page.
	local menuPage = CreateFrame("Frame", nil, barsPage)
	menuPage:SetSize(width, 1)

	-- For layouts with fewer bars than your keys need: add the bars, or let the keys go.
	local keepKeys = P.KeepKeys(layoutsPage, function(keep)
		O.KeysFor(plan, keep)
		O.Wear(plan)
		f:Refresh()
	end)
	local function SetSide(key, out)
		local pick = plan.screen
		pick.sides = pick.sides or { left = true, right = true }
		pick.sides[key] = out
		pick.set = pick.set or {}
		pick.set[key] = true
		Pick("sides", pick.sides)
	end
	-- Returns which side bars the picked layout has room for. nil if it only shows its bars on hover.
	local function SidesHere()
		local pick = plan.screen
		local style = pick.style or L.Style()
		local role = ns.Console.ROLE[style]
		if role ~= nil and role.reveal == true then return nil end
		local rows, from = Rows(pick), P.From(Look())
		local there = SidesThere(pick.size, style, rows, from)
		-- Some layouts only have side bars with a certain number of rows.
		local right, left = P.SidesFit(pick.size, style, rows, from, true, true, P.Used())
		if right and left and P.Sided(style) then return there end
		return { left = left and there.left, right = right and there.right, rows = there.rows }
	end
	-- The same rows and side bar choices as the Bars tab, at the right end of the row over the cards.
	local strip = P.BarsStrip(layoutsPage, function()
		local pick = plan.screen
		local there = SidesHere() or {}
		return Rows(pick), there.left and not SideOff(pick, "left"), there.right and not SideOff(pick, "right")
	end, function(field, value)
		if Keyed() then return f:Refresh() end
		if field == "rows" then return Pick("rows", value) end
		-- Turned off and on again, a side bar goes back in its drawer if it was tucked away there.
		local pick = plan.screen
		local was = pick.sides and pick.sides[field]
		pick.tucked = pick.tucked or {}
		if was ~= "off" then pick.tucked[field] = was == false end
		if not value then return SetSide(field, "off") end
		SetSide(field, not pick.tucked[field])
	end, function(side)
		local there = SidesHere()
		return there ~= nil and there[side] == true
	end, function()
		if not plan.screen.on or plan.screen.game then return P.KEYS_LINE.pick, true end
		return Keyed() and P.KEYS_LINE.locked or nil
	end, function()
		return P.Sided(plan.screen.style or L.Style())
	end)
	-- The row over the cards: where the map goes, Keep keys, your bars. Dimmed, never hidden, so the cards don't move.
	local ways = P.WaysBar(layoutsPage, width, function() return plan.screen.style or L.Style() end,
		function(way) Pick("style", way) end, strip, keepKeys)
	ways:SetPoint("TOPLEFT")
	local cardsAt = ways:GetHeight() + M.GAP

	gallery = P.Gallery(layoutsPage, width, max(1, room - M.BODY - cardsAt), { keep = first, look = Look, head = false,
		keys = function() return O.KeysAbout(plan) end,
		pick = function(id)
			if games[id] then return TryGame(games[id]) end
			if id ~= P.YOURS.id then
				-- The layout in use is set up again as designed, once for each try (O.Wear).
				plan.screen.again = not L.Previewing() or L.Changed()
				return Pick("style", id)
			end
			Yours()
		end })
	gallery:SetPoint("TOPLEFT", 0, -cardsAt)
	if LIVE.list then gallery:Live(LIVE.list, LIVE.wide, LIVE.tall) end

	local extras
	if extrasPage then
		extras = Shy.Pieces.Panel(extrasPage, width, plan, own, nil, max(2, #own))
		extras:SetPoint("TOPLEFT")
		extras.changed = function() f:Refresh() end
		extrasPage:SetHeight(extras:GetHeight())
	end

	-- The Bars and menu tab: groups with a caption, a row per choice and a note below.
	local keeper = Keeper()
	local hasBags = keeper ~= nil and plan.screen.bags ~= nil
	local function Caption(page, text, y)
		local head = Shy.Hub.Caption(page, width, text)
		head:SetPoint("TOPLEFT", 0, y)
		page.caption = head
		return y - M.CAPTION
	end
	local function Row(page, label, seg, y)
		label:ClearAllPoints()
		label:SetPoint("LEFT", page, "TOPLEFT", 0, y - M.SEG / 2)
		seg:ClearAllPoints()
		seg:SetPoint("TOPLEFT", page, "TOPLEFT", M.NAMES, y)
		return y - M.SEG - M.BETWEEN
	end
	local notes = {}
	local function Noted(page, group)
		local note = UI.Text(page, "", UI.TYPE.note, false, C.dim)
		note:SetWidth(width)
		note:SetJustifyH("LEFT")
		note:SetWordWrap(true)
		notes[group] = note
		return note
	end
	local rowsName, gryphonsName = Label(barsPage, "Rows"), Label(barsPage, "Gryphons")
	local menuName = Label(menuPage, "Menu")
	local sideNames = {}
	for _, side in ipairs(SIDES) do sideNames[side.key] = Label(barsPage, side.text) end
	local bagName = hasBags and Label(menuPage, "Bags") or nil
	local choice = min(M.CHOICE, width - M.NAMES)
	-- Previews a hovered choice in its group's note and small drawing.
	local function Point(group, which)
		pointing, pointed = which ~= nil and group or nil, which
		f:Tell()
	end

	local sizes = P.Sizes(sizePage, width, { look = Look, pick = function(size) Pick("size", size) end })
	sizes:SetPoint("TOPLEFT")
	Noted(sizePage, "size"):SetPoint("TOPLEFT", sizes, "BOTTOMLEFT", 0, -M.GAP)
	sizePage:SetHeight(sizes:GetHeight() + M.GAP + M.EACH)
	local y = 0

	y = Caption(barsPage, "Bars", y)
	local rows = Choice(barsPage, ROWS, choice, function()
		if Own() then return OwnRows(plan.screen.own) end
		return Lit(Rows(plan.screen))
	end, function(i)
		if Keyed() then return f:Refresh() end
		if Own() then
			plan.screen.own.bar2, plan.screen.own.bar3 = i >= 2, i >= 3
			return OwnWear()
		end
		Pick("rows", i)
	end, function(i) Point("bars", i and "rows") end)
	y = Row(barsPage, rowsName, rows, y)
	local sidesTop = y
	local gryphons = Choice(barsPage, { "On", "Off" }, min(M.PAIR, choice), function()
		return plan.screen.gryphons ~= false and 1 or 2
	end, function(i)
		if Own() then
			plan.screen.gryphons, plan.screen.gryphonsSet = i == 1, true
			return OwnWear()
		end
		Pick("gryphons", i == 1)
	end, function(i) Point("bars", i and "gryphons") end)
	local sides = {}
	for _, side in ipairs(SIDES) do
		local tries = {}
		for i, out in ipairs(OUT) do tries[i] = out.key ~= "off" and { side = side.key, out = out.key } or "side" end
		sides[side.key] = Choice(barsPage, { OUT[1].text, OUT[2].text, OUT[3].text }, choice, function()
			if Own() then return OUT.At(plan.screen.own[side.key] and true or "off") end
			local out = plan.screen.sides
			local now = out and out[side.key]
			if SideOff(plan.screen, side.key) then return Lit(OUT.At("off")) end
			if now == false then return Lit(OUT.At(false)) end
			return Lit(OUT.At(true))
		end, function(i)
			if OUT[i].key == "off" and Keyed() then return f:Refresh() end
			if Own() then
				if OUT[i].key == false then return f:Refresh() end
				plan.screen.own[side.key] = OUT[i].key ~= "off"
				return OwnWear()
			end
			SetSide(side.key, OUT[i].key)
		end, function(i) Point("bars", i and tries[i]) end)
		-- Tooltips say why a dimmed choice can't be picked.
		local off, tuck = sides[side.key].buttons[OUT.At("off")], sides[side.key].buttons[OUT.At(false)]
		off:HookScript("OnEnter", function(b)
			if Keyed() then UI.Tip(b, "Off", "Your keys use this bar, so it stays on.") end
		end)
		tuck:HookScript("OnEnter", function(b)
			if Own() then UI.Tip(b, "Toggle", "Only our layouts have a drawer to tuck it into.") end
		end)
	end
	local sideDrawing = P.SidesDrawing(barsPage)
	Noted(barsPage, "bars")
	do
		local at = sidesTop
		for _, side in ipairs(SIDES) do at = Row(barsPage, sideNames[side.key], sides[side.key], at) end
		sideDrawing:SetPoint("LEFT", barsPage, "TOPLEFT", M.NAMES + choice + M.DRAWING, (sidesTop + at + M.BETWEEN) / 2)
		at = Row(barsPage, gryphonsName, gryphons, at)
		at = at + M.BETWEEN - M.NOTE
		notes.bars:SetPoint("TOPLEFT", 0, at)
		at = at - 2 * M.EACH - M.GROUP
		menuPage:SetPoint("TOPLEFT", 0, at)
		sidesTop = at   -- now where the menu group starts, for barsPage's height below
	end

	y = Caption(menuPage, hasBags and "Menu and bags" or "Menu", 0)
	local menu = Choice(menuPage, { "Out", "In a drawer" }, choice, function()
		return Lit(plan.screen.drawer and 2 or 1)
	end, function(i) Pick("drawer", i == 2) end, function(i) Point("menu", i and BAGS.drawers[i]) end)
	y = Row(menuPage, menuName, menu, y)
	local bagChoice, bagDrawing
	if hasBags then
		bagChoice = Choice(menuPage, { BAGS[1].text, BAGS[2].text }, choice, function()
			return plan.screen.bags == "screen" and 2 or 1
		end, function(i)
			if Own() then
				plan.screen.bags = BAGS[i].key
				return OwnWear()
			end
			Pick("bags", BAGS[i].key)
		end, function(i) Point("menu", i and BAGS.tries[i]) end)
		bagDrawing = P.BagsDrawing(menuPage)
		bagDrawing:SetPoint("LEFT", menuPage, "TOPLEFT", M.NAMES + choice + M.DRAWING, y - M.SEG / 2)
		bagDrawing:SetShown(width >= M.NAMES + choice + M.DRAWING + bagDrawing:GetWidth())
		y = Row(menuPage, bagName, bagChoice, y)
	end
	Noted(menuPage, "menu"):SetPoint("TOPLEFT", 0, y + M.BETWEEN - M.NOTE)
	menuPage:SetHeight(-(y + M.BETWEEN - M.NOTE) + M.EACH)
	barsPage:SetHeight(-sidesTop + menuPage:GetHeight())

	-- The cards fill the room there is. Other tabs are as tall as their content.
	local function Lay()
		local tall = max(gallery:Needs(M.STRIPS), room - M.BODY - cardsAt)
		gallery:Fit(tall)
		layoutsPage:SetHeight(cardsAt + tall)
		f:SetSize(width, max(room, M.BODY + pages[open]:GetHeight()))
	end
	-- Only while their tab is open.
	local function DrawSizes()
		if pages[open] == sizePage and st.style then sizes:Draw(st.style, st.wears, st.from) end
	end
	local tabs = UI.Tabs(f, TABS, function(i)
		open = i
		for j, page in ipairs(pages) do page:SetShown(j == i) end
		gallery.search:SetShown(i == 1)
		DrawSizes()
		Lay()
	end, width, 15)
	tabs:SetPoint("TOPLEFT")
	-- On a narrow page the search goes in the row over the cards.
	if ways.tight then ways:Find(gallery.search) else UI.GallerySearchOnTabs(gallery, f, tabs, width, 0) end

	f.gallery, f.ways, f.tabs, f.pages, f.notes = gallery, ways, tabs, pages, notes
	f.keys, f.strip = keepKeys, strip
	f.sizes, f.sides, f.menu, f.bags, f.rows, f.gryphons, f.options = sizes, sides, menu, bagChoice, rows, gryphons, barsPage
	f.sideNames, f.sideDrawing, f.bagDrawing, f.extras = sideNames, sideDrawing, bagDrawing, extras

	-- Called when the window's height changes.
	function f:Fit(tall)
		tall = max(M.ROOM_LEAST, tall)
		if tall == room then return end
		room = tall
		Lay()
	end

	-- Returns a group's note, as if the hovered choice was picked.
	local function Note(group)
		local pick = plan.screen
		local at = pointing == group and pointed or nil
		if group == "size" then
			return st.mine and "Only our layouts have sizes." or ""
		elseif group == "bars" then
			if st.sided and type(at) == "table" then
				tried.left, tried.right = st.out.left, st.out.right
				tried[at.side] = at.out
				return SideWords(tried, st.drawn)
			end
			return st.bars or ""
		end
		local drawer, where = pick.drawer, pick.bags
		if type(at) == "table" then
			if at.drawer ~= nil then drawer = at.drawer end
			where = at.bags or where
		end
		if st.mine then
			return (bagChoice and (BagWords(keeper, where, false) .. " ") or "") .. "Only our layouts have the menu drawer."
		end
		return MenuWords(drawer) .. (bagChoice and (" " .. BagWords(keeper, where, drawer)) or "")
	end
	f.Note = Note

	-- Updates the notes and small drawings. Runs on every hover, so it uses what Refresh left in `st`.
	function f:Tell()
		local pick = plan.screen
		if not st.style then return end
		-- The warning shows as the page's lead text.
		local costs = O.Costs(pick)
		if st.costs ~= costs then
			st.costs = costs
			S.Relabel()
		end
		for group, note in pairs(notes) do note:SetText(Note(group)) end
		local at = pointing and type(pointed) == "table" and pointed or nil
		if st.out then
			tried.left, tried.right = st.out.left, st.out.right
			if at and at.side then tried[at.side] = at.out end
			sideDrawing:Paint(tried, st.drawn)
		end
		if bagDrawing then bagDrawing:Paint(at and at.bags or pick.bags) end
	end

	function f:Refresh()
		local pick = plan.screen
		local active, inUse = L.IsActive(), L.Style()
		local style = pick.style or inUse
		local mine, game = not pick.on, pick.game ~= nil
		local from = P.From(Look())
		st.mine, st.style = mine, style
		if not LIVE.list then Snap() end
		-- The first card is lit until another is on screen or picked. "In use" stays on it.
		local first, had = P.YOURS.id, pick.had
		if not L.Previewing() then P.OnNow() end
		gallery:Check()
		gallery:Again(first)
		local stands = mine or not L.Previewing() and active and not pick.custom and had and had.style == style
		gallery:Set(pick.game or stands and first or style, first)
		gallery:Keys()
		local keyed, ours = Keyed(), not (mine or game)
		ways:Refresh(ours)
		keepKeys:Tell(O.KeysAbout(plan), ours and style or nil, keyed)
		st.wears, st.from = Bars(pick), from
		-- Bars added for your keys, drawn in gold.
		local added = ours and keyed and not P.HoldsKeys(style)
			and P.Gained(P.Steps(pick.rows or #ROWS, not (pick.sides and pick.sides.right == "off"),
				not (pick.sides and pick.sides.left == "off"))) or nil
		gallery:Draw(pick.size, st.wears, from, added)
		sizes:Set(pick.size, active and L.Size() or nil, mine)
		DrawSizes()
		for i = 2, #TABS do tabs:SetLocked(i, game and (Game(pick) and Game(pick).key and "Your version keeps the ones it had."
			or "The game's layouts have none of these.") or nil) end

		-- Your own layout has no menu drawer.
		menu:SetAlpha(mine and LOCKED or 1)
		for _, b in ipairs(menu.buttons) do b:EnableMouse(not mine) end
		menu:Refresh()
		if bagChoice then bagChoice:Refresh() end
		if extras then extras:Refresh() end

		local out = pick.sides or { left = true, right = true }
		st.out = st.out or {}
		st.out.left, st.out.right = out.left ~= false, out.right ~= false
		local there = SidesHere() or SidesThere(pick.size, style, Rows(pick), from)
		local role = ns.Console.ROLE[style]
		local revealed = role ~= nil and role.reveal == true
		rows:Refresh()
		-- Your keys need every bar, so you can't pick rows or turn a side bar off. A dimmed Off still takes the mouse
		-- for its tooltip.
		rows:SetAlpha(keyed and LOCKED or 1)
		for _, b in ipairs(rows.buttons) do b:EnableMouse(not keyed) end
		st.here = st.here or {}
		for _, side in ipairs(SIDES) do
			local here = mine or (there[side.key] and not revealed)
			st.here[side.key] = here and true or false
			sides[side.key]:SetAlpha(here and 1 or LOCKED)
			for _, b in ipairs(sides[side.key].buttons) do b:EnableMouse(here and true or false) end
			sides[side.key].buttons[OUT.At("off")]:SetAlpha(keyed and LOCKED or 1)
			sides[side.key].buttons[OUT.At(false)]:SetAlpha(mine and LOCKED or 1)
			sides[side.key]:Refresh()
		end
		gryphons:Refresh()
		st.drawn = st.drawn or {}
		st.drawn.left, st.drawn.right = there.left and not SideOff(pick, "left"), there.right and not SideOff(pick, "right")
		st.drawn.rows = there.rows
		if mine then
			st.out.left, st.out.right = true, true
			st.drawn.left, st.drawn.right = pick.own.left, pick.own.right
		end
		local drawn = st.drawn
		sideDrawing:SetShown((drawn.left or drawn.right) and (st.here.left or st.here.right)
			and width >= M.NAMES + choice + M.DRAWING + sideDrawing:GetWidth())
		local words
		st.sided = false
		if mine then
			words = keyed and "Your keys need every bar, so these stay on." or ""
		elseif keyed then
			words = "Your keys need every bar: three rows, and both side bars for the number row. Only the bars your "
				.. "layout is missing are added. Everything else stays as you picked it."
		elseif revealed then
			words = "Side bars show with your other bars while you point at them."
		elseif not (drawn.left or drawn.right) then
			words = (there.left or there.right) and "No side bars." or "This layout has no side bars."
		else
			words, st.sided = SideWords(st.out, drawn), true
		end
		st.bars = words
		self:Tell()
		if open ~= 1 then Lay() end
	end
	f:SetScript("OnShow", Snap)
	LIVE.pages[f] = true
	tabs:Select(1)
	return f
end

-- Redraws the Yours card after something on screen moved or changed size. Waits while you're dragging.
local function Redraw()
	LIVE.due = nil
	local A = ns.Arrange
	if A and A.AfterDrop and A.AfterDrop(Redraw) then return end
	for page in pairs(LIVE.pages) do
		if page:IsVisible() then page:GetScript("OnShow")(page) end
	end
end
local function Moved(box)
	if LIVE.due or (box and box.window) then return end
	for page in pairs(LIVE.pages) do
		if page:IsVisible() then
			LIVE.due = true
			C_Timer.After(0, Redraw)
			return
		end
	end
end
Shy:On("SHY_HUD_MOVED", Moved)
Shy:On("SHY_HUD_RESIZED", Moved)

local Change = Shy.Settings.Change

local function SetMenu(drawer, bags)
	Change("Dock", "menuDrawer", drawer and true or false)
	if bags then Change("Bags", "bagButtons", bags) end
end

-- Puts each side bar out or in its drawer. This is saved per layout, so only call it while the picked one is in use.
local function SetSides(sides)
	if not sides then return end
	for _, key in ipairs({ "left", "right" }) do
		-- Your keys turn an "off" bar back on. Show it rather than hide it in a drawer.
		local pin = sides[key]
		if pin == "off" and Keyed() then pin = true end
		if pin ~= nil and pin ~= "off" then Change("Dock", "side." .. key, pin) end
	end
end

-- Saves the picks that belong to a profile. If setup switches profile, this runs after the reload (the step's Later).
local function Keep(answers)
	SetMenu(answers.drawer, answers.bags)
	if answers.gryphons ~= nil then ns.SetGryphons(answers.gryphons, answers.asked) end
end

local worn        -- what you had when setup opened (the step's Worn). nil while it's closed.
local triedGame   -- the game layout O.Wear last put on screen

-- Whether the screen already matches the picks.
local function Standing(pick)
	local L, keeper = ns.Layout, Keeper()
	return L.IsActive() and not L.IsStale() and L.Size() == pick.size and L.Style() == (pick.style or L.Style())
		and (ns.T.db.menuDrawer ~= false) == (pick.drawer and true or false)
		and not (keeper and pick.bags and keeper:BagButtons() ~= pick.bags) and BarsStand(pick)
end

-- Game features our layouts have a place for. The cooldown manager isn't here because Layout.Switch turns it on.
local PIECES = { "damageMeter" }
local function Pieces(on)
	local changed = false
	for _, key in ipairs(PIECES) do
		if S.Live and S.Live(key, on) then changed = true end
	end
	return changed
end

-- Our layouts turn the damage meter on, whatever the game settings page says. Setup.Picked reads plan.claimed.
local function Claim(plan)
	plan.claimed = plan.claimed or {}
	local row = not plan.screen.on and Game(plan.screen)
	local ours = plan.screen.on or row and row.style ~= nil
	for _, key in ipairs(PIECES) do plan.claimed[key] = ours and true or nil end
end

-- Puts the picks on screen.
function O.Wear(plan)
	planned = plan
	local L, pick = ns.Layout, plan.screen
	local again = pick.again   -- set by a click on a layout's card: lay it out even if it's in use already
	pick.again = nil
	Claim(plan)
	if not worn or InCombatLockdown() then return end
	if not pick.on and pick.game then
		if L.Previewing() and triedGame == pick.game then return end
		local game = Game(pick)
		triedGame = nil
		if game and not (game.here and game.here()) and L.Report(ns.Preview.WearRow(game, function()
			ns.T:Apply()
			Shy:Fire("SHY_CONSOLE")
		end)) then triedGame = pick.game end
		return
	end
	if not pick.on then
		-- Back to your own layout, with the bars, gryphons and bag buttons picked here.
		Pieces(false)
		if L.Previewing() then L.Unpreview() end
		if not pick.gryphonsSet then pick.gryphons = worn.gryphons end
		if pick.gryphons ~= nil then ns.SetGryphons(pick.gryphons) end
		SetMenu(worn.drawer, pick.bags or worn.bags)
		OwnBars(pick.own)
		ns.T:Apply()
		return
	end
	triedGame = nil   -- or picking that game layout again would do nothing
	-- The meter and gryphons go first because the layout leaves room for them.
	local function Racks() SetSides(pick.sides) end
	local switched = Pieces(true)
	local gryphed = pick.gryphons ~= nil and ns.SetGryphons(pick.gryphons)
	if not again and not switched and not gryphed and Standing(pick) or not L.CanSetUp() then
		Racks()
		Shy:Fire("SHY_CONSOLE")
		return
	end
	SetMenu(pick.drawer and true or false, pick.bags)
	-- grow = false: some older characters still get bars as they level (Grow.lua). This turns that off.
	L.Wear(pick.size, pick.style, { grow = false, step = Bars(pick), settle = switched }, function()
		ns.T:Apply()
		Racks()
		Shy:Fire("SHY_CONSOLE")
	end)
end

-- Returns the layout in use. Don't call it while another one is being tried.
local function Had()
	local L = ns.Layout
	local active = L.IsActive()
	return { active = active, stale = active and L.IsStale(), size = L.Size(), style = L.Style() }
end

local function Named(style, size)
	return ns.Preview.STYLES[style or ns.Layout.Style()] .. ", " .. ns.Preview.NAMES[size]:lower()
end

local SUITED = { damage = "center", healer = "healer", tank = "tank" }
local WHY = { center = "you deal damage", healer = "you're a healer", healerside = "you're a healer", tank = "you're a tank" }

-- Returns the layout for your build's role. nil until you've picked a build in setup or spent a talent point.
local function Suited(plan)
	local Build = Shy.Build
	if not Build then return nil end
	local build
	if plan.talents and plan.talents.picked and Build.Planned then
		build = Build.Planned(plan)
	elseif Build.Spent and Build.Spent() > 0 then
		build = Build.Played()
	end
	local style = build and SUITED[build.role]
	-- The healer layout needs a wide screen.
	if style == "healer" and not ns.Console.Fits(style, UIParent:GetWidth(), UIParent:GetHeight()) then style = "healerside" end
	return style and ns.Console.STYLES[style] and style or nil
end
O.Suited = Suited

S.Step({
	id = "screen", order = 20, title = "Screen", guided = true,
	ask = "How do you want your screen laid out?",
	lead = function(plan)
		local costs = plan.screen and O.Costs(plan.screen)
		if costs then return UI.Wrap(C.alert, costs), true end   -- true shows it in a short window too
		local words = "Pick a layout and a size for your bars and chat. The pictures show how your screen will look."
		local suited = plan.screen and plan.screen.suited
		if suited and plan.screen.style == suited then
			words = words .. " The " .. ns.Preview.STYLES[suited] .. " layout is picked because " .. WHY[suited] .. "."
		end
		return words
	end,
	-- Runs when you pick another build. Changes the suggested layout if you've never set one up or picked one here.
	Follow = function(plan)
		planned = plan
		local pick = plan.screen
		if not pick or pick.chosen or ns.char.style ~= nil then return end
		local suited = Suited(plan)
		pick.suited, pick.style = suited, suited or pick.base
		if pick.on then O.Dress(pick) end
	end,
	brief = function(plan)
		local pick = plan.screen
		if not pick.on then
			local game, now = Game(pick), ns.Preview.OnNow()
			if game then return game.said or game.title end
			return now.own and now.title .. ", custom" or now.title
		end
		return Named(pick.style, pick.size)
	end,
	-- What Finish will replace, or nil.
	now = function(plan)
		local pick, had = plan.screen, plan.screen.had
		if not pick.on or not had then return nil end
		if not had.active then return "the game's layout" end
		if had.stale then return "a layout for another screen" end
		if had.style ~= pick.style or had.size ~= pick.size then return Named(had.style, had.size) end
		return nil
	end,
	-- Reads your layout again after Edit Mode saves. Must return false when nothing changed: our layouts save Edit
	-- Mode too, and true would apply the page again, which saves again, forever.
	Restate = function(plan)
		local pick = plan.screen
		if not pick or pick.chosen then return false end
		if pick.game and ns.Layout.Previewing() then return false end   -- that's the one being tried, not yours
		local custom, named = Mine()
		local on = not custom and ns.Layout.IsActive() == true
		local changed = pick.custom ~= custom or pick.named ~= named or pick.on ~= on
		pick.custom, pick.named, pick.on = custom, named, on
		if not ns.Layout.Previewing() then
			local had, was = Had(), pick.had
			changed = changed or not was or was.active ~= had.active or was.stale ~= had.stale or was.size ~= had.size
				or was.style ~= had.style
			pick.had = had
		end
		return changed
	end,
	last = true,   -- saving the layout ends in a reload, so the other steps run first
	-- Whether Finish has to reload.
	owes = function() return ns.Layout.Previewing() or ns.Layout.Owed() end,
	-- Starts on your own screen, unless you use one of our layouts and haven't changed it.
	Plan = function(plan)
		planned = plan
		local keeper = Keeper()
		local custom, named = Mine()
		-- `base` is for builds without a separate layout (Follow).
		local suited
		if ns.char.style == nil then suited = Suited(plan) end
		local base = ns.Layout.Style()
		if ns.char.style == nil and not ns.Console.Fits(base, UIParent:GetWidth(), UIParent:GetHeight()) then base = ns.Console.SHORT end
		plan.screen = { on = not custom and ns.Layout.IsActive() == true, custom = custom, named = named, size = ns.Layout.Size(), style = suited or base,
			base = base, suited = suited, had = Had(), drawer = ns.T.db.menuDrawer ~= false, gryphons = ns.Gryphons(),
			bags = keeper and keeper:BagButtons() or nil, own = OwnNow(),
			sides = { left = ns.Drawers.RackOut("left"), right = ns.Drawers.RackOut("right") } }
		if plan.screen.on then
			plan.screen.rows = BarsNow(plan.screen.sides)
			Yours(plan.screen)
		else
			plan.screen.sides = { left = "off", right = "off" }
		end
		Claim(plan)
	end,
	Build = O.Build,
	Check = function(plan)
		if not plan.screen.on then return true end
		local ok, why = ns.Layout.CanSetUp()
		return ok, not ok and ns.Layout.Words(why) or nil
	end,
	Run = function(plan)
		planned = plan
		local pick = plan.screen
		Claim(plan)
		if not pick.on then
			local answers = { drawer = ns.T.db.menuDrawer ~= false, bags = pick.bags, gryphons = pick.gryphons, asked = pick.gryphonsSet }
			if S.Act(plan) == "stay" then Keep(answers) else S.Wait("screen", answers) end
			if pick.game and ns.Layout.Previewing() then
				ns.Layout.Keep()
				return true
			end
			return false
		end
		-- The Keys step ran before this one. If it took your keys off, the bars hold your own buttons again.
		if pick.keysWas ~= nil then O.Dress(pick) end
		local answers = { drawer = pick.drawer and true or false, bags = pick.bags, gryphons = pick.gryphons, asked = pick.gryphonsSet }
		local opts = { grow = false, step = Bars(pick), pieces = false }
		if S.Act(plan) == "stay" then
			Keep(answers)
		else
			-- The new profile's settings come after the reload, so the layout is told them here.
			S.Wait("screen", answers)
			opts.drawer = answers.drawer
			if answers.bags then opts.bags = answers.bags == "screen" end
		end
		-- An "off" side bar has no drawer, unless your keys turn it back on.
		local function Pinned(v)
			if type(v) == "boolean" then return v end
			if v == "off" and Keyed() then return true end
		end
		local sides = pick.sides and { left = Pinned(pick.sides.left), right = Pinned(pick.sides.right) }
		if ns.Layout.Previewing() then
			opts.keep = true   -- don't reset the menu drawer
			-- The game settings step may have changed something since it was applied.
			if not Standing(pick) then ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts)) end
			ns.Layout.Keep()
			SetSides(sides)
			return true
		end
		local ok = ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts))
		-- char.sides sets them again after the reload, when the new layout is in use.
		if ok and sides then
			SetSides(sides)
			ns.char.sides = sides
		end
		return ok
	end,
	Later = function(answers)
		Keep(answers)
		ns.T:Apply()
	end,
	Shown = function(plan) O.Wear(plan) end,
	Worn = function()
		local keeper = Keeper()
		worn = { drawer = ns.T.db.menuDrawer, bags = keeper and keeper:BagButtons() or nil, gryphons = ns.Gryphons(), own = OwnNow(),
			sides = { left = ns.Drawers.RackOut("left"), right = ns.Drawers.RackOut("right") } }
		return worn
	end,
	PutBack = function(kept, moving)
		worn = nil
		if kept.gryphons ~= nil then ns.SetGryphons(kept.gryphons) end
		-- Only undo what changed. Applying a layout stalls the game for a moment.
		local keeper = Keeper()
		local changed = ns.T.db.menuDrawer ~= kept.drawer or (keeper and kept.bags and keeper:BagButtons() ~= kept.bags)
		if changed then SetMenu(kept.drawer, kept.bags) end
		if not moving then
			if ns.Layout.Previewing() then
				changed = true
				ns.Layout.Unpreview()
			end
			SetSides(kept.sides)
			if OwnBars(kept.own) then changed = true end
			if ns.Layout.Owed() then Shy.Reload("Your screen's back how you had it. Reload to finish.") end
		end
		if changed then ns.T:Apply() end
	end,
})

local restate = CreateFrame("Frame")
restate:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
local function Restate()
	C_Timer.After(0, function()
		if S.Restate then S.Restate("screen") end
	end)
end
restate:SetScript("OnEvent", Restate)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then Restate() end
end)
