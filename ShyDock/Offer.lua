-- The console's step in ShyCore's setup window: keep your screen or take a layout of ours, which one, which size,
-- how many rows of bars, whether each side bar stands out, tucks away in its drawer or is off, the gryphons (off
-- once a layout of ours is picked, on again in a click), whether the menu tucks into a drawer, and (with ShyBags)
-- whether the bag buttons stand with the menu or in the bags.
-- Layout.SetUp only ever runs from a player's click. Every pick goes on the screen as it is made, the
-- picks standing when the page comes up too (O.Wear); closing without Finish puts back what stood.
--
-- The page fills the room the window gives it (500 to 1600 across, and as tall as the window flows), laid out as
-- the theme's page is: tabs, and right under them what the tab open holds.
--   Layouts: the cards. Every layout a picture of the whole screen, a category a caption with its hairline, found
--   as you type (Preview.lua's P.Gallery, its search at the tabs' right end, what the pictures' colors mean on
--   the first caption's line); before them Yours (your screen as it stands) and the game's own layouts. The card
--   picked is lit, the one in use badged. A layout's picture wears that layout's own bars; picked, they are yours
--   to change. Over the cards a row that always stands (P.WaysBar): where the layout's map goes, Keep keys, and your
--   bars on it, the same choices as the bars tab. What the pick has no use for is dimmed, so the cards never move.
--   What a pick costs a layout you made your own (O.Costs) is said in gold as the page's sentence
--   Size: a card a size, the layout picked drawn at each (P.Sizes)
--   Bars and menu: the choices that go with the layout picked, a group under a caption each, a row a choice,
--   what a group comes to in words under it;  Extras: the console's extras
-- Pointing at a card or a choice only changes words: nothing is planned or drawn for it.

local ADDON, ns = ...
local UI = Shy.UI
local S = Shy.Setup
local C = UI.colors
local min, max, floor = math.min, math.max, math.floor

local O = {}
ns.Offer = O

-- What a first setup from this window switches on (Layout.lua, Furnish). The damage meter, cooldown
-- manager and personal resource display are the game step's settings: that step runs first.
local MADE_OF = "action bars 2 to 5"

-- Your keys (ShyKeys) after Finish, by the keys' pick in this window (plan.keys.pick): "shy" or "own" lays them out,
-- "off" puts them back, "skip" leaves them as they are. A layout of keys stands on every bar, the flyout's with them.
-- A layout picked here with fewer bars sets the pick to "off" (its bars as designed), keeping the pick it had in
-- plan.screen.keysWas: Keep keys over the cards, or a layout that holds them, brings it back.
-- `planned`: the plan the step works on now (the page's, or the one Lines, Wear and Run are given).
local planned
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
-- Your keys about: on, laid out, or set to go for a layout picked here. Only then is anything of them shown.
function O.KeysAbout(plan)
	if not Shy.Keys then return false end
	return O.KeysOn(plan) or ns.Preview.Keys.Laid() or (plan ~= nil and plan.screen ~= nil and plan.screen.keysWas ~= nil)
end
-- Your keys' pick set aside here put back (Yours or the game's layout picked: no layout of ours to fit them to).
function O.KeysBack(plan)
	local pick = plan.screen
	if not (pick and pick.keysWas ~= nil and plan.keys) then return false end
	plan.keys.pick, pick.keysWas = pick.keysWas, nil
	return true
end
-- Your keys as the layout picked has them: a layout of ours with fewer bars sets them to go (As designed), one that
-- holds them brings back what a pick here set aside. keep: true for Keep keys, false for As designed, nil for the
-- layout's own answer.
function O.KeysFor(plan, keep)
	local pick = plan.screen
	if not (pick and pick.on and Shy.Keys and plan.keys) then return end
	local style = pick.style or ns.Layout.Style()
	if keep == nil then keep = ns.Preview.HoldsKeys(style) and pick.keysWas ~= nil or nil end
	if keep then
		if not O.KeysBack(plan) and not O.KeysOn(plan) then
			-- (Put back on the keys' page: Keep keys lays them out as they are, or as the keys' page would.)
			plan.keys.pick = ns.Preview.Keys.Laid() and "skip" or "shy"
		end
	elseif not ns.Preview.HoldsKeys(style) and O.KeysOn(plan) then
		pick.keysWas = plan.keys.pick or "skip"
		plan.keys.pick = "off"
	end
end

-- Whether the picks give bars that grow.
local function Grow(pick)
	return pick.grow and not Keyed() and true or false
end

-- How many rows of bars (plan.screen.rows: 1 to 3, every row unpicked), and each side bar's place
-- (plan.screen.sides: true out, false tucked away in its drawer, "off" none). A layout of keys stands on every bar.
local ROWS = { "One", "Two", "Three" }
local LOCKED = 0.4   -- a choice set for your keys: dimmed
local function Rows(pick)
	return Keyed() and #ROWS or pick.rows or #ROWS
end
local function SideOff(pick, side)
	return not Keyed() and pick.sides ~= nil and pick.sides[side] == "off"
end

-- The bars the picks give, as the layout takes them (Layout.StepOf): the rows and the side bars picked; `sides`
-- every side bar there whatever was picked (to know which sides the layout has). nil while bars grow.
-- (One table a combination, the previews' own: a drawing knows what it shows by it, Preview.lua's P.Steps.)
-- (Your keys stand on every bar. Else the side bars as the layout has room for them beside the rows: P.SidesFit.)
local function Bars(pick, sides)
	if Grow(pick) then return nil end
	local P, rows = ns.Preview, Rows(pick)
	local right, left = sides or not SideOff(pick, "right"), sides or not SideOff(pick, "left")
	if not Keyed() then
		local look = planned and planned.theme and planned.theme.look
		right, left = P.SidesFit(pick.size, pick.style or ns.Layout.Style(), rows, P.From(look), right, left)
	end
	return P.Steps(rows, right, left)
end

-- Your bars as they stand, once your layout is in use: how many rows, and a side bar switched off as "off".
local function BarsNow(sides)
	local on = ns.Layout.Toggles()
	local rows = on[1] and (on[2] and 3 or 2) or 1
	if not on[3] then sides.right = "off" end
	if not on[4] then sides.left = "off" end
	return rows
end

-- Yours: your own layout's bars, as the game switches them (its options' Action Bars: bars 2 and 3 over the main
-- bar, 4 and 5 at the right). Set here live; put back if setup closes without Finish.
local function OwnNow()
	local on = ns.Layout.Toggles()
	return { bar2 = on[1] and true or false, bar3 = on[2] and true or false, right = on[3] and true or false,
		left = on[4] and true or false }
end
local function OwnRows(own) return own.bar3 and 3 or own.bar2 and 2 or 1 end
-- Your bars switched as `own` has them, the game's other switches kept. -> whether any changed.
local function OwnBars(own)
	if not own or InCombatLockdown() then return false end
	-- (Your keys stand on every bar: while they are wanted none is switched off here, whatever was noted before.)
	if Keyed() then own = { bar2 = true, bar3 = true, right = true, left = true } end
	local Bars = Shy.Bars
	local want = { bar2 = own.bar2 and true or false, bar3 = own.bar3 and true or false, bar4 = own.right and true or false,
		bar5 = own.left and true or false }
	local differ = false
	for id, on in pairs(want) do
		if Bars.On(id) ~= on then differ = true end
	end
	if not differ then return false end
	-- (Shown once the game has its switches back: what stands round them laid again then.)
	Bars.Want(want, { by = "console", done = function()
		if not InCombatLockdown() then ns.T:Apply() end
	end })
	return true
end

-- Do the game's bar switches stand as the picks have them?
local function BarsStand(pick)
	local want = Bars(pick)
	if not want then return true end
	local on = ns.Layout.Toggles()
	return (on[1] and true or false) == want.bar2 and (on[2] and true or false) == want.bar3
		and (on[3] and true or false) == want.right and (on[4] and true or false) == want.left
end

-- The game's layout tried (pick.game): its card's row.
local function Game(pick)
	if not pick.game then return nil end
	local _, games = ns.Preview.GameCards()
	return games[pick.game]
end

function O.Lines(plan)
	local L = ns.Layout
	planned = plan
	local pick = plan.screen
	local game = not pick.on and Game(pick)
	if game then return { { text = game.title, sub = game.line } } end
	if not pick.on then
		-- Yours: what it has, as set up here.
		local own = pick.own or OwnNow()
		if Keyed() then own = { bar2 = true, bar3 = true, right = true, left = true } end   -- (your keys: every bar)
		local rows = OwnRows(own)
		local parts = { rows == 1 and "One row of bars." or rows == 2 and "Two rows of bars." or "Three rows of bars." }
		if own.left and own.right then
			parts[#parts + 1] = "Both side bars."
		elseif own.left or own.right then
			parts[#parts + 1] = "One side bar."
		else
			parts[#parts + 1] = "No side bars."
		end
		if pick.gryphons == false then parts[#parts + 1] = "No gryphons." end
		if pick.bags == "screen" then parts[#parts + 1] = "Bag buttons sit with the menu." end
		return { { text = "Your own layout", sub = table.concat(parts, " ") } }
	end
	local name = ns.Preview.NAMES[pick.size]
	-- (A plan that names a layout since folded into another: said as that one.)
	local style = ns.Console.Known(pick.style or L.Style())
	local sub
	if L.IsActive() then
		sub = L.Size() == pick.size and L.Style() == style and "Your layout is redone so everything fits."
			or "Your layout is redone at this size. Chat text changes size too."
	elseif ns.char.furnished or Grow(pick) then
		sub = "It's saved as a new Edit Mode layout. You keep yours."
	else
		sub = "It's saved as a new Edit Mode layout. It turns on " .. MADE_OF .. "."
	end
	if Grow(pick) then sub = sub .. " Bars grow as you level." end
	if Keyed() and not ns.Preview.HoldsKeys(style) then
		sub = sub .. " Your keys add the bars it's missing."
	elseif pick.keysWas ~= nil then
		sub = sub .. " Your old keys come back, so it keeps its own bars."
	end
	local rows = Rows(pick)
	if rows < #ROWS then sub = sub .. (rows == 1 and " One row of bars." or " Two rows of bars.") end
	local off = {}
	for _, side in ipairs({ "left", "right" }) do
		if SideOff(pick, side) then off[#off + 1] = side end
	end
	if #off == 2 then sub = sub .. " No side bars."
	elseif #off == 1 then sub = sub .. " No " .. off[1] .. " side bar." end
	if pick.drawer then sub = sub .. " The menu goes in a drawer." end
	if pick.gryphons == false then sub = sub .. " No gryphons." end
	if pick.bags == "screen" then sub = sub .. " Bag buttons sit with the menu." end
	local away = {}
	for _, side in ipairs({ "left", "right" }) do
		if pick.sides and pick.sides[side] == false and not SideOff(pick, side) then away[#away + 1] = side end
	end
	if #away == 2 then sub = sub .. " Both side bars are tucked away."
	elseif #away == 1 then sub = sub .. " The " .. away[1] .. " side bar is tucked away." end
	local named = ns.Preview.STYLE_NAMED[style]:gsub("^%l", string.upper)
	return { { text = named .. " is set up at " .. name, sub = sub } }
end

-- What is picked, in two lines: its name and size, and what happens to your screen. The third answer: the second
-- line in gold (the screen is the player's own, or a reason it can't be set up).
function O.BandWords(pick)
	local L, P = ns.Layout, ns.Preview
	local game = not pick.on and Game(pick)
	if game then return game.title, game.line, false end
	if not pick.on then
		if pick.custom == "own" then
			return "Your own layout" .. (pick.named and (", " .. pick.named) or ""),
				"Change your bars below, or pick one of our layouts.", false
		elseif pick.custom then
			return "Your own layout, with your changes", "Change your bars below, or pick one of our layouts.", false
		end
		return "Your own layout", "Change your bars below, or pick one of our layouts.", false
	end
	local title = P.STYLES[pick.style or L.Style()] .. ", " .. P.NAMES[pick.size]:lower()
	local ok, why = L.CanSetUp()
	if not ok then return title, L.Words(why), true end
	if pick.custom == "own" then return title, "This replaces your layout. Yours stays in Edit Mode's list.", true end
	if pick.custom then return title, "You'll lose the changes you made to your layout. Pick Yours to keep them.", true end
	if L.IsActive() then return title, "Your bars, chat and meter move to fit what you pick.", false end
	return title, "It's added as a new Edit Mode layout. You keep your own.", false
end

-- What the pick costs a layout you made your own, or why none can be set up now; nil: nothing.
function O.Costs(pick)
	local _, line, gold = O.BandWords(pick)
	return gold and line or nil
end

-- The page's measures. ROOM: the page's height where none is told, ROOM_LEAST its least. BODY: from the page's top
-- to under its tabs. GAP: under the row over the cards. STRIPS: the rows of cards the page shows at the least; SMALL:
-- fewer to a row on a page under that wide. A tab of choices: CAPTION a group's caption and the room under it,
-- GROUP before the next group, NAMES the choices' names' column, CHOICE a choice's width (PAIR: one of two), SEG
-- its height, BETWEEN two rows, NOTE before a group's words, EACH a line of them, DRAWING from a choice to its
-- small drawing. SNAP: seconds after your own bars are switched until your screen is read again.
local M = { ROOM = 480, ROOM_LEAST = 240, BODY = 48, GAP = 12, STRIPS = 1, SMALL = { under = 600, perRow = 3 }, CAPTION = 26,
	GROUP = 22, NAMES = 96, CHOICE = 320, PAIR = 214, SEG = 26, BETWEEN = 8, NOTE = 6, EACH = 15, DRAWING = 28, SNAP = 0.5 }

-- (drawers, tries: what the menu's and the bags' choices try while pointed at.)
local BAGS = { { key = "window", text = "In my bags" }, { key = "screen", text = "With the menu" },
	drawers = { { drawer = false }, { drawer = true } }, tries = { { bags = "window" }, { bags = "screen" } } }

-- ShyBags, while it has the bag buttons as one choice; nil without it: the default bar stays.
local function Keeper()
	local bags = Shy.addons.Bags
	return bags and bags.BagButtons and bags.SetBagButtons and bags or nil
end

-- What the menu's drawer and the bag buttons come to, in a sentence each.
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

-- The side bars: each out beside the bars or tucked away in its drawer (Drawers.lua's racks), the picks in
-- plan.screen.sides = { left =, right = } (true: out).
local SIDES = { { key = "left", text = "Left" }, { key = "right", text = "Right" } }
-- (Off, then tucked away in its drawer, then out: from least to most.)
-- (OUT.At(key): where that choice stands in it.)
local OUT = { { key = "off", text = "Off" }, { key = false, text = "Toggle" }, { key = true, text = "On" } }
function OUT.At(key)
	for i, out in ipairs(OUT) do
		if out.key == key then return i end
	end
end
O.SIDE_CHOICES = OUT   -- (for a test: which of a side bar's choices stands where)

-- Which side bars a layout gives at a size with those rows (Preview.lua's P.SidesThere, the Settings room's too).
local function SidesThere(size, style, rows, from)
	return ns.Preview.SidesThere(size, style, rows, from)
end

local function SideWords(out, there)
	if not (there.left or there.right) then return "This layout has no side bars." end
	local both = there.left and there.right
	local tucked = (there.left and not out.left) or (there.right and not out.right)
	-- (Rows over the bars have no drawer: a side bar picked tucked stays out there.)
	if there.rows then
		local words = both and "Your side bars are rows over your bars." or "Your side bar is a row over your bars."
		return tucked and (words .. " Rows have no drawer, so it stays out.") or words
	end
	if tucked then return "Tucked away, it slides out when you point at its handle." end
	return both and "Both side bars stand beside your bars." or "The side bar stands beside your bars."
end

-- A choice of a few (UI.Segmented) whose choices show on the page while pointed at: look(i) as one is, look(nil)
-- as the mouse leaves.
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

-- The cards before the layouts. Keep: your screen as it is, drawn as it stands now. Classic: the game's own
-- (P.GameCards). The game lays those out by its own rules once they are in use, so no picture of them drawn from here
-- would be true: each has a glyph where its picture would be. A click on one only looks at it; the button over the
-- cards takes it. (Edit Mode takes another layout only with a reload: each asks for one.)
local KEEP = { title = "Keep", yours = "Keep the layout you have now.", asIs = "As it is now", changed = "With your changes" }

-- A layout picked: its own rows and side bars come with it (Console.Wears), so you get what its picture shows.
-- What you set by hand (pick.set) stands through every layout picked after it (Console.Carry). Your keys stand on
-- every bar over these (Keyed): what you see with As designed is these.
function O.Dress(pick)
	pick.sides = pick.sides or {}
	local sides = pick.sides
	local rows, left, right = ns.Console.Carry(pick.style or ns.Layout.Style(), pick.rows, sides.left ~= nil and sides.left ~= "off",
		sides.right ~= nil and sides.right ~= "off", pick.set)
	pick.rows = rows
	-- (There: out, or tucked away where you had it tucked. Not there: off.)
	for key, there in pairs({ left = left, right = right }) do
		if not there then
			sides[key] = "off"
		elseif sides[key] ~= false then
			sides[key] = true
		end
	end
end

-- Bars that stand otherwise than the layout in use has them were set by hand before: yours, they stand (O.Dress).
local function Yours(pick)
	local sides = pick.sides
	pick.set = ns.Console.SetByHand(pick.style or ns.Layout.Style(), pick.rows, sides.left ~= "off", sides.right ~= "off")
end

-- Your screen as it stands, in blocks: kept across pages (a page built while a layout of ours is tried on has no
-- other picture of yours). pages: the pages there are, to draw it again on the one in sight.
local LIVE = { pages = setmetatable({}, { __mode = "k" }) }

-- room: the height the page has on show (the window flows taller: Fit).
function O.Build(parent, width, plan, room)
	local L, P = ns.Layout, ns.Preview
	local f = CreateFrame("Frame", nil, parent)
	planned = plan
	room = max(M.ROOM_LEAST, room or M.ROOM)
	local pointing, pointed                    -- the choices under the mouse ("size", "bars", "menu"), and which of them
	local st = {}                              -- what the last Refresh read: pointing reads it, plans nothing
	local tried = {}
	-- Every housing drawn wears the look the theme step picked, so the screen is shown as setup leaves it.
	local function Look() return plan.theme and plan.theme.look end
	-- A pick: the screen is set up with it (picked over a screen kept as it is, it starts fresh).
	local function Pick(field, value)
		local pick = plan.screen
		pick.game = nil
		-- (A layout of ours picked over yours: its gryphons off, until you turn them on again here, which stands.)
		if field == "gryphons" then
			pick.gryphonsSet = true
		elseif not pick.gryphonsSet and (field == "style" or not pick.on) then
			pick.gryphons = false
		end
		-- (A layout picked, or come to from yours: its own bars with it. Rows picked: yours from here on.)
		local fresh = field == "style" or not pick.on
		pick.on, pick[field] = true, value
		if field == "style" then pick.chosen = true end   -- (the player's own: a build picked later leaves it)
		if field == "rows" then
			pick.set = pick.set or {}
			pick.set.rows = true
		end
		if fresh then O.Dress(pick) end
		-- (A layout picked: your keys as it has them, set to go with one that has fewer bars.)
		if field == "style" then O.KeysFor(plan) end
		O.Wear(plan)
		f:Refresh()
	end
	-- (The console's own choices, its size and the menu's drawer, light only with a layout of ours picked.)
	local function Lit(i) return plan.screen.on and i end
	-- Yours: your own layout's choices (its bars, the gryphons, the bag buttons) set here live, the console left out.
	plan.screen.own = plan.screen.own or OwnNow()
	local function Own() return not plan.screen.on end

	-- Your screen as it stands, for Yours' card: measured when the page shows, when a piece is moved and after your
	-- own bars are switched, never while a layout of ours is tried on (that is not what you have).
	local gallery
	local function Snap()
		if L.Previewing() then return end
		LIVE.list, LIVE.wide, LIVE.tall = P.Blocks.Live(LIVE.list)
		gallery:Live(LIVE.list, LIVE.wide, LIVE.tall)
	end
	local function OwnWear()
		O.Wear(plan)
		f:Refresh()
		-- (The game shows a bar once its switch comes back from the server.)
		C_Timer.After(M.SNAP, function()
			if f:IsVisible() then Snap() end
		end)
	end

	-- A game layout tried here: on the screen at once, as a console is (Layout.TryGame). Finish keeps it; closing
	-- the window puts back what stood. The page stops picking a console of ours (pick.game says which it is).
	local classic, games = P.GameCards()
	local function TryGame(game)
		if InCombatLockdown() or game.off() then return end
		plan.screen.on, plan.screen.chosen, plan.screen.game = false, nil, game.id
		O.KeysBack(plan)
		O.Wear(plan)
		f:Refresh()
	end
	local keep = {
		{ title = KEEP.title, { id = "yours", title = "Yours", live = true, line = KEEP.yours,
			short = function() return plan.screen.custom and KEEP.changed or KEEP.asIs end } },
		classic,
	}

	-- The tabs' pages: the layouts, the sizes, the choices that go with a layout, the extras.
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
	-- (The menu's choices: the last group of the choices' tab, under the bars' however many rows those have.)
	local menuPage = CreateFrame("Frame", nil, barsPage)
	menuPage:SetSize(width, 1)

	-- A layout of ours with fewer bars than your keys need: as designed (your keys set to go at Finish), or your keys
	-- kept on it (the bars they add in gold on its picture). One switch.
	local keepKeys = P.KeepKeys(layoutsPage, function(keep)
		O.KeysFor(plan, keep)
		O.Wear(plan)
		f:Refresh()
	end)
	-- A side bar set by hand: out (or tucked, as it was), or off. It stands through the layouts picked after it.
	local function SetSide(key, out)
		local pick = plan.screen
		pick.sides = pick.sides or { left = true, right = true }
		pick.sides[key] = out
		pick.set = pick.set or {}
		pick.set[key] = true
		Pick("sides", pick.sides)
	end
	-- Which side bars the layout picked has a place for, as the bars tab dims them.
	local function SidesHere()
		local pick = plan.screen
		local style = pick.style or L.Style()
		local role = ns.Console.ROLE[style]
		if role ~= nil and role.reveal == true then return nil end
		local rows, from = Rows(pick), P.From(Look())
		local there = SidesThere(pick.size, style, rows, from)
		-- (Beside rows with no room for them, or in a deck that follows the rows: as the rows give them.)
		local right, left = P.SidesFit(pick.size, style, rows, from, true, true)
		if right and left and P.Sided(style) then return there end
		return { left = left and there.left, right = right and there.right, rows = there.rows }
	end
	-- Your bars on the layout picked, at the ways' right end: the rows and each side bar, as the bars tab sets them.
	local strip = P.BarsStrip(layoutsPage, function()
		local pick = plan.screen
		local there = SidesHere() or {}
		return Rows(pick), there.left and not SideOff(pick, "left"), there.right and not SideOff(pick, "right")
	end, function(field, value)
		if Keyed() then return f:Refresh() end
		if field == "rows" then return Pick("rows", value) end
		local was = plan.screen.sides and plan.screen.sides[field]
		SetSide(field, value and (was == false and false or true) or "off")
	end, function(side)
		local there = SidesHere()
		return there ~= nil and there[side] == true
	end, function()
		if not plan.screen.on or plan.screen.game then return P.KEYS_LINE.pick, true end
		return Keyed() and P.KEYS_LINE.locked or nil
	end, function()
		return P.Sided(plan.screen.style or L.Style())
	end)
	-- The row over the cards: the layout's map, that switch and your bars. It always stands, dimmed where it has no
	-- use, so the cards under it never move.
	local ways = P.WaysBar(layoutsPage, width, function() return plan.screen.style or L.Style() end,
		function(way) Pick("style", way) end, strip, keepKeys)
	ways:SetPoint("TOPLEFT")
	local cardsAt = ways:GetHeight() + M.GAP

	-- The layouts: a card each, yours and the game's own before them. Its search stands at the tabs' right end.
	-- A card under the mouse says its line in a hover: nothing else changes.
	gallery = P.Gallery(layoutsPage, width, max(1, room - M.BODY - cardsAt), { keep = keep, look = Look, head = false, legend = "caption",
		perRow = width < M.SMALL.under and M.SMALL.perRow or nil,
		keys = function() return O.KeysAbout(plan) end,
		pick = function(id)
			if games[id] then return TryGame(games[id]) end
			if id ~= "yours" then return Pick("style", id) end
			plan.screen.on, plan.screen.game = false, nil
			O.KeysBack(plan)
			O.Wear(plan)
			f:Refresh()
		end })
	gallery:SetPoint("TOPLEFT", 0, -cardsAt)
	if LIVE.list then gallery:Live(LIVE.list, LIVE.wide, LIVE.tall) end

	-- The console's extras, a tab of their own: the swing timer (setup's pieces of ShyDock's, Pieces.lua). Picked
	-- here, with the layout they go with.
	local extras
	if extrasPage then
		extras = Shy.Pieces.Panel(extrasPage, width, plan, own, nil, max(2, #own))
		extras:SetPoint("TOPLEFT")
		extras.changed = function() f:Refresh() end
		extrasPage:SetHeight(extras:GetHeight())
	end

	-- A tab of choices: a caption with its hairline a group, a row a choice (its name, then the choice, every one
	-- starting on the same line down the page), and under a group what it comes to in words.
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
	-- (A choice pointed at says what it comes to under its group, and shows on the small drawings: nothing else is
	-- touched.)
	local function Point(group, which)
		pointing, pointed = which ~= nil and group or nil, which
		f:Tell()
	end

	-- The size: a card each, the layout picked drawn at it.
	local sizes = P.Sizes(sizePage, width, { look = Look, pick = function(size) Pick("size", size) end })
	sizes:SetPoint("TOPLEFT")
	Noted(sizePage, "size"):SetPoint("TOPLEFT", sizes, "BOTTOMLEFT", 0, -M.GAP)
	sizePage:SetHeight(sizes:GetHeight() + M.GAP + M.EACH)
	local y = 0

	-- The bars: how many rows, and each side bar out, tucked away or off; only the sides the layout picked has. A
	-- layout of keys stands on every bar: those choices stand at every bar then (Keyed), and say why.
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
	-- (Under the rows: each side bar the layout has, then the gryphons, then the group's words. Laid as they are read.)
	local sidesTop = y
	-- The gryphons at the main bar's ends: off with a layout of ours, on again here.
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
			-- (Yours: out or off, as the game's switch has it. Tucked is the console's drawer.)
			if Own() then
				if OUT[i].key == false then return f:Refresh() end
				plan.screen.own[side.key] = OUT[i].key ~= "off"
				return OwnWear()
			end
			SetSide(side.key, OUT[i].key)
		end, function(i) Point("bars", i and tries[i]) end)
		-- (A choice locked for now says why under the mouse: Off while your keys need the bar, Toggle on your own layout.)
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
	-- Under the rows: a row each side bar, the gryphons, the group's words, then the menu's group. Every row keeps
	-- its place whatever is picked: a choice the layout has no use for is dimmed there, never taken away.
	do
		local at = sidesTop
		for _, side in ipairs(SIDES) do at = Row(barsPage, sideNames[side.key], sides[side.key], at) end
		sideDrawing:SetPoint("LEFT", barsPage, "TOPLEFT", M.NAMES + choice + M.DRAWING, (sidesTop + at + M.BETWEEN) / 2)
		at = Row(barsPage, gryphonsName, gryphons, at)
		at = at + M.BETWEEN - M.NOTE
		notes.bars:SetPoint("TOPLEFT", 0, at)
		at = at - 2 * M.EACH - M.GROUP
		menuPage:SetPoint("TOPLEFT", 0, at)
		sidesTop = at   -- (where the menu's group starts: the tab's height is that and the group's)
	end

	-- The menu: out under the minimap or in a drawer; with ShyBags, the bag buttons with the menu or in the bags.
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
		-- (Its small drawing beside it, where the page has the room.)
		bagDrawing = P.BagsDrawing(menuPage)
		bagDrawing:SetPoint("LEFT", menuPage, "TOPLEFT", M.NAMES + choice + M.DRAWING, y - M.SEG / 2)
		bagDrawing:SetShown(width >= M.NAMES + choice + M.DRAWING + bagDrawing:GetWidth())
		y = Row(menuPage, bagName, bagChoice, y)
	end
	Noted(menuPage, "menu"):SetPoint("TOPLEFT", 0, y + M.BETWEEN - M.NOTE)
	menuPage:SetHeight(-(y + M.BETWEEN - M.NOTE) + M.EACH)
	barsPage:SetHeight(-sidesTop + menuPage:GetHeight())

	-- Down the page: the tabs, then the tab open. The layouts take the room there is (a row of cards at the least);
	-- another tab is as tall as it comes to.
	local function Lay()
		local tall = max(gallery:Needs(M.STRIPS), room - M.BODY - cardsAt)
		gallery:Fit(tall)
		layoutsPage:SetHeight(cardsAt + tall)
		f:SetSize(width, max(room, M.BODY + pages[open]:GetHeight()))
	end
	-- (The sizes' pictures: laid while their tab is open, for what the last Refresh read.)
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
	-- (The layouts' search at the tabs' right end, as wide as they leave it; on a narrow page, in the row over the cards.)
	if ways.tight then ways:Find(gallery.search) else UI.GallerySearchOnTabs(gallery, f, tabs, width, 0) end

	f.gallery, f.ways, f.tabs, f.pages, f.notes = gallery, ways, tabs, pages, notes
	f.keys, f.strip = keepKeys, strip
	f.sizes, f.sides, f.menu, f.bags, f.rows, f.gryphons, f.options = sizes, sides, menu, bagChoice, rows, gryphons, barsPage
	f.sideNames, f.sideDrawing, f.bagDrawing, f.extras = sideNames, sideDrawing, bagDrawing, extras

	-- The room the window gives the page, as it flows.
	function f:Fit(tall)
		tall = max(M.ROOM_LEAST, tall)
		if tall == room then return end
		room = tall
		Lay()
	end

	-- What a group of choices comes to, with the one under the mouse tried: its words.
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

	-- The groups' words and the small drawings, with the choice under the mouse tried.
	-- Words and a few textures only: no layout is planned and no picture laid for a mouse passing over.
	function f:Tell()
		local pick = plan.screen
		if not st.style then return end   -- (nothing read yet)
		-- (What a pick costs a layout you made your own is the page's sentence: told again as it changes.)
		local costs = O.Costs(pick)
		if st.costs ~= costs then
			st.costs = costs
			S.Relabel()
		end
		for group, note in pairs(notes) do note:SetText(Note(group)) end
		-- The small drawings, with the choice under the mouse.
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
		local grow = Grow(pick)
		local mine, game = not pick.on, pick.game ~= nil
		local from = P.From(Look())
		st.mine, st.game, st.style, st.active, st.sizeNow = mine, game, style, active, L.Size()
		st.own = mine and O.Lines(plan)[1].sub or nil
		-- The card picked lit, the layout in use badged: yours while the console isn't. A layout of ours is drawn
		-- with the bars the choices give (the rows and side bars picked, the step the abilities call for, or every
		-- bar); every other card with its layout's own. Only what would show something else is laid again.
		if not LIVE.list then Snap() end
		gallery:Again("yours")
		gallery:Check()
		gallery:Set(pick.game or mine and "yours" or style, active and inUse or "yours", active and pick.custom and true or false)
		gallery:Keys()
		local keyed, ours = Keyed(), not (mine or game)
		ways:Refresh(ours)
		keepKeys:Tell(O.KeysAbout(plan), ours and style or nil, keyed)
		st.wears, st.from = Bars(pick) or (grow and true or "all"), from
		-- (Your keys kept on a layout with fewer bars: the bars they add drawn in gold.)
		local added = ours and keyed and not grow and not P.HoldsKeys(style)
			and P.Gained(P.Steps(pick.rows or #ROWS, not (pick.sides and pick.sides.right == "off"),
				not (pick.sides and pick.sides.left == "off"))) or nil
		gallery:Draw(pick.size, st.wears, from, added)
		sizes:Set(pick.size, active and L.Size() or nil, mine)
		DrawSizes()
		-- (A game layout tried: nothing of ours to choose for it.)
		for i = 2, #TABS do tabs:SetLocked(i, game and "The game's layouts have none of these." or nil) end

		-- Yours: the console's own choices (its size, the menu's drawer) quiet and closed to the mouse, never a way into
		-- the console by themselves; the rest are your layout's.
		menu:SetAlpha(mine and LOCKED or 1)
		for _, b in ipairs(menu.buttons) do b:EnableMouse(not mine) end
		menu:Refresh()
		if bagChoice then bagChoice:Refresh() end
		if extras then extras:Refresh() end

		-- The side bars: the ones the layout has, as picked. A layout that shows its bars as you point at them (the
		-- minimal one) has them show with the others: no choice there.
		local out = pick.sides or { left = true, right = true }
		st.out = st.out or {}
		st.out.left, st.out.right = out.left ~= false, out.right ~= false
		local there = SidesHere() or SidesThere(pick.size, style, Rows(pick), from)
		local role = ns.Console.ROLE[style]
		local revealed = role ~= nil and role.reveal == true
		rows:Refresh()
		-- (Your keys stand on every bar: the rows and each side's Off are set for them, dimmed and closed to the mouse;
		-- On or Toggle stays yours. A dimmed Off still hears the mouse, to say why; a click on it does nothing.)
		rows:SetAlpha(keyed and LOCKED or 1)
		for _, b in ipairs(rows.buttons) do b:EnableMouse(not keyed) end
		-- (A side bar the layout doesn't have: its row dimmed and closed to the mouse, still in its place.)
		st.here = st.here or {}
		for _, side in ipairs(SIDES) do
			local here = mine or (there[side.key] and not revealed)   -- (yours: the game's two, always)
			st.here[side.key] = here and true or false
			sides[side.key]:SetAlpha(here and 1 or LOCKED)
			for _, b in ipairs(sides[side.key].buttons) do b:EnableMouse(here and true or false) end
			sides[side.key].buttons[OUT.At("off")]:SetAlpha(keyed and LOCKED or 1)
			-- (Yours: no drawer to tuck a side bar into, that is the console's. Dimmed, saying why.)
			sides[side.key].buttons[OUT.At(false)]:SetAlpha(mine and LOCKED or 1)
			sides[side.key]:Refresh()
		end
		gryphons:Refresh()
		-- (A side bar turned off has nothing to draw: shown as not there.)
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

-- A piece moved or sized on the screen: yours is drawn again on the page in sight, once for every piece that moved
-- in that frame. A window is no piece of it.
local function Redraw()
	LIVE.due = nil
	-- (A piece in your hand: drawn once you let go of it.)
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

-- A setup gives every bar. (Bars that grew with the character were a choice once: one that still has them
-- gets every bar the next time it is set up.)
local function Grows()
	return false
end

-- The menu's drawer, the bag buttons and the side bars are settings (Options.lua, ShyBags'): set through the
-- list, as a click there would.
local Change = Shy.Settings.Change

local function SetMenu(drawer, bags)
	Change("Dock", "menuDrawer", drawer and true or false)
	if bags then Change("Bags", "bagButtons", bags) end
end

-- (Pinned only while the console's layout is in use: a pin is kept per layout.)
local function SetSides(sides)
	if not sides then return end
	for _, key in ipairs({ "left", "right" }) do
		-- (A side bar turned off has no drawer to pin: its bar is off, Bars. Your keys bring it back on all the same:
		-- out in view then, never in a drawer you didn't ask for.)
		local pin = sides[key]
		if pin == "off" and Keyed() then pin = true end
		if pin ~= nil and pin ~= "off" then Change("Dock", "side." .. key, pin) end
	end
end

-- The drawer and the bag buttons are profile settings: written now when the character stays on its
-- profile, else kept by the setup until the profile it switches to has loaded after the reload.
local function Keep(answers)
	SetMenu(answers.drawer, answers.bags)
	if answers.gryphons ~= nil then ns.SetGryphons(answers.gryphons, answers.asked) end
end

-- Live: the layout written and applied now (Layout.SetUp's live way), the drawer and the bag buttons set.
-- Off, what stood when the window opened (worn) goes back. Nothing is written for picks that stand already.
local worn
local triedGame   -- the game's layout on the screen now (pick.game's), tried by O.Wear

local function Standing(pick)
	local L, keeper = ns.Layout, Keeper()
	return L.IsActive() and not L.IsStale() and L.Size() == pick.size and L.Style() == (pick.style or L.Style())
		and Grows() == Grow(pick) and (ns.T.db.menuDrawer ~= false) == (pick.drawer and true or false)
		and not (keeper and pick.bags and keeper:BagButtons() ~= pick.bags) and BarsStand(pick)
end

-- The game's settings for what the layout holds (the game step's rows): put on before it is laid out, while
-- the plan picks them. The cooldown manager and your health and power are this addon's settings (Layout.lua's
-- L.Switch, which every setup runs): never switched here as well, or the two would fight.
local PIECES = { "damageMeter" }
local function Pieces(on)
	local changed = false
	for _, key in ipairs(PIECES) do
		if S.Live and S.Live(key, on) then changed = true end
	end
	return changed
end

-- A console layout holds the damage meter in its wing: picked, the meter comes with it, whatever the game
-- settings' page ticks (plan.claimed, read by Setup.Picked and the game step).
local function Claim(plan)
	plan.claimed = plan.claimed or {}
	for _, key in ipairs(PIECES) do plan.claimed[key] = plan.screen.on and true or nil end
end

function O.Wear(plan)
	planned = plan
	local L, pick = ns.Layout, plan.screen
	Claim(plan)
	if not worn or InCombatLockdown() then return end
	-- A game layout picked (pick.game): tried on the screen once (Layout.TryGame), then it stands.
	if not pick.on and pick.game then
		if L.Previewing() and triedGame == pick.game then return end
		local game = Game(pick)
		triedGame = nil
		if game and not game.off() and L.Report(L.TryGame(game.preset)) then triedGame = pick.game end
		return
	end
	if not pick.on then
		-- Yours: a layout of ours tried is let go of, then your own as picked here (its bars, the gryphons, the bag
		-- buttons). The gryphons as you had them, unless you picked them here; the menu's drawer as it was.
		Pieces(false)
		if L.Previewing() then L.Unpreview() end
		if not pick.gryphonsSet then pick.gryphons = worn.gryphons end
		if pick.gryphons ~= nil then ns.SetGryphons(pick.gryphons) end
		SetMenu(worn.drawer, pick.bags or worn.bags)
		OwnBars(pick.own)
		ns.T:Apply()
		return
	end
	-- In a setup's order: the meter, the cooldown manager and your display first, then the bars, then the
	-- layout once they're up (Layout.Wear).
	-- The side bars are pinned out or tucked on the layout once it is the one in use (a pin is kept per layout).
	local function Racks() SetSides(pick.sides) end
	local switched = Pieces(true)
	-- (The gryphons first: the layout keeps room beside the bars for them, so one switched lays it out again.)
	local gryphed = pick.gryphons ~= nil and ns.SetGryphons(pick.gryphons)
	if not switched and not gryphed and Standing(pick) or not L.CanSetUp() then
		Racks()
		Shy:Fire("SHY_CONSOLE")
		return
	end
	SetMenu(pick.drawer and true or false, pick.bags)
	L.Wear(pick.size, pick.style, { grow = Grow(pick), step = Bars(pick), settle = switched }, function()
		ns.T:Apply()
		Racks()
		Shy:Fire("SHY_CONSOLE")
	end)
end

-- The layout a build's role has: a healer's, a tank's. Only once something says what you play: the build picked
-- in this setup, or a talent point spent. Before that the build is just the one the class starts with.
-- The screen as it stands when the plan is made: the console in use or not, laid out for this screen or not, and
-- in which layout and size. (Read once: a preview put on later is not what you have.)
local function Had()
	local L = ns.Layout
	local active = L.IsActive()
	return { active = active, stale = active and L.IsStale(), size = L.Size(), style = L.Style() }
end

local function Named(style, size)
	return ns.Preview.STYLES[style or ns.Layout.Style()] .. ", " .. ns.Preview.NAMES[size]:lower()
end

-- The layout by role each build's role takes, and why, in a sentence's end.
local SUITED = { damage = "center", healer = "healer", tank = "tank" }
local WHY = { center = "you deal damage", healer = "you're a healer", healerside = "you're a healer", tank = "you're a tank" }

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
	-- (The healer's band needs a wide screen: on a narrower one your group stands at the side.)
	if style == "healer" and not ns.Console.Fits(style, UIParent:GetWidth(), UIParent:GetHeight()) then style = "healerside" end
	return style and ns.Console.STYLES[style] and style or nil
end
O.Suited = Suited   -- (the Screen room's "Try" on your own layout: the layout your build's role has)

S.Step({
	id = "screen", order = 20, title = "Screen", glyph = "window", guided = true,
	-- The welcome's picture of it: your screen in the layout picked, as its page draws it.
	Picture = function(parent, width)
		local P = ns.Preview
		local look
		local stage = P.Stage(parent, width, { band = true, look = function() return look end })
		local f = stage.holder
		f:SetPoint("CENTER")
		function f:Refresh(plan)
			planned = plan
			local pick = plan.screen
			-- (yours, laid out by hand: the console layout it is based on, what Reset brings back)
			look = plan.theme and plan.theme.look
			stage:Lay(pick.size, pick.style or ns.Layout.Style(), Grow(pick) and true or "all", P.From(look))
		end
		return f
	end,
	why = function(plan)
		local pick = plan.screen
		if not pick.on then
			if pick.custom then
				return "based on " .. ns.Preview.STYLES[pick.style or ns.Layout.Style()] .. ", " .. ns.Preview.NAMES[pick.size]:lower()
			end
			-- (Yours stays: said with what else there is.)
			return ("%d layouts to try when you want one"):format(#ns.Console.OFFERED)
		end
		return pick.suited and pick.style == pick.suited and ("because " .. WHY[pick.suited]) or nil
	end,
	ask = "How do you want your screen laid out?",
	lead = function(plan)
		local costs = plan.screen and O.Costs(plan.screen)
		if costs then return UI.Wrap(C.alert, costs), true end   -- (true: said in a short window too)
		local words = "Pick a layout and a size for your bars and chat. The pictures show how your screen will look."
		local suited = plan.screen and plan.screen.suited
		if suited and plan.screen.style == suited then
			words = words .. " The " .. ns.Preview.STYLES[suited] .. " layout is picked because " .. WHY[suited] .. "."
		end
		return words
	end,
	-- The build picked changed: a character the console was never set up for takes its role's layout, unless the
	-- player picked a layout here already.
	Follow = function(plan)
		planned = plan
		local pick = plan.screen
		if not pick or pick.chosen or ns.char.style ~= nil then return end
		local suited = Suited(plan)
		pick.suited, pick.style = suited, suited or pick.base
		-- (Not your pick: your keys stay as they are, kept on every bar.)
		if pick.on then O.Dress(pick) end
	end,
	brief = function(plan)
		local pick = plan.screen
		if not pick.on then return pick.custom and "Custom" or "Your layout, as it is" end
		return Named(pick.style, pick.size)
	end,
	-- What finishing replaces: the game's layout, one laid out for another screen, or the console in another layout
	-- or size. Nothing when yours is kept or it stands as picked.
	now = function(plan)
		local pick, had = plan.screen, plan.screen.had
		if not pick.on or not had then return nil end
		if not had.active then return "the game's layout" end
		if had.stale then return "a layout for another screen" end
		if had.style ~= pick.style or had.size ~= pick.size then return Named(had.style, had.size) end
		return nil
	end,
	-- Your layout changed by hand (Edit Mode, layout mode) since the plan was made: read again, unless a layout was
	-- picked here, which stands.
	-- -> true when what it reads changed. (Our own layout written saves Edit Mode too: read again, it is as it was,
	-- and the page isn't put on the screen again for it. Else each wear would bring the next.)
	Restate = function(plan)
		local pick = plan.screen
		if not pick or pick.chosen then return false end
		local custom, named = ns.Layout.Custom()
		local on = not custom and ns.Layout.IsActive() == true
		local changed = pick.custom ~= (custom or nil) or pick.named ~= named or pick.on ~= on
		pick.custom, pick.named, pick.on = custom or nil, named, on
		if not ns.Layout.Previewing() then   -- (a preview is not what you have)
			local had, was = Had(), pick.had
			changed = changed or not was or was.active ~= had.active or was.stale ~= had.stale or was.size ~= had.size
				or was.style ~= had.style
			pick.had = had
		end
		return changed
	end,
	-- Yours, or never set up: one click back to the console, in the layout your build's role has.
	resets = function(plan)
		local pick = plan.screen
		if pick.on or not ns.Layout.CanSetUp() then return nil end
		return pick.custom and "Reset" or "Try one"
	end,
	Reset = function(plan)
		local pick = plan.screen
		pick.on, pick.chosen = true, true
		pick.style = pick.suited or pick.base
		O.Dress(pick)
		planned = plan
		O.KeysFor(plan)
		Claim(plan)
	end,
	last = true,   -- writing the layout ends in a reload, so every other step runs first
	-- A layout worn live, or one owing its reload (a cooldown piece switched and back): Finish settles it.
	owes = function() return ns.Layout.Previewing() or ns.Layout.Owed() end,
	-- Your screen stays as it is unless a layout is picked: the game's own, a layout of yours, or the console made
	-- your own (Layout.Custom: laid out again, every change would be undone). Only a console in use, as it was set
	-- up, is set up again.
	Plan = function(plan)
		planned = plan
		local keeper = Keeper()
		local custom, named = ns.Layout.Custom()
		-- A character the console was never set up for gets the layout its build's role has (Suited). base: the
		-- layout it has otherwise, for a build picked later that has none of its own.
		local suited
		if ns.char.style == nil then suited = Suited(plan) end
		local base = ns.Layout.Style()
		plan.screen = { on = not custom and ns.Layout.IsActive() == true, custom = custom or nil, named = named, size = ns.Layout.Size(), style = suited or base,
			base = base, suited = suited, had = Had(), grow = Grows(), drawer = ns.T.db.menuDrawer ~= false, gryphons = ns.Gryphons(),
			bags = keeper and keeper:BagButtons() or nil, own = OwnNow(),
			sides = { left = ns.Drawers.RackOut("left"), right = ns.Drawers.RackOut("right") } }
		-- (Your layout in use: your bars as they are. A fresh one starts without side bars.)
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
	Lines = O.Lines,
	Run = function(plan)
		planned = plan
		local pick = plan.screen
		Claim(plan)
		-- Yours: your bars are the game's own switches, on already. The gryphons and the bag buttons are this profile's
		-- settings, kept (after the reload, on a profile it moves to); the menu's drawer as it stands.
		if not pick.on then
			local answers = { drawer = ns.T.db.menuDrawer ~= false, bags = pick.bags, gryphons = pick.gryphons, asked = pick.gryphonsSet }
			if S.Act(plan) == "stay" then Keep(answers) else S.Wait("screen", answers) end
			-- (A game layout tried: kept, and the reload settles it.)
			if pick.game and ns.Layout.Previewing() then
				ns.Layout.Keep()
				return true
			end
			return false
		end
		local answers = { drawer = pick.drawer and true or false, bags = pick.bags, gryphons = pick.gryphons, asked = pick.gryphonsSet }
		local opts = { grow = Grow(pick), step = Bars(pick), pieces = false }
		if S.Act(plan) == "stay" then
			Keep(answers)
		else
			-- The layout is written for the picks; the settings follow once the profile has loaded.
			S.Wait("screen", answers)
			opts.drawer = answers.drawer
			if answers.bags then opts.bags = answers.bags == "screen" end
		end
		-- On the screen already (O.Wear): kept, and the reload settles what was applied live. Written again
		-- first if it no longer fits the picks (a piece unticked on the game page since).
		-- (Out or tucked only: a side bar turned off has no drawer to pin.)
		local function Pinned(v)
			if type(v) == "boolean" then return v end
			if v == "off" and Keyed() then return true end   -- (on for your keys: out in view)
		end
		local sides = pick.sides and { left = Pinned(pick.sides.left), right = Pinned(pick.sides.right) }
		if ns.Layout.Previewing() then
			opts.keep = true   -- (the menu's drawer as the player left it)
			if not Standing(pick) then ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts)) end
			ns.Layout.Keep()
			SetSides(sides)
			return true
		end
		local ok = ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts))
		-- The side bars' pins are the layout's: pinned again after the reload, once it is surely the one in use.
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
		-- (Only what moved goes back: laying the console out again for nothing stalls the screen.)
		local keeper = Keeper()
		local changed = ns.T.db.menuDrawer ~= kept.drawer or (keeper and kept.bags and keeper:BagButtons() ~= kept.bags)
		if changed then SetMenu(kept.drawer, kept.bags) end
		if not moving then
			if ns.Layout.Previewing() then
				changed = true
				ns.Layout.Unpreview()
			end
			-- (Still the console's layout: one set up before. Its side bars as they were.)
			SetSides(kept.sides)
			-- (Your own bars as the game had them switched: any changed here on Yours go back.)
			if OwnBars(kept.own) then changed = true end
			if ns.Layout.Owed() then Shy.Reload("Your screen's back how you had it. A quick reload settles your bars.") end
		end
		if changed then ns.T:Apply() end
	end,
})

-- Edit Mode saved, or layout mode closed: setup's screen line reads your layout again (it says Custom once you've
-- made it yours).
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
