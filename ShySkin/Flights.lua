-- The flight master's window: a list of flights on the left, the flight map on the right, a Fly button below. It's a
-- Shop.Desk: our window lies over the game's TaxiFrame, which stays open but empty.
--
-- Names used here:
--   lead         the flight your guide or route wants. It has a taller row at the top, and is picked as the window opens.
--   visit.want   that flight's slot, from ShyQuest
--   slot         the game's number for a point on the flight map
--   hop          one leg of a flight, from one point to the next
--   mark         a point on our map
--   band, foot   the window's top and bottom strips
--
-- One click picks a flight, a second click or Fly takes it. Never take a flight without a click, not even the lead.
-- ns.Claim("flights") tells ShyQuest that this window handles the flight.

local ADDON, ns = ...
local UI = Shy.UI
local Theme = Shy.Theme
local Maps = Shy.Maps
local C = UI.colors
local Shop = ns.Shop
local Talk = Shy.Talk
local WIN = Talk and Talk.WIN

local L = {
	w = 760, h = 560, least = { 600, 440 },
	top = 8,                               -- from the band to the list and the map
	list = 280,                            -- the list's width
	gap = 18,                              -- between the list and the map
	right = 14,                            -- the map's right margin
	kick = 24,                             -- a section heading's height, with the gap below it
	row = 30, rowGap = 2,
	lead = 46, sign = 22,                  -- the lead's row height, and its icon's size
	between = 10,                          -- from the lead's row to the next heading
	clock = 42,                            -- width of a row's time
	key = 22,                              -- a button's height
	pills = -44,                           -- y of the band's second line
	mark = 18, picked = 24, hovered = 22, stop = 12,   -- mark sizes. stop: a point the flight only passes
	apart = 18 / 580,                      -- closest two marks can be, as a fraction of the map. The same as the game's.
	frame = 7,                             -- the map's margin inside its frame's border
	route = 3,                             -- the route line's width, in pixels
	again = 0.5,                           -- longest time between two clicks that take a flight, in seconds
}
local STEEL = Theme.MARK.steel
local TRAVEL = Theme.TRAVEL.flight
local GUIDE = C.alert                      -- the lead's color, while it's picked or under the mouse
local NONE = {}

local WORDS = {
	title = "Flight Master", guide = "Your guide", route = "Your route", rest = "Somewhere else",
	flights = "%d flights", one = "1 flight", none = "No flights from here",
	fly = "Fly to %s", pick = "Pick a flight", noGold = "Not enough gold",
	air = "%s in the air", about = "About %s in the air", stops = "Stops at %s", here = "You are here",
	choose = "Choose", flyKey = "Fly",   -- gamepad button names
}

local M              -- the module
local desk           -- our window (Shop.Desk)
local own = { rows = {}, marks = {} }   -- our frames
local visit = {}     -- { want, whose }. whose: "guide" or "route". desk:Meet adds the flight master's name and role.
-- slot -> { slot, kind, full, name, zone, x, y, cost, seconds, timed }. kind: the game's node type. seconds: the time in
-- the air. timed: you've flown it, so the time isn't an estimate.
local spots = {}
local order = {}     -- the same tables, in the game's order
local flights = {}   -- the ones you can fly to without the lead, quickest first
local picked         -- slot
local hovered        -- slot. The mouse is on its row or mark
local clicked        -- the last click: { slot, at }
local Refresh, Stale, Draw, DrawMap, DrawFoot

local function Text(parent, font, color)
	return Shop.Text(parent, font, color)
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

local function Wide(text)
	local wide = text:GetUnboundedStringWidth()
	return (issecretvalue(wide) or not wide) and 0 or math.ceil(wide)
end

-- Moves marks that are closer than L.apart away from each other, the way the game does on its map.
local function Apart()
	local near = L.apart
	local placed = {}
	for _, f in ipairs(order) do
		if f.kind ~= "DISTANT" then
			for _, other in ipairs(placed) do
				local dx, dy = f.x - other.x, f.y - other.y
				local d2 = dx * dx + dy * dy
				if d2 < near * near then
					if d2 <= 0 then dx, dy, d2 = near, 0, near * near end
					local scale = near / math.sqrt(d2)
					f.x, f.y = other.x + dx * scale, other.y + dy * scale
				end
			end
			placed[#placed + 1] = f
		end
	end
end

local function Sooner(a, b)
	local at, bt = a.seconds or math.huge, b.seconds or math.huge
	if at ~= bt then return at < bt end
	return a.name < b.name
end

local function Read()
	wipe(spots)
	wipe(order)
	wipe(flights)
	local Offer = Shy.Way.Flight.Offer
	for slot = 1, NumTaxiNodes() do
		local kind = TaxiNodeGetType(slot)
		if kind == "CURRENT" or kind == "REACHABLE" or kind == "DISTANT" then
			local x, y = TaxiNodePosition(slot)
			local full = TaxiNodeName(slot) or ""
			local name, zone = full:match("^(.-),%s*(.+)$")
			local f = { slot = slot, kind = kind, full = full, name = name or full, zone = zone or "", x = x or 0, y = y or 0 }
			spots[slot] = f
			order[#order + 1] = f
			if kind == "REACHABLE" then
				f.cost = TaxiNodeCost(slot) or 0
				if Offer then f.seconds, f.timed = Offer(slot) end
				if slot ~= visit.want then flights[#flights + 1] = f end
			end
		end
	end
	table.sort(flights, Sooner)
	Apart()
end

-- Returns the point at a slot if you can fly there, or nil.
local function Flight(slot)
	local f = slot and spots[slot]
	if f and f.kind == "REACHABLE" then return f end
end

-- Returns the flight's hops, each as { from slot, to slot }.
local function Hops(slot)
	local hops = {}
	for hop = 1, GetNumRoutes(slot) do
		hops[#hops + 1] = { TaxiGetNodeSlot(slot, hop, true), TaxiGetNodeSlot(slot, hop, false) }
	end
	return hops
end

local function Fly()
	local f = Flight(picked)
	if not f or f.cost > GetMoney() then return Refresh() end
	TakeTaxiNode(f.slot)
end

local function Pick(f)
	if f.kind ~= "REACHABLE" then return end
	local now = GetTime()
	if clicked and clicked.slot == f.slot and picked == f.slot and now - clicked.at <= L.again then
		clicked = nil
		return Fly()
	end
	clicked = { slot = f.slot, at = now }
	if picked ~= f.slot then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
	picked = f.slot
	Refresh()
end

local function Hover(slot)
	if hovered == slot then return end
	hovered = slot
	if own.side then Shop.Try(M, DrawMap) end
end

-- lead: make the taller row, with an icon, the zone under the name and the cost under the time.
local function MakeRow(lead)
	local row = CreateFrame("Button", nil, own.stock)
	row:SetHeight(lead and L.lead or L.row)
	row:RegisterForClicks("LeftButtonUp")
	-- lit and edge show on the picked row, hot under the mouse.
	row.lit = row:CreateTexture(nil, "BACKGROUND")
	row.lit:SetAllPoints()
	row.lit:SetColorTexture(1, 1, 1, 1)
	row.lit:Hide()
	row.edge = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.edge:SetPoint("TOPLEFT")
	row.edge:SetPoint("BOTTOMLEFT")
	row.edge:SetWidth(2)
	UI.Paint(row.edge, lead and GUIDE or Theme.Accent)
	row.edge:Hide()
	row.hot = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.hot, UI.HOVER.row)
	row.hot:Hide()
	row.name = Text(row, UI.NameFont(lead and UI.TYPE.card or UI.TYPE.body), lead and C.head or C.text)
	row.zone = Text(row, UI.TextFont(UI.TYPE.note), C.dim)
	row.time = Text(row, UI.NameFont(lead and UI.TYPE.card or UI.TYPE.body), C.head)
	row.time:SetJustifyH("RIGHT")
	row.cost = Text(row, UI.NameFont(UI.TYPE.small), C.dim)
	row.cost:SetJustifyH("RIGHT")
	if lead then
		row.mark = Maps.Mark(row, L.sign)
		row.mark:SetPoint("LEFT", 8, 0)
		row.inset = 8 + L.sign + 8
		row.name:SetPoint("TOPLEFT", row.inset, -7)
		row.zone:SetPoint("TOPLEFT", row.inset, -27)
		row.time:SetPoint("TOPRIGHT", -8, -7)
		row.cost:SetPoint("TOPRIGHT", -8, -28)
	else
		row.inset = 8
		row.name:SetPoint("LEFT", row.inset, 0)
		row.zone:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
		row.time:SetPoint("RIGHT", -8, 0)
		row.time:SetWidth(L.clock)
		row.cost:SetPoint("RIGHT", -(14 + L.clock), 0)
	end
	row.lead = lead
	row:SetScript("OnClick", function(self)
		if not self.flight then return end
		Pick(self.flight)
		-- On a gamepad, move on to Fly. B there comes back to this row.
		if picked == self.flight.slot and desk then Shop.Step(own.box, desk.def.frame(), own.fly, self) end
	end)
	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		if self.flight then Hover(self.flight.slot) end
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		Hover(nil)
	end)
	return row
end

local function Row(i)
	local row = own.rows[i]
	if not row then
		row = MakeRow(false)
		own.rows[i] = row
	end
	return row
end

-- Returns the text of a mark's tooltip.
local function Say(f)
	if f.kind == "CURRENT" then return WORDS.here end
	local lines = {}
	if f.seconds then lines[#lines + 1] = (f.timed and WORDS.air or WORDS.about):format(Clock(f.seconds)) end
	if f.cost > 0 then lines[#lines + 1] = UI.Money(f.cost, nil, 11) end
	local stops = {}
	local hops = Hops(f.slot)
	for i = 1, #hops - 1 do
		local stop = spots[hops[i][2]]
		if stop then stops[#stops + 1] = stop.name end
	end
	if #stops > 0 then lines[#lines + 1] = WORDS.stops:format(table.concat(stops, ", ")) end
	return table.concat(lines, "\n")
end

local function Mark(i)
	local mark = own.marks[i]
	if mark then return mark end
	mark = Maps.Mark(own.pins, L.mark)
	mark:SetScript("OnEnter", function(self)
		local f = self.flight
		if not f then return end
		Hover(f.slot)
		UI.Tip(self, f.full, Say(f))
	end)
	mark:SetScript("OnLeave", function(self)
		UI.TipHide(self)
		Hover(nil)
	end)
	mark:SetScript("OnMouseUp", function(self, button)
		if not (button == "LeftButton" and self.flight) then return end
		Pick(self.flight)
		-- The same step to Fly as in MakeRow.
		if picked == self.flight.slot and desk then Shop.Step(own.box, desk.def.frame(), own.fly, self) end
	end)
	own.marks[i] = mark
	return mark
end

local function Build()
	desk = Shop.Desk({
		id = "shyskin.flights", title = WORDS.title, is = "flight",
		portrait = "Interface\\Icons\\" .. (UnitFactionGroup("player") == "Horde" and "Ability_Mount_Wyvern_01" or "Ability_Mount_Gryphon_01"), glyph = "flight",
		width = L.w, height = L.h, least = L.least,
		frame = function() return TaxiFrame end,
		on = function() return M ~= nil and M.on == true end,
		try = function(fn) Shop.Try(M, fn) end,
		flow = function() if Stale then Stale() end end,
		close = function() CloseTaxiMap() end,
	})
	ns.Worn("flights", desk.box)   -- lets the player switch this window between their theme and the game's look
	local box, shell = desk.box, desk.shell
	own.box, own.shell, own.driver = box, shell, desk.driver
	local left = WIN.pad - 2

	local list = UI.ScrollArea(box, L.list, L.h, { smooth = true, shades = C.hud })
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", shell.band, "BOTTOMLEFT", left, -L.top)
	list:SetPoint("BOTTOMLEFT", shell.foot, "TOPLEFT", left, 2)
	list:SetWidth(L.list)
	list:SetFrameLevel(box:GetFrameLevel() + 3)
	own.list = list
	own.stock = CreateFrame("Frame", nil, list.content)
	own.stock:SetPoint("TOPLEFT")
	own.stock:SetSize(L.list, 1)
	own.kickLead = Shop.Kicker(own.stock)
	own.kickRest = Shop.Kicker(own.stock)
	own.lead = MakeRow(true)
	own.none = Text(own.stock, UI.TextFont(UI.TYPE.label), C.dim)
	own.none:SetPoint("TOPLEFT", 8, -6)
	own.none:SetText(WORDS.none)
	own.divide = box:CreateTexture(nil, "ARTWORK")
	own.divide:SetWidth(1)
	own.divide:SetPoint("TOP", shell.band, "BOTTOM", 0, 0)
	own.divide:SetPoint("BOTTOM", shell.foot, "TOP", 0, 0)
	own.divide:SetPoint("LEFT", UI.Body(box), "LEFT", 2 + left + L.list + L.gap / 2, 0)
	UI.Paint(own.divide, C.border, UI.RULE.line)

	-- The map, from back to front: `map` is the frame in the look's style, `sheet` holds the game's map art, `lines` the
	-- route and `pins` the marks. The sheet is a separate frame, so nothing the look draws covers the art.
	local stage = CreateFrame("Frame", nil, box)
	stage:SetFrameLevel(box:GetFrameLevel() + 3)
	own.stage = stage
	own.stageX = left + L.list + L.gap
	local map = CreateFrame("Frame", nil, stage)
	map:SetPoint("TOP")
	UI.Panel(map, { looks = true, brackets = false, line = false })
	own.map = map
	local sheet = CreateFrame("Frame", nil, map)
	sheet:SetFrameLevel(map:GetFrameLevel() + 1)
	UI.Skin(sheet, C.bg, C.border)
	own.sheet = sheet
	own.art = sheet:CreateTexture(nil, "ARTWORK")
	own.art:SetPoint("TOPLEFT", 1, -1)
	own.art:SetPoint("BOTTOMRIGHT", -1, 1)
	own.lines = CreateFrame("Frame", nil, sheet)
	own.lines:SetAllPoints(own.art)
	own.lines:SetFrameLevel(sheet:GetFrameLevel() + 1)
	own.lines:SetClipsChildren(true)
	own.pen = Maps.Pen(own.lines, "TOPLEFT", own.lines, true)
	own.pins = CreateFrame("Frame", nil, sheet)
	own.pins:SetAllPoints(own.art)
	own.pins:SetFrameLevel(sheet:GetFrameLevel() + 2)

	own.gold = Text(shell.foot, UI.NameFont(UI.TYPE.body), C.head)
	own.gold:SetPoint("LEFT", WIN.button, 0)
	own.fly = UI.Button(shell.foot, "", 96, Fly)
	own.fly:SetHeight(WIN and WIN.key or L.key)
	own.fly:SetFrameLevel(shell.foot:GetFrameLevel() + 2)
	own.fly.dims = true
	own.fly:Hide()

	-- The opening animation (see Shop.Desk): what moves up, and what fades in line by line (Pieces) or right away
	-- (Firsts). Both run every frame of it, so they fill the table they get.
	desk.risers = { { own.stock, list.content }, { stage, shell.band, own.stageX, -(WIN.band + L.top) } }
	desk.Pieces = function(out)
		out[1] = stage
		local n = 1
		if own.kickLead:IsShown() then n = n + 1; out[n] = own.kickLead end
		if own.lead:IsShown() then n = n + 1; out[n] = own.lead end
		if own.kickRest:IsShown() then n = n + 1; out[n] = own.kickRest end
		for _, row in ipairs(own.rows) do
			if row:IsShown() then
				n = n + 1
				out[n] = row
			end
		end
		return out
	end
	desk.Firsts = function(out)
		out[1], out[2] = own.gold, own.fly
		local n = 2
		for _, pill in ipairs(shell.pills) do
			n = n + 1
			out[n] = pill
		end
		return out
	end
	desk.Draw = function() Draw() end
	-- Where the gamepad starts.
	desk.First = function()
		if own.lead:IsShown() then return own.lead end
		for _, row in ipairs(own.rows) do
			if row:IsShown() then return row end
		end
	end
	stage.line = 2   -- it fades in with the second line of the list
	Shop.Pad(box, {
		A = { text = function(at)
			if at == own.fly then return WORDS.flyKey end
			if at and at.flight then return WORDS.choose end
			return ACTION_LABEL_SELECT
		end },
	})
end

-- The band: the flight master's role, then pills for the lead and the number of flights. Without any, the place.
local function DrawBand(wide)
	local shell = own.shell
	local role, place = desk:Meet("npc", visit)
	local words = math.max(80, wide - shell.left - WIN.pad)
	shell.role:SetWidth(words)
	local facts = {}
	local want = Flight(visit.want)
	if want then facts[#facts + 1] = { text = (visit.whose == "route" and WORDS.route or WORDS.guide) .. ": " .. want.name, tone = "alert" } end
	local all = #flights + (want and 1 or 0)
	if all > 0 then facts[#facts + 1] = { text = all == 1 and WORDS.one or WORDS.flights:format(all) } end
	local shown = shell:Pills(facts, L.pills)
	shell.sub:SetShown(shown == 0)
	shell.sub:SetText(role ~= "" and place or "")
	shell.sub:SetWidth(words)
end

local function DrawRow(row, f)
	row.flight = f
	row.name:SetText(f.name)
	row.zone:SetText(f.zone)
	row.time:SetText(f.seconds and ((f.timed and "" or "~") .. Clock(f.seconds)) or "")
	UI.Ink(row.time, f.timed and C.head or C.dim)
	row.cost:SetText(f.cost > 0 and UI.Money(f.cost, nil, 10, row.cost) or "")
	UI.Ink(row.cost, f.cost > GetMoney() and C.bad or C.dim)
	local wide = row:GetWidth()
	local on = picked == f.slot
	if row.lead then
		local words = math.max(40, wide - row.inset - math.max(Wide(row.time), Wide(row.cost)) - 18)
		row.name:SetWidth(words)
		row.zone:SetWidth(words)
		row.mark.color, row.mark.lit = on and GUIDE or STEEL, on
		row.mark:Set("flight", row.mark.color, on)
	else
		-- The name first, then the zone if at least 30 is left.
		local room = wide - row.inset - 14 - L.clock - Wide(row.cost) - 10
		local name = math.max(40, math.min(Wide(row.name), room))
		row.name:SetWidth(name)
		local rest = room - name - 6
		row.zone:SetShown(rest >= 30 and f.zone ~= "")
		row.zone:SetWidth(math.max(1, rest))
	end
	if on then
		local r, g, b = GUIDE[1], GUIDE[2], GUIDE[3]
		if not row.lead then r, g, b = Theme.Accent() end
		row.lit:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.22), CreateColor(r, g, b, 0.02))
	end
	row.lit:SetShown(on)
	row.edge:SetShown(on)
end

local function DrawList()
	local stock = own.stock
	local y, line = 0, 0
	local width = L.list - 8
	local function Place(piece, tall)
		piece:ClearAllPoints()
		piece:SetPoint("TOPLEFT", stock, "TOPLEFT", 0, -y)
		piece:SetWidth(width)
		piece.line = line
		line = line + 1
		piece:Show()
		y = y + tall
	end
	local want = Flight(visit.want)
	own.kickLead:SetShown(want ~= nil)
	own.lead:SetShown(want ~= nil)
	own.kickRest:SetShown(want ~= nil and #flights > 0)
	if want then
		Place(own.kickLead, L.kick)
		own.kickLead:Say(visit.whose == "route" and WORDS.route or WORDS.guide)
		UI.Ink(own.kickLead.text, GUIDE)
		Place(own.lead, L.lead + L.between)
		DrawRow(own.lead, want)
		if #flights > 0 then
			Place(own.kickRest, L.kick)
			own.kickRest:Say(WORDS.rest, tostring(#flights))
		end
	end
	for i, f in ipairs(flights) do
		local row = Row(i)
		Place(row, L.row + L.rowGap)
		DrawRow(row, f)
	end
	for i = #flights + 1, #own.rows do own.rows[i]:Hide() end
	local none = not want and #flights == 0
	own.none:SetShown(none)
	if none then y = 30 end
	own.list.content:SetSize(L.list, math.max(1, y))
	stock:SetSize(L.list, math.max(1, y))
	own.list:Update()
end

-- Insets the map art past the look's border and L.frame. It uses the border's widest side, so the map stays square. Runs
-- on every draw, because the border can change with the theme.
local function Frame()
	local h = own.map.shyLook
	local rim = math.max(UI.LookBorder(h)) + L.frame
	if rim == own.rim then return end
	own.rim = rim
	own.sheet:ClearAllPoints()
	own.sheet:SetPoint("TOPLEFT", rim, -rim)
	own.sheet:SetPoint("BOTTOMRIGHT", -rim, rim)
	UI.LookContent(h, { rim, rim, rim, rim })
end

-- The color on the map for a flight that's picked or under the mouse.
local function Wears(f)
	return f.slot == visit.want and GUIDE or TRAVEL
end

-- Draws the marks, and the route of the flight under the mouse or the picked one. A point you can't fly to only shows if
-- that route passes it.
DrawMap = function()
	local side = own.side - 2 * own.rim - 2   -- the art's size: inside the frame and the sheet's 1px line
	local shown = Flight(hovered) or Flight(picked)
	local hops = shown and Hops(shown.slot) or NONE
	own.way = shown and Wears(shown) or nil
	local passed = {}
	for _, hop in ipairs(hops) do passed[hop[1]], passed[hop[2]] = true, true end

	local lift = own.pins:GetFrameLevel()
	local i = 0
	for _, f in ipairs(order) do
		local x, y = f.x, f.y
		local stop = f.kind == "DISTANT"
		if (not stop or passed[f.slot]) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
			i = i + 1
			local mark = Mark(i)
			mark.flight = f
			local on = f.slot == picked
			local over = f.slot == hovered and f.kind == "REACHABLE"
			local size = stop and L.stop or on and L.picked or over and L.hovered or L.mark
			local color = stop and STEEL or f.kind == "CURRENT" and C.good or (on or over) and Wears(f) or STEEL
			mark.color, mark.lit = color, on or over
			mark:EnableMouse(not stop)
			mark:SetSize(size, size)
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", own.pins, "TOPLEFT", x * side, -y * side)
			mark:SetFrameLevel(lift + (on and 3 or over and 2 or 1))
			mark:Set("flight", color, on or over)
			mark:Show()
		end
	end
	for j = i + 1, #own.marks do
		own.marks[j]:Hide()
		own.marks[j].flight = nil
	end

	local pen = own.pen
	Maps.Begin(pen, 1)
	for _, hop in ipairs(hops) do
		local a, b = spots[hop[1]], spots[hop[2]]
		if a and b then
			Maps.Segment(pen, a.x * side, a.y * side, b.x * side, b.y * side,
				L.route, 1, own.way, nil, Maps.JOURNEY)
		end
	end
	Maps.Finish(pen)
end

DrawFoot = function()
	local gold = own.gold
	gold:SetText(UI.Money(GetMoney(), nil, 12, gold))
	local f = Flight(picked)
	local fly = own.fly
	fly:SetTone(f and f.slot == visit.want and GUIDE or nil)
	if f then
		fly.text:SetText(WORDS.fly:format(f.name))
		fly:SetUsable(f.cost <= GetMoney(), WORDS.noGold)
	else
		fly.text:SetText(WORDS.pick)
		fly:SetUsable(false)
	end
	own.shell:Answers({ fly }, Wide(gold) + 16)
end

Draw = function()
	local f = TaxiFrame
	Read()
	if not Flight(picked) then picked = nil end
	if hovered and not spots[hovered] then hovered = nil end

	local box = own.box
	local wide, tall = UI.BodySize(box)
	if issecretvalue(wide) or not wide or wide <= 0 then wide = L.w end
	if issecretvalue(tall) or not tall or tall <= 0 then tall = L.h end
	-- Make the game's empty window as wide as ours, up to L.w, so other windows it opens don't overlap ours.
	Shop.Size(f, math.min(wide, L.w), f:GetHeight())
	-- How far the look's frame reaches into the body on each side.
	local inL, inR = UI.BodyFlush(box)
	local across = wide - inL - inR

	DrawBand(across)
	DrawList()
	local width = math.floor(across - own.stageX - L.right)
	local room = tall - (UI.HEAD.window.line + UI.LINE) - WIN.band - WIN.foot - 6 - 2 * L.top
	own.stage:SetSize(math.max(60, width), math.max(60, room))
	own.side = math.floor(math.max(60, math.min(width, room)))
	own.map:SetSize(own.side, own.side)
	Frame()
	DrawMap()
	DrawFoot()
	desk:Motion()
end

Refresh = function()
	if not (M and M.on and own.box) then return end
	if TaxiFrame:IsShown() then Shop.Try(M, Draw) end
end

Stale = Shop.Later(function() Refresh() end)

-- Hides the game's buttons for the points. The game creates them as the map opens, so this runs every time.
local function Away()
	local attic = Shop.AtticOf(TaxiFrame)
	for _, kid in ipairs({ TaxiFrame:GetChildren() }) do
		if kid ~= own.box and kid ~= attic and not kid:IsForbidden() then Shop.PutAway(TaxiFrame, kid) end
	end
end

local function Begin()
	wipe(visit)
	picked, hovered, clicked = nil, nil, nil
	Away()
	own.art:SetTexCoord(0, 1, 0, 1)
	SetTaxiMap(own.art)
	local quest = Shy.addons.Quest
	if quest and quest.Flight then
		local slot, whose = quest:Flight()
		visit.want, visit.whose, picked = slot, whose, slot
	end
	own.list:SetVerticalScroll(0)
	desk:Begin("npc")
	Refresh()
	Stale()   -- again next frame, because ShyWay works out the flight times as the map opens
end

local function EndVisit()
	wipe(visit)
	picked, hovered, clicked = nil, nil, nil
	if desk and desk.motion then desk:Rest() end
end

local EVENTS = { "TAXIMAP_CLOSED", "TAXI_NODE_STATUS_CHANGED", "PLAYER_MONEY" }

local function Hook()
	TaxiFrame:HookScript("OnShow", function()
		if not (M.on and desk) then return end
		Shy.HUD.Update(own.box)
		Shop.Try(M, Begin)
	end)
	TaxiFrame:HookScript("OnHide", EndVisit)
	local watch = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function(_, event)
		if event == "TAXIMAP_CLOSED" then
			EndVisit()
		elseif M.on and TaxiFrame:IsShown() then
			Stale()
		end
	end)
end

local function Paint(m, kit)
	Shop.Try(m, function()
		if not desk then Build() end
		Shy.HUD.Update(own.box)
		Shop.Empty(kit, TaxiFrame, own.box)
		ns.Claim("flights", true)
		Refresh()
	end)
end

local function Clear(m)
	if m.on then return end   -- only repainting, so keep the layout
	if desk then desk:Rest() end
	Shop.Refill(TaxiFrame)
	Shop.Unsize(TaxiFrame)
	ns.Claim("flights", false)
	if own.box then Shy.HUD.Update(own.box) end
end

M = ns.Module({
	id = "flights",
	title = "Flight master",
	desc = "The flight map becomes a window you can resize, with each flight's time, cost and route.",
	group = "rebuilt",
	words = "taxi flight path",
	Ready = function() return TaxiFrame ~= nil and Shop ~= nil and WIN ~= nil end,
	-- Claim before the window is first built, so ShyQuest already knows on your first visit.
	Switch = function(_, on) ns.Claim("flights", on) end,
	opens = function() return TaxiFrame end,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
	own = own,   -- for tests
})
