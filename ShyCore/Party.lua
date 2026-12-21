-- Shy.Party: your group's business at the top's middle, one piece in the drawer under the head. Your run (what
-- it is, how many of how many, what it still needs), the replies waiting, and the routes someone suggests, each
-- with Accept and Decline at its end. Every one is a row of the column's tray (Shy.Top.Make.Cell). The addons
-- that know these things say them here: the piece, its look and its settings are one, in layout mode as in play.
--
--   Shy.Party.Run({ name, count, size, need = { tank = 0, healer = 1, dps = 2 }, full = true, unread = 2,
--       open = function(replies) end,                -- a click: the run, or (true) the replies
--       menu = function(root) end })                 -- its right click. nil: no run and nothing waiting
--       need: what the run still needs, by role, drawn as the family's role marks with a count each
--   Shy.Party.Offers({ { key, from, color = { r, g, b }, says = "Goldshire  ·  4 min", at, till,
--       accept = fn, decline = fn, show = fn }, ... })   -- the routes waiting for your answer, oldest first
--   Shy.Party.Setting(key, { label, get, set, hint, shown })   -- a setting of the piece's: an "On" box in its layout panel (shown(): only while true)
--   Shy.Party.Toggle(toggle)                             -- the switch a deck shows for it (HUD.Create's `toggle`)
--   Shy.Party.Rows()                                     -- what it shows: { { kind = "run" | "replies" | "offer",
--                                                        -- cell, offer }, ... } (samples in layout mode)
--   Shy.Party.Box()
--
-- A row never cuts our words. Its parts stand by priority in the width it has: the name first and whole, what
-- stands at its right always, the rest whole or not at all. A name typed by a player that is longer than the row
-- ends at a word, and the row's hover gives it whole, with whatever else was left out.
--
--   UI.RoleMarks(parent, size) -> marks   the family's role marks: a mark and a count for each role still needed
--     marks:Set(need) -> width            need: { tank, healer, dps } counts (0: left out); 0 wide with none
--   UI.RoleWords(need)                    the same in words ("a tank, a healer and 2 DPS"), nil with none

local Shy = Shy
local HUD, UI, Theme, Skin = Shy.HUD, Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors

local P = {}
Shy.Party = P

local CELL = Shy.Top.Make.CELL
local ROW, RULE = CELL.ROW, CELL.RULE
local K = {
	LEAST = 200,        -- the narrowest its rows stand
	MOST = 360,         -- the most a row's words are given
	BUTTON = CELL.ROW,  -- Accept and Decline: square, a row tall
	MARK = 12,          -- their signs
	PULSE = 0.8,        -- seconds a new offer's light takes to die
	ROLE = 12,          -- a role mark
	APART = 2,          -- between a role's mark and its count
	ROLES = 6,          -- between two roles
	CUT = "...",        -- after a name ended at a word
}
local DOT = "  \194\183  "
local TIMES = "\195\151"
local SAMPLE = {
	run = { name = "Deadmines", count = 3, size = 5, need = { tank = 0, healer = 1, dps = 1 }, sample = true },
	offer = { key = "sample", from = "Thrall", color = { 0.0, 0.44, 0.87 }, says = "Goldshire" .. DOT .. "4 min", sample = true },
}

local box, tray
local run, offers = nil, {}
local settings, order = {}, {}
local cells = {}      -- the rows made, reused in order
local shown = {}      -- { kind, cell, offer } as laid now
local cameAt = {}     -- offer key -> when it came (its light)

local function Sampled()
	return box ~= nil and HUD.Sampling(box) and run == nil and #offers == 0
end

---------------------------------------------------------------------------
-- Role marks
---------------------------------------------------------------------------
local ROLE = {
	order = { "tank", "healer", "dps" },
	atlas = { tank = "groupfinder-icon-role-micro-tank", healer = "groupfinder-icon-role-micro-heal",
		dps = "groupfinder-icon-role-micro-dps" },
	words = { tank = { "a tank", "%d tanks" }, healer = { "a healer", "%d healers" }, dps = { "a DPS", "%d DPS" } },
}

-- How wide words stand whole, or nil where the game keeps it back.
local function Wide(fs)
	local w = fs:GetUnboundedStringWidth()
	if w == nil or issecretvalue(w) then return nil end
	return w
end

local function MarksSet(self, need)
	local x = 0
	for _, slot in ipairs(self.slots) do
		local n = type(need) == "table" and tonumber(need[slot.role]) or 0
		local on = n > 0
		slot.icon:SetShown(on)
		slot.count:SetShown(on)
		if on then
			if x > 0 then x = x + K.ROLES end
			slot.icon:ClearAllPoints()
			slot.icon:SetPoint("LEFT", self, "LEFT", x, 0)
			x = x + K.ROLE + K.APART
			slot.count:SetText(n)
			slot.count:ClearAllPoints()
			slot.count:SetPoint("LEFT", self, "LEFT", x, CELL.RIGHT_Y or 0)
			x = x + math.ceil(Wide(slot.count) or 0)
		end
	end
	self.width = x
	self:SetWidth(math.max(1, x))
	return x
end

function UI.RoleMarks(parent, size)
	size = size or K.ROLE
	local f = CreateFrame("Frame", nil, parent)
	f:EnableMouse(false)
	f:SetSize(1, size)
	f.slots = {}
	for i, role in ipairs(ROLE.order) do
		local icon = f:CreateTexture(nil, "ARTWORK")
		icon:SetSize(size, size)
		icon:SetAtlas(ROLE.atlas[role], false)
		local count = UI.Words(f, UI.NameFont(CELL.RIGHT), C.head, { wrap = false })
		f.slots[i] = { role = role, icon = icon, count = count }
	end
	f.width = 0
	f.Set = MarksSet
	return f
end

function UI.RoleWords(need)
	if type(need) ~= "table" then return nil end
	local parts = {}
	for _, role in ipairs(ROLE.order) do
		local n = tonumber(need[role]) or 0
		if n > 0 then parts[#parts + 1] = n == 1 and ROLE.words[role][1] or ROLE.words[role][2]:format(n) end
	end
	if #parts == 0 then return nil end
	if #parts == 1 then return parts[1] end
	return table.concat(parts, ", ", 1, #parts - 1) .. " and " .. parts[#parts]
end

---------------------------------------------------------------------------
-- A row's words, by priority
---------------------------------------------------------------------------
-- `text` in `fs`; nil where its width can't be read.
local function Say(fs, text)
	fs:SetText(text)
	return Wide(fs)
end

-- `text` in `fs`, ended at a word to fit `room`, K.CUT after it. Whether it was cut. (A single word longer than the
-- row is ended by the row's edge.)
local function AtWord(fs, text, room)
	local w = Say(fs, text)
	if not w or w <= room then return false end
	local words = {}
	for word in text:gmatch("%S+") do words[#words + 1] = word end
	for n = #words - 1, 1, -1 do
		local last = words[n]:gsub("[,;:%.%-]+$", "")
		if last ~= "" then
			local said = Say(fs, table.concat(words, " ", 1, n - 1) .. (n > 1 and " " or "") .. last .. K.CUT)
			if said and said <= room then return true end
		end
	end
	fs:SetText(text)
	return true
end

-- What a row may add after its name: the run's role marks, or a few words ("Group is full").
local function Extra(cell)
	if not cell.marks then
		cell.marks = UI.RoleMarks(cell.over)
		cell.extra = UI.Words(cell.over, UI.TitleFont(CELL.NAME), C.dim, { wrap = false })
	end
	return cell.marks, cell.extra
end

-- The name's right end, `from` in from the cell's right.
local function NameEnds(cell, from)
	cell.name:SetPoint("RIGHT", cell, "RIGHT", -from, CELL.NAME_Y or 0)
end

-- A row's parts stood in the width it has (Lay; the sample). Says what was left out for its hover.
local function Seat(cell, kind, what, width)
	local marks, extra = Extra(cell)
	marks:Hide()
	extra:Hide()
	cell.whole, cell.wholeSays = nil, nil
	local left = CELL.TAB + CELL.PAD
	if kind == "run" then
		local name = what.name or "Your run"
		local said = Wide(cell.right) or 0
		local right = CELL.PAD + (said > 0 and said + CELL.GAP or 0)
		local room = width - left - right
		-- Whole or not at all: the marks of what it still needs, else the words it was handed (an older sender), or
		-- that it is full.
		local add, wide = nil, 0
		if what.full == true then
			extra:SetText("Group is full")
			add, wide = extra, Wide(extra) or 0
		elseif type(what.need) == "table" then
			wide = marks:Set(what.need)
			if wide > 0 then add = marks end
		elseif type(what.need) == "string" and what.need ~= "" then
			extra:SetText(what.need)
			add, wide = extra, Wide(extra) or 0
		end
		local nameWide = Say(cell.name, name) or 0
		if add and nameWide + CELL.GAP + wide <= room then
			add:ClearAllPoints()
			add:SetPoint("RIGHT", cell, "RIGHT", -right, add == marks and 0 or CELL.NAME_Y or 0)
			add:Show()
			NameEnds(cell, right + wide + CELL.GAP)
		else
			local cut = AtWord(cell.name, name, room)
			NameEnds(cell, right)
			if cut or add then
				cell.whole = name
				if what.full == true then cell.wholeSays = "Group is full."
				elseif type(what.need) == "table" then
					local words = UI.RoleWords(what.need)
					cell.wholeSays = words and ("Needs " .. words .. ".") or nil
				elseif add then cell.wholeSays = what.need end
			end
		end
	elseif kind == "replies" then
		local text = what.unread == 1 and "1 reply waiting" or (what.unread .. " replies waiting")
		if AtWord(cell.name, text, width - left - CELL.PAD) then cell.whole = text end
		NameEnds(cell, CELL.PAD)
	else
		-- Who first and whole. Then "suggests", then each part of what it says (the place, where, how far), each
		-- whole where it fits and left out where it doesn't. (Measured plain, then set in color: the same width.)
		local color = what.color or C.text
		local who, says = what.from or "", what.says or ""
		local room = width - left - 2 * K.BUTTON - CELL.PAD
		local plain, ink, lost = who, UI.Wrap(color, who), false
		local function Try(part, inked, after)
			local w = Say(cell.name, plain .. after .. part)
			if w and w <= room then
				plain, ink = plain .. after .. part, ink .. after .. inked
				return true
			end
			return false
		end
		local told = Try("suggests", UI.Wrap(C.dim, "suggests"), " ")
		local at = 1
		while at <= #says do
			local cut = says:find(DOT, at, true)
			local part = says:sub(at, (cut or #says + 1) - 1)
			if part ~= "" then
				if Try(part, part, told and " " or DOT) then told = false else lost = true end
			end
			at = cut and cut + #DOT or #says + 1
		end
		cell.name:SetText(ink)
		if lost then cell.whole, cell.wholeSays = who, says end
		NameEnds(cell, 2 * K.BUTTON + CELL.PAD)
	end
end

-- A row: a cell that is clicked, with Accept and Decline made on it the first time it shows an offer.
local function Choice(cell, glyph, color, click)
	local b = CreateFrame("Button", nil, cell)
	b:SetSize(K.BUTTON, K.BUTTON)
	b:SetFrameLevel(cell.over:GetFrameLevel() + 2)
	b.hot = b:CreateTexture(nil, "BACKGROUND")
	b.hot:SetAllPoints()
	b.hot:SetColorTexture(1, 1, 1, CELL.HOT * 1.5)
	b.hot:Hide()
	b.edge = b:CreateTexture(nil, "ARTWORK")
	b.edge:SetColorTexture(1, 1, 1, 1)
	b.edge:SetWidth(CELL.RULE)
	b.edge:SetPoint("TOPLEFT")
	b.edge:SetPoint("BOTTOMLEFT")
	UI.Tint(b.edge, Theme.skin.metal, CELL.LINE)
	if glyph then
		b.sign = b:CreateTexture(nil, "OVERLAY")
		b.sign:SetSize(K.MARK, K.MARK)
		b.sign:SetPoint("CENTER")
		Shy.Hover.Glyph(b.sign, glyph, K.MARK)
		UI.Tint(b.sign, color)
	else
		b.sign = UI.Words(b, UI.NameFont(UI.TYPE.title), color, { justify = "CENTER", wrap = false })
		b.sign:SetPoint("CENTER", 0, 1)
		b.sign:SetText(TIMES)
	end
	b:SetScript("OnEnter", function(self) self.hot:Show() end)
	b:SetScript("OnLeave", function(self) self.hot:Hide() end)
	b:SetScript("OnClick", function()
		local offer = cell.offer
		if offer and not offer.sample then click(offer) end
	end)
	return b
end

-- A row with something left out for room says it whole under the mouse. (Nothing cut: no hover.)
local function Hover(cell, on)
	cell:Hot(on)
	if not on then
		UI.TipHide(cell)
	elseif cell.whole then
		UI.Tip(cell, cell.whole, cell.wholeSays, { side = "TOP" })
	end
end

local function Cell(i)
	local cell = cells[i]
	if cell then return cell end
	cell = Shy.Top.Make.Cell(box, "Button")
	cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cell:SetScript("OnEnter", function(self) Hover(self, true) end)
	cell:SetScript("OnLeave", function(self) Hover(self, false) end)
	-- A press that moves drags the column (the head leads it); a click is the row's.
	HUD.Manage(box, cell, false)
	cell:SetScript("OnClick", function(self, button)
		if HUD.WasDragged(box) or HUD.IsUnlocked() then return end
		local kind, offer = self.kind, self.offer
		if offer and offer.sample then return end
		if button == "RightButton" then
			-- Both menus hang from the cell clicked, under a header that names it: who asks, or the run.
			if kind == "offer" then
				UI.ContextMenu(self, function(root)
					root:CreateTitle(offer.from)
					root:CreateButton("Accept", function() offer.accept(offer) end):SetPrimary()
					root:CreateButton("Decline", function() offer.decline(offer) end):SetDanger()
				end, { row = self })
			elseif run and run.menu then
				UI.ContextMenu(self, function(root)
					root:CreateTitle(run.name or "Your run")
					run.menu(root)
				end, { row = self })
			end
		elseif kind == "offer" then
			if offer.show then offer.show(offer) end
		elseif run and run.open then
			run.open(kind == "replies")
		end
	end)
	cell.accept = Choice(cell, "check", C.good, function(offer) offer.accept(offer) end)
	cell.decline = Choice(cell, nil, C.dim, function(offer) offer.decline(offer) end)
	cell.decline:SetPoint("TOPRIGHT")
	cell.accept:SetPoint("TOPRIGHT", cell.decline, "TOPLEFT")
	-- The gamepad: A is the row's click, X its menu (the right button), Y accepts an offer.
	UI.PadOwn(cell)
	HUD.MenuOn(cell, function() cell:Click("RightButton") end)
	UI.PadAction(cell, "A", { text = function()
		if cell.kind == "offer" then return cell.offer and cell.offer.show and "Show" or false end
		return run and run.open and "Open" or false
	end })
	UI.PadAction(cell, "Y", { text = function()
		return cell.kind == "offer" and cell.offer and not cell.offer.sample and "Accept" or nil
	end, run = function() cell.accept:Click() end })
	UI.PadAction(cell.accept, "A", { text = "Accept" })
	UI.PadAction(cell.decline, "A", { text = "Decline" })
	cells[i] = cell
	return cell
end

-- Dresses a cell as one row. Returns the width its words need.
local function Dress(cell, kind, what)
	cell.kind, cell.offer = kind, kind == "offer" and what or nil
	cell.accept:SetShown(kind == "offer")
	cell.decline:SetShown(kind == "offer")
	local need
	if kind == "run" then
		local full = what.full == true
		local color = full and C.good or Theme.Accent
		need = cell:Set({ file = Shy.MEDIA .. "GlyphPeople", color = color, name = what.name or "Your run",
			right = what.size and (what.count .. "/" .. what.size) or "", rightColor = full and C.good or C.head,
			fill = what.size and color or nil })
		if what.size and what.size > 0 then cell:Share(math.min(1, (what.count or 0) / what.size)) end
		-- (The marks or the words after the name, as wide as they ask: Seat stands them if there is room.)
		local marks, extra = Extra(cell)
		local more = 0
		if full then
			extra:SetText("Group is full")
			more = Wide(extra) or 0
		elseif type(what.need) == "table" then
			more = marks:Set(what.need)
		elseif type(what.need) == "string" then
			extra:SetText(what.need)
			more = Wide(extra) or 0
		end
		if need and more > 0 then need = need + more + CELL.GAP end
	elseif kind == "replies" then
		need = cell:Set({ sign = "talk", color = C.alert,
			name = what.unread == 1 and "1 reply waiting" or (what.unread .. " replies waiting"), nameColor = C.alert })
	else
		local color = what.color or C.text
		need = cell:Set({ file = Skin.GLYPH.pin, color = color,
			name = UI.Wrap(color, what.from or "") .. " " .. UI.Wrap(C.dim, "suggests") .. " " .. (what.says or ""),
			room = 2 * K.BUTTON - CELL.PAD, fill = color })
		cell:Share(1)
	end
	return math.min(K.MOST, need or K.MOST)
end

-- The rows stood in the tray, one right on the next, the tray's width; the box hugs them.
local function Lay()
	if not (box and tray) then return end
	local list = {}
	local r = run or (Sampled() and SAMPLE.run) or nil
	if r then
		if r.name or r.size then list[#list + 1] = { "run", r } end
		if (r.unread or 0) > 0 then list[#list + 1] = { "replies", r } end
	end
	if #offers > 0 then
		for _, offer in ipairs(offers) do list[#list + 1] = { "offer", offer } end
	elseif Sampled() then
		list[#list + 1] = { "offer", SAMPLE.offer }
	end
	local need = K.LEAST
	wipe(shown)
	for i, each in ipairs(list) do
		local cell = Cell(i)
		need = math.max(need, Dress(cell, each[1], each[2]))
		shown[i] = { kind = each[1], cell = cell, offer = cell.offer }
	end
	local n = #list
	local width, left, top = tray:Fit(need, n > 0 and n * ROW + (n - 1) * RULE or 0)
	local hung = Shy.Top.Hung(box)
	for i, cell in ipairs(cells) do
		if i <= n then
			Seat(cell, list[i][1], list[i][2], width)
			cell:SetWidth(width)
			cell:ClearAllPoints()
			cell:SetPoint("TOPLEFT", box, "TOPLEFT", left, -(top + (i - 1) * (ROW + RULE)))
			cell:Rule(hung or i > 1)
			cell:Show()
		else
			cell:Hide()
		end
	end
	if n ~= box.rows then
		box.rows = n
		HUD.Update(box)
		Shy.Top.Apply()
	end
end

-- An offer's light: the time left to answer drains from the right; a new one is lit as it comes.
local function Tick()
	local now = GetTime()
	local any = false
	for _, each in ipairs(shown) do
		local offer = each.offer
		if offer and offer.till and offer.at and offer.till > offer.at then
			any = true
			each.cell:Share(math.max(0, math.min(1, (offer.till - now) / (offer.till - offer.at))))
			local came = cameAt[offer.key]
			each.cell:Pulse(came and math.max(0, 1 - (now - came) / K.PULSE) or 0)
		end
	end
	if not any then box:SetScript("OnUpdate", nil) end
end

local function Changed()
	if not box then return end
	Lay()
	box:SetScript("OnUpdate", #offers > 0 and Tick or nil)
end

function P.Run(def)
	run = def
	Changed()
end

function P.Offers(list)
	local now, seen = GetTime(), {}
	offers = list or {}
	for _, offer in ipairs(offers) do
		seen[offer.key] = true
		cameAt[offer.key] = cameAt[offer.key] or now
	end
	for key in pairs(cameAt) do
		if not seen[key] then cameAt[key] = nil end
	end
	Changed()
end

function P.Setting(key, def)
	if not settings[key] then order[#order + 1] = key end
	settings[key] = def
	if box then
		HUD.Update(box)
		Shy.Top.Apply()   -- (in the column now)
	end
end

function P.Toggle(toggle)
	if box then box.toggle = toggle end
	P.toggle = toggle
end

function P.Rows()
	local list = {}
	for i, each in ipairs(shown) do list[i] = { kind = each.kind, cell = each.cell, offer = each.offer } end
	return list
end

function P.Box()
	return box
end

-- The piece as a picture, for a drawing of the screen: your run and a route suggested, in a tray by itself.
local function Sample(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:EnableMouse(false)
	local rows = {}
	for i, kind in ipairs({ "run", "offer" }) do
		local cell = Shy.Top.Make.Cell(f)
		cell.accept = Choice(cell, "check", C.good, function() end)
		cell.decline = Choice(cell, nil, C.dim, function() end)
		cell.decline:SetPoint("TOPRIGHT")
		cell.accept:SetPoint("TOPRIGHT", cell.decline, "TOPLEFT")
		Dress(cell, kind, SAMPLE[kind])
		rows[i] = cell
	end
	Shy.Top.Make.Still(f, 300, rows)
	for i, kind in ipairs({ "run", "offer" }) do Seat(rows[i], kind, SAMPLE[kind], rows[i]:GetWidth()) end
	return f
end

local function Build()
	if box then return end
	box = HUD.Create({
		id = "shy.party", title = "Group",
		width = K.LEAST, height = ROW,
		point = { "TOP", "TOP", 0, -150 }, group = "party",
		shown = function() return (box and box.rows or 0) > 0 end,
		-- A made-up run while the screen is arranged.
		sample = function() Changed() end,
		-- Only while an addon of ours says something here (ShyGroup, ShyWay).
		away = function() return next(settings) == nil end,
		-- In the drawer under the head, after the messages.
		top = { order = 34, sample = Sample, passing = true, wrap = true,
			empty = function() return (box.rows or 0) == 0 end },
		-- On a deck: the deck's width, and the deck is its housing.
		-- Never docked by hand, and nothing docks to it: it lives in the deck (at the top of the quests) or Shy.Top.
		nodock = true, seat = false,
		fit = function(_, width, own) tray:Fix(not own and width or nil) end,
		docked = function() Lay() end,
	})
	box.rows = 0
	box.toggle = P.toggle
	tray = Shy.Top.Tray(box, { least = K.LEAST, lay = Lay })
	-- The gamepad: View reaches it while it says something (a route offered to you), onto its first row.
	UI.PadPiece(box, { can = function() return (box.rows or 0) > 0 end, first = function()
		for _, cell in ipairs(cells) do
			if cell:IsVisible() and cell.kind then return cell end
		end
	end })
	-- Its layout panel: a switch row for each setting the addons gave it (while its `shown`, where it has one, says so).
	box.panel = function(panel, Put, group, width)
		for _, key in ipairs(order) do
			local s = settings[key]
			if not s.check then
				s.check = group:SwitchRow(panel, s.label, function() return s.get() == true end,
					function(on)
						s.set(on)
						HUD.Switched(box)
					end, { desc = s.hint, width = width, height = 20, size = UI.TYPE.body })
			end
			local shown = not s.shown or s.shown()
			s.check:SetShown(shown)
			if shown then Put(s.check, 20) end
		end
	end
	Shy:On("SHY_HUD_LAYOUT", Changed)
	Shy:On("SHY_THEME", function() if not Shy.WhenSeen(box, box, Changed) then Changed() end end)
	-- Keeps watch with the group while the screen is faded: a reply lights it.
	if Shy.Immersion and Shy.Immersion.Watch then Shy.Immersion.Watch("group", box) end
	Changed()
end

Shy:On("SHY_LOGIN", Build)
