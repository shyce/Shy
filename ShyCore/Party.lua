-- Shy.Party: the group rows at the top of the screen, under the notices. One row for your run, one for unread replies,
-- and one for each route a friend suggests, with Accept and Decline. Other addons supply what they show:
--
--   Shy.Party.Run({ name, count, size, need = { tank = 0, healer = 1, dps = 2 }, full = true, unread = 2,
--       open = function(replies) end,                -- left click; `replies` is true on the replies row
--       menu = function(root) end })                 -- right click
--       `need` is how many of each role are missing. Run(nil) removes both rows.
--   Shy.Party.Offers({ { key, from, color = { r, g, b }, says = "Goldshire  ·  4 min", at, till,
--       accept = fn, decline = fn, show = fn }, ... })   -- all the suggested routes, oldest first. at and till are
--                                                        -- GetTime values: when it came and when it expires.
--   Shy.Party.Setting(key, { label, get, set, hint, shown })   -- adds an on/off row to its Edit Mode panel. shown() is
--                                                        -- optional: false hides the row.
--   Shy.Party.Toggle(toggle)                             -- HUD.Create's `toggle`
--   Shy.Party.Rows()                                     -- { { kind = "run" | "replies" | "offer", cell, offer }, ... }
--   Shy.Party.Box()                                      -- nil before login
--
-- When a row is too narrow, the name and the count come first. Anything else shows in full or not at all. A name
-- that's still too long is cut at a word. The tooltip shows what was left out.
--
--   UI.RoleMarks(parent, size) -> marks   an icon and a count for each missing role
--     marks:Set(need) -> width            `need` as in Run; width is 0 if none are missing
--   UI.RoleWords(need)                    the same as text ("a tank, a healer and 2 DPS"), or nil

local Shy = Shy
local HUD, UI, Theme, Skin = Shy.HUD, Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors

local P = {}
Shy.Party = P

local CELL = Shy.Top.Make.CELL
local ROW, RULE = CELL.ROW, CELL.RULE
local K = {
	LEAST = 200,        -- narrowest row
	MOST = 360,         -- widest a row's text can make it
	BUTTON = CELL.ROW,  -- size of Accept and Decline
	MARK = 12,          -- size of their icons
	PULSE = 0.8,        -- seconds a new offer's light takes to fade
	ROLE = 12,          -- size of a role icon
	APART = 2,          -- gap between a role icon and its count
	ROLES = 6,          -- gap between two roles
	CUT = "...",        -- ends a shortened name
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
local cells = {}      -- every row frame made; the first ones are in use
local shown = {}      -- the rows showing: { kind, cell, offer }
local cameAt = {}     -- offer key -> when it first came, for its light

-- Whether to show the samples: Edit Mode, with nothing real to show.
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

-- Returns the text's full width, or nil if it's secret.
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
-- Fitting a row's text
---------------------------------------------------------------------------
-- Sets the text and returns its width (nil if secret).
local function Say(fs, text)
	fs:SetText(text)
	return Wide(fs)
end

-- Sets the text, dropping words from the end until it fits `room`. Returns true if it didn't fit whole. A single word
-- that's too long is left for the row's edge to cut.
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

-- Returns the two things a run's row can show after its name: role marks, or text ("Group is full").
local function Extra(cell)
	if not cell.marks then
		cell.marks = UI.RoleMarks(cell.over)
		cell.extra = UI.Words(cell.over, UI.TitleFont(CELL.NAME), C.dim, { wrap = false })
	end
	return cell.marks, cell.extra
end

-- Ends the name `from` units from the cell's right edge.
local function NameEnds(cell, from)
	cell.name:SetPoint("RIGHT", cell, "RIGHT", -from, CELL.NAME_Y or 0)
end

-- Fits a row's text into `width`. Leaves the tooltip's title and text in cell.whole and cell.wholeSays, nil if
-- everything fit. `kind` and `what` are as in Dress.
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
		-- An older ShyGroup sends `need` as text.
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
		-- The sender's name, then "suggests", then each part of `says` that fits. Measured without the color codes.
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

-- Makes a row's Accept or Decline button. No glyph draws a cross. click(offer) runs on a click.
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

local function Hover(cell, on)
	cell:Hot(on)
	if not on then
		UI.TipHide(cell)
	elseif cell.whole then
		UI.Tip(cell, cell.whole, cell.wholeSays, { side = "TOP" })
	end
end

-- Returns row frame i, making it if needed.
local function Cell(i)
	local cell = cells[i]
	if cell then return cell end
	cell = Shy.Top.Make.Cell(box, "Button")
	cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cell:SetScript("OnEnter", function(self) Hover(self, true) end)
	cell:SetScript("OnLeave", function(self) Hover(self, false) end)
	-- Dragging a row moves the whole stack.
	HUD.Manage(box, cell, false)
	cell:SetScript("OnClick", function(self, button)
		if HUD.WasDragged(box) or HUD.IsUnlocked() then return end
		local kind, offer = self.kind, self.offer
		if offer and offer.sample then return end
		if button == "RightButton" then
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
	-- Gamepad: A clicks the row, X opens its menu, Y accepts an offer.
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

-- Sets a row's contents and returns the width it needs, up to K.MOST. `kind` is "run", "replies" or "offer". `what` is
-- the table given to Run, or one offer.
local function Dress(cell, kind, what)
	cell.kind, cell.offer = kind, kind == "offer" and what or nil
	cell.accept:SetShown(kind == "offer")
	cell.decline:SetShown(kind == "offer")
	-- Rows are reused, and Tick only updates the light of an offer that runs out.
	if kind ~= "offer" or not what.till then cell:Pulse(0) end
	local need
	if kind == "run" then
		local full = what.full == true
		local color = full and C.good or Theme.Accent
		need = cell:Set({ file = Shy.MEDIA .. "GlyphPeople", color = color, name = what.name or "Your run",
			right = what.size and (what.count .. "/" .. what.size) or "", rightColor = full and C.good or C.head,
			fill = what.size and color or nil })
		if what.size and what.size > 0 then cell:Share(math.min(1, (what.count or 0) / what.size)) end
		-- Only measured here. Seat shows it if there's room.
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

-- Rebuilds the rows. The tray sizes the box to them.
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

-- OnUpdate while there are offers: shows the time left as a bar, and a light on a new one.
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
		Shy.Top.Apply()   -- the first setting is what puts it on screen (`away` below)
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

-- Returns a picture of the piece for a layout preview: a run and an offer.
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
		sample = function() Changed() end,
		-- Absent unless an addon uses it (ShyGroup, ShyWay).
		away = function() return next(settings) == nil end,
		top = { order = 34, sample = Sample, passing = true, wrap = true,
			empty = function() return (box.rows or 0) == 0 end },
		-- It only goes in Shy.Top or in a deck (the quest list), so it can't be docked and nothing docks to it. In a
		-- deck it takes the deck's width.
		nodock = true, seat = false,
		fit = function(_, width, own) tray:Fix(not own and width or nil) end,
		docked = function() Lay() end,
	})
	box.rows = 0
	box.toggle = P.toggle
	tray = Shy.Top.Tray(box, { least = K.LEAST, lay = Lay })
	-- Lets the gamepad's View button reach the first row.
	UI.PadPiece(box, { can = function() return (box.rows or 0) > 0 end, first = function()
		for _, cell in ipairs(cells) do
			if cell:IsVisible() and cell.kind then return cell end
		end
	end })
	-- Its Edit Mode panel: a row for each Shy.Party.Setting.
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
	-- News for "group" lights it up while the screen is faded out.
	if Shy.Immersion and Shy.Immersion.Watch then Shy.Immersion.Watch("group", box) end
	Changed()
end

Shy:On("SHY_LOGIN", Build)
