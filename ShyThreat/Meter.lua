-- The threat meter, built like the damage meter. The header holds the chooser (how the numbers read), the mob's
-- name and the cog. Rows match the damage meter's height and spacing (DamageMeter:GetBarHeight, GetBarSpacing).
--
-- It sizes from any corner or side (Shy.HUD's flowing grip). Its height sets how many rows show before the rest
-- scroll. Until you size it, Shy.HUD.Made gives it its home's width and T.db.rows rows. ShyDock places it.
--
-- A bar is how close that player is to pulling, full for the holder, in class color. The number is colored by
-- Theme.Threat: a share of the pull, or the holder's lead ("+28%"). It's red when the holder isn't a tank.
-- On a boss the numbers are secret. They go to the bar and text unread, and the header says "unsorted".
-- The header lights from the same margin the nameplates use (Shy.Threat).

local ADDON, ns = ...
local T, Rd = ns.T, ns.Read
local UI, Theme, HUD = Shy.UI, Shy.Theme, Shy.HUD
local C = UI.colors
local GLYPH = Shy.Skin.GLYPH

local M = {}
ns.Meter = M

local WIDTH = 240
local HEAD = UI.HEAD_STRIP
local TOP = HEAD + UI.LINE + 4      -- the first row's offset from the top
-- The damage meter's sizes (Measure). These defaults hold until it answers.
local ROW, GAP = DAMAGE_METER_DEFAULT_BAR_HEIGHT or 25, DAMAGE_METER_DEFAULT_BAR_SPACING or 4
local MIN_W = 180
local SCROLL = 2                    -- scroll marker width
local WELL = 0.35                   -- empty place alpha
local PAD, FOOT = 6, 7              -- side inset; space under the last row
local EDGE = 2                      -- width of your row's mark
local TIP = 2                       -- width of the bright end of a fill
local CONTROL = UI.HEAD.piece.line - UI.HEAD.piece.lip   -- header control height, as the damage meter's
local ROOM = UI.MENU_BUTTON.pad      -- a header button's padding, which reaches past the header's edges
local EVERY = 0.2                   -- seconds between looks
local TRY = 10                      -- seconds of the made-up fight
local WARN = 0.5                    -- a margin under this lights the header
local FADED = 0.55                  -- alpha of a lingering table
local LINGER = 8                    -- seconds the last table stays after a fight
local LEAST = 2                     -- fewest rows, planned or sized
local CLASSES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local CROP = 0.018
local PET_SHADE = 0.7               -- a pet's bar is its owner's class color, darker
local NONE = { 0.55, 0.57, 0.62 }   -- bar color when the class is unknown
local HINTS = { { "left", "Move" }, { "right", "Menu" } }
local SEP = "  \194\183  "
local UNSORTED = "unsorted"         -- header note while the numbers are secret
local LOOSE = "%d loose"            -- tank view: mobs on someone who isn't a tank

ns.cards = {}

local function Clamp(x)
	if x < 0 then return 0 elseif x > 1 then return 1 end
	return x
end

-- Nothing that may be secret is compared or truth-tested. Readable and Given check first.
local function Readable(v) return not issecretvalue(v) and v ~= nil end
local function Given(v) return issecretvalue(v) or v ~= nil end
local LEAD_STEPS = { [0] = 1, 0.66, 0.33, 0.1 }   -- lead steps as margins, as Shy.Threat reads them

-- Margin for the number's color: 1 held .. 0 lost (Shy.Threat's measure), or nil.
local function Margin(row)
	if row.astray then return 0 end   -- a non-tank holding it is trouble at any lead
	if row.holder then
		if row.lead then return Clamp((row.lead - 100) / 30) end
		if row.step and LEAD_STEPS[row.step] then return LEAD_STEPS[row.step] end
		if Readable(row.status) then return row.status == 3 and 1 or 0.4 end
		return nil
	end
	if Readable(row.scaled) then return Clamp((100 - row.scaled) / 40) end
	if Readable(row.status) then
		if row.status >= 2 then return 0 end
		return row.status == 1 and 0.15 or 1
	end
	return nil
end

local function ClassColor(class)
	if class == nil then return nil end
	local color = Shy.ClassColor(class)
	if issecretvalue(color) or not color then return nil end
	return color.r, color.g, color.b
end

local function NewRow(card)
	local row = CreateFrame("Frame", nil, card)
	row:SetHeight(ROW)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW, ROW)
	row.icon:SetPoint("LEFT")
	row.slot = Shy.Slot.New(row, { to = row.icon, icon = row.icon, size = ROW, flat = true, hover = false })

	local bar = CreateFrame("StatusBar", nil, row)
	bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 3, 0)
	bar:SetPoint("BOTTOMRIGHT")
	bar:SetMinMaxValues(0, 100)
	Shy.Skin.HatchBar(bar)
	row.bar = bar
	local well = bar:CreateTexture(nil, "BACKGROUND")
	well:SetAllPoints()
	UI.Paint(well, C.bg, 0.6)
	local fill = bar:GetStatusBarTexture()
	local lit = bar:CreateTexture(nil, "ARTWORK", nil, 3)
	lit:SetColorTexture(1, 1, 1, 0.16)
	lit:SetHeight(1)
	lit:SetPoint("TOPLEFT", fill, "TOPLEFT")
	lit:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
	local shade = bar:CreateTexture(nil, "ARTWORK", nil, 3)
	shade:SetColorTexture(0, 0, 0, 0.4)
	shade:SetHeight(1)
	shade:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
	shade:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
	local tip = bar:CreateTexture(nil, "ARTWORK", nil, 4)
	tip:SetColorTexture(1, 1, 1, 0.3)
	tip:SetWidth(TIP)
	tip:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
	tip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")

	row.mine = row:CreateTexture(nil, "OVERLAY")
	row.mine:SetWidth(EDGE)
	row.mine:SetPoint("TOPRIGHT", row, "TOPLEFT", -2, 0)
	row.mine:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", -2, 0)
	UI.Paint(row.mine, Theme.Accent)

	row.value = UI.Words(bar, UI.NameFont(UI.TYPE.body, "OUTLINE"), nil, { world = true })
	row.value:SetPoint("RIGHT", -4, 0)
	row.value:SetJustifyH("RIGHT")
	row.name = UI.Words(bar, UI.NameFont(UI.TYPE.body, "OUTLINE"), nil, { world = true })
	row.name:SetPoint("LEFT", 4, 0)
	row.name:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	return row
end

-- Any value may be secret, so it goes straight to its setter. The row caches what it last set, because a fight
-- repaints five times a second.
local function PaintRow(row, data)
	local class, pet = data.class, data.pet == true
	local plain = Readable(class) and class or false
	if row.saidClass ~= plain or row.saidPet ~= pet then
		row.saidClass, row.saidPet = plain, pet
		local at = plain and CLASS_ICON_TCOORDS[plain]
		if at then
			row.icon:SetTexture(CLASSES)
			row.icon:SetTexCoord(at[1] + CROP, at[2] - CROP, at[3] + CROP, at[4] - CROP)
			row.icon:SetDesaturated(pet)
			row.icon:SetAlpha(pet and 0.6 or 1)
			row.slot:Empty(false)
		else
			row.icon:SetTexture(nil)
			row.slot:Empty(true)
		end
		local r, g, b = ClassColor(plain or nil)
		if not r then r, g, b = NONE[1], NONE[2], NONE[3] end
		if pet then r, g, b = r * PET_SHADE, g * PET_SHADE, b * PET_SHADE end
		row.bar:SetStatusBarColor(r, g, b)
		UI.Ink(row.name, pet and C.dim or C.text)
	end
	local scaled = data.scaled
	if issecretvalue(scaled) then
		row.saidScaled = nil
		row.bar:SetValue(scaled)
	elseif (scaled or 0) ~= row.saidScaled then
		row.saidScaled = scaled or 0
		row.bar:SetValue(row.saidScaled)
	end
	local name = data.name
	if issecretvalue(name) then
		row.saidName = nil
		row.name:SetText(name)
	elseif (name or "") ~= row.saidName then
		row.saidName = name or ""
		row.name:SetText(row.saidName)
	end
	if data.holder and data.lead then
		if row.saidLead ~= data.lead then
			row.saidLead, row.saidValue = data.lead, nil
			row.value:SetFormattedText("%+.0f%%", data.lead - 100)
		end
	elseif issecretvalue(scaled) then
		row.saidLead, row.saidValue = nil, nil
		row.value:SetFormattedText("%.0f%%", scaled)
	elseif scaled ~= nil then
		if row.saidValue ~= scaled then
			row.saidLead, row.saidValue = nil, scaled
			row.value:SetFormattedText("%.0f%%", scaled)
		end
	elseif row.saidValue ~= false then
		row.saidLead, row.saidValue = nil, false
		row.value:SetText("")
	end
	local m = Margin(data) or false
	if row.saidMargin ~= m then
		row.saidMargin = m
		if m then
			row.value:SetTextColor(Theme.Threat(m))
		else
			UI.Ink(row.value, C.dim)
		end
	end
	local me = data.me == true
	if row.saidMe ~= me then
		row.saidMe = me
		row.mine:SetShown(me)
	end
end

-- Choices for how the numbers read. The nameplates share this choice (Shy.ThreatRole).
M.READS = {
	{ value = "auto", text = "By your role" },
	{ value = "tank", text = "The tank", tip = "Your row is your lead over the next player." },
	{ value = "dps", text = "Not the tank", tip = "Your row is how close you are to pulling." },
}
local function ReadRadios(root)
	for _, choice in ipairs(M.READS) do
		local radio = root:CreateRadio(choice.text, function() return Shy.ThreatRolePick() == choice.value end, function()
			Shy.Settings.Change("Core", "threat.role", choice.value)
			ns.Apply()
		end)
		-- Shy.RoleSays names your role now and why.
		radio:SetTooltip(choice.tip or Shy.RoleSays)
	end
end
local function ViewMenu(root)
	root:CreateTitle("Read the numbers as")
	ReadRadios(root)
end

-- Reads the damage meter's bar height and spacing (Edit Mode's sliders). Returns whether they changed.
local function Measure()
	local meter = rawget(_G, "DamageMeter")
	local h = meter and meter.GetBarHeight and meter:GetBarHeight()
	local s = meter and meter.GetBarSpacing and meter:GetBarSpacing()
	local row = (type(h) == "number" and not issecretvalue(h) and h >= 12) and math.floor(h + 0.5) or ROW
	local gap = (type(s) == "number" and not issecretvalue(s) and s >= 0) and math.floor(s + 0.5) or GAP
	local changed = row ~= ROW or gap ~= GAP
	ROW, GAP = row, gap
	return changed
end
M.Measure = Measure

-- Height(n) is the card's height with n rows. Fits(height) is the rows a card that tall shows.
-- (Where a look dresses a meter's header, UI.PieceDress "meter", the header is as tall as its dress says: Grown is
-- how much taller, and the rows start that much lower.)
local function Grown()
	local dress = UI.Dressed("meter")
	return dress and dress.head and math.max(0, dress.head.tall - HEAD - UI.LINE) or 0
end
local function Height(n) return TOP + Grown() + n * ROW + (n - 1) * GAP + FOOT end
local function Fits(height) return math.max(1, math.floor((height - TOP - Grown() - FOOT + GAP) / (ROW + GAP))) end
M.Height = Height

-- The card. `box` is the Shy.HUD box it fills. With one, it takes the mouse and the wheel.
function ns.CreateCard(parent, box)
	local card = CreateFrame("Frame", nil, parent)
	card.box = box
	card:SetSize(WIDTH, Height(T.db.rows))
	UI.Panel(card, { cap = true, title = HEAD, facets = false, hud = true, is = "meter" })

	-- The header is the core's (UI.PieceHead). The chooser's text is its title.
	card.view = UI.MenuButton(card, { font = UI.TitleFont(UI.TITLE_SIZE), height = CONTROL, inset = ROOM,
		write = ViewMenu, drag = box,
		tip = "How the numbers read. A tank's row is its lead over the next player. Anyone else's is how close they are to pulling." })
	card.view:SetLabel("Threat", C.text)
	card.cog = UI.MenuButton(card, { height = CONTROL, drag = box,
		write = function(root) if ns.Meter.CogMenu then ns.Meter.CogMenu(root) end end })
	card.cog:SetGlyph(GLYPH.gear)
	card.head = UI.PieceHead(card, { words = card.view.text, stand = false,
		lay = function() if card.Lay then card:Lay() end end })
	UI.ColumnDress(card, box)
	card.mob = UI.Text(card, "", UI.TYPE.note, true, C.dim)
	card.mob:SetJustifyH("RIGHT")
	card.mob:SetWordWrap(false)
	-- Separate from the mob's name, so a long name gets cut instead of the note.
	card.note = UI.Text(card, "", UI.TYPE.note, false, C.dim)
	card.note:SetJustifyH("RIGHT")
	card.note:SetWordWrap(false)

	card.light = card:CreateTexture(nil, "ARTWORK", nil, 1)
	card.light:SetColorTexture(1, 1, 1, 1)
	card.light:SetPoint("TOPLEFT", 2, -2)
	card.light:SetPoint("TOPRIGHT", -2, -2)
	card.light:SetHeight(HEAD - 2)
	card.light:SetAlpha(0)
	card.trouble = nil   -- the margin lighting the header, or nil

	card.quiet = UI.Text(card, "", UI.TYPE.body, true, C.dim)
	card.quiet:SetJustifyH("CENTER")
	card.quietLine = UI.Text(card, "", UI.TYPE.note, false, C.dim)
	card.quietLine:SetJustifyH("CENTER")
	card.quietLine:SetWordWrap(true)

	card.track = card:CreateTexture(nil, "ARTWORK")
	card.track:SetWidth(SCROLL)
	UI.Paint(card.track, C.bg, 0.5)
	card.thumb = card:CreateTexture(nil, "ARTWORK", nil, 1)
	card.thumb:SetWidth(SCROLL)
	UI.Paint(card.thumb, Theme.Accent)

	card.rows, card.wells = {}, {}
	card.places = Fits(card:GetHeight())
	card.offset = 0                        -- rows scrolled past

	function card:Lay()
		self.note:ClearAllPoints()
		self.head:Stand(self.view, "LEFT", "LEFT", -ROOM)
		self.head:Stand(self.cog, "RIGHT", "RIGHT", -ROOM)
		self.note:SetPoint("RIGHT", self.cog, "LEFT", -4, 0)
		-- UI.HeadDrop: under a thick frame the light reaches down with the text.
		local drop = UI.HeadDrop(self.shyLook)
		-- Keeps the light inside the look's frame (UI.LookInside), at least 2 in.
		local il, it, ir = UI.LookInside(self.shyLook)
		il, it, ir = math.max(2, il), math.max(2, it), math.max(2, ir)
		self.light:ClearAllPoints()
		self.light:SetPoint("TOPLEFT", il, -it)
		self.light:SetPoint("TOPRIGHT", -ir, -it)
		self.light:SetHeight(math.max(1, HEAD + Grown() - it + drop))
		self:LayMob()
	end
	function card:LayMob()
		self.mob:ClearAllPoints()
		if self.note:IsShown() then
			self.mob:SetPoint("RIGHT", self.note, "LEFT", 0, 0)
		else
			self.mob:SetPoint("RIGHT", self.cog, "LEFT", -4, 0)
		end
		self.mob:SetPoint("LEFT", self.view, "RIGHT", 6, 0)
	end

	-- T.db.rows, capped by the room in its slot (Shy.Console.MeterRows).
	function card:Most()
		local most = T.db.rows
		local room = self.box and Shy.Console.MeterRows()
		if room then most = math.max(LEAST, math.min(most, room)) end
		return most
	end

	-- The box's grip calls this as it flows.
	function card:Flow(width, height)
		if not self.box then self:SetSize(width, height) end
		self.places = Fits(height)
		self:Draw()
	end

	-- `name` may be secret, so `key` (Rd.Key) tells mobs apart. `note`: UNSORTED or "last fight".
	-- `faded`: lingering. `quiet`: { words, line } when there's nothing to show.
	-- `loose`: Shy.Aggro.Loose() in tank view, shown in the note's place.
	function card:Fill(rows, name, note, faded, quiet, key, loose)
		local f = self.filled
		if not f then
			f = {}
			self.filled = f
		elseif f[6] ~= key then
			self.offset = 0   -- another mob starts at the top
		end
		f[1], f[2], f[3], f[4], f[5], f[6], f[7] = rows, name, note, faded, quiet, key, loose
		self:Draw()
	end

	-- Unscrolled, your row takes the last place when it would be cut.
	function card:Draw()
		local f = self.filled
		if not f then return end
		local TOP = TOP + Grown()
		local rows, name, note, faded, quiet, loose = f[1], f[2], f[3], f[4], f[5], f[7]
		local places = self.places
		self.offset = math.max(0, math.min(self.offset, #rows - places))
		local cut = self.cut
		if not cut then
			cut = {}
			self.cut = cut
		end
		local shown
		if self.offset == 0 then
			shown = Rd.Shown(rows, places, cut)
		else
			shown = cut
			for i = 1, places do shown[i] = rows[self.offset + i] end
			for i = #shown, places + 1, -1 do shown[i] = nil end
		end
		local over = #rows > places
		local right = -(PAD + (over and SCROLL + 2 or 0))
		-- Laid out only when the place count, row size or scroll marker changes.
		local lay = self.laidPlaces ~= places or self.laidRight ~= right or self.laidRow ~= ROW or self.laidGap ~= GAP
		self.laidPlaces, self.laidRight, self.laidRow, self.laidGap = places, right, ROW, GAP
		for i = 1, places do
			local top = -(TOP + (i - 1) * (ROW + GAP))
			local data = shown[i]
			local row = self.rows[i]
			if data then
				if not row then
					row = NewRow(self)
					self.rows[i] = row
					row.laid = nil
				end
				if lay or not row.laid then
					row.laid = true
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", PAD + EDGE + 2, top)
					row:SetPoint("RIGHT", right, 0)
					row:SetHeight(ROW)
					row.icon:SetSize(ROW, ROW)
				end
				PaintRow(row, data)
				if not row.up then
					row.up = true
					row:Show()
				end
			elseif row and row.up then
				row.up = false
				row:Hide()
			end
			local well = self.wells[i]
			if not well then
				well = self:CreateTexture(nil, "BORDER", nil, 1)
				UI.Paint(well, C.bg, WELL)
				self.wells[i] = well
				well.laid = nil
			end
			if lay or not well.laid then
				well.laid = true
				well:ClearAllPoints()
				well:SetPoint("TOPLEFT", PAD + EDGE + 2, top)
				well:SetPoint("RIGHT", right, 0)
				well:SetHeight(ROW)
			end
			if well.empty ~= (data == nil) then
				well.empty = data == nil
				well:SetShown(well.empty)
			end
		end
		for i = places + 1, #self.rows do
			self.rows[i]:Hide()
			self.rows[i].up = false
		end
		for i = places + 1, #self.wells do
			self.wells[i]:Hide()
			self.wells[i].empty = nil
		end
		if self.over ~= over then
			self.over = over
			self.track:SetShown(over)
			self.thumb:SetShown(over)
		end
		if over then
			local tall = places * ROW + (places - 1) * GAP
			self.track:ClearAllPoints()
			self.track:SetPoint("TOPRIGHT", -PAD, -TOP)
			self.track:SetHeight(tall)
			local thumb = math.max(ROW / 2, tall * places / #rows)
			self.thumb:ClearAllPoints()
			self.thumb:SetPoint("TOPRIGHT", -PAD, -(TOP + (tall - thumb) * self.offset / (#rows - places)))
			self.thumb:SetHeight(thumb)
		end
		local q = #rows == 0 and quiet or nil
		if self.quietUp ~= (q ~= nil) then
			self.quietUp = q ~= nil
			self.quiet:SetShown(self.quietUp)
			self.quietLine:SetShown(self.quietUp)
		end
		if q then
			local mid = TOP + (places * (ROW + GAP) - GAP) / 2
			self.quiet:SetText(q[1])
			self.quietLine:SetText(q[2])
			self.quiet:ClearAllPoints()
			self.quiet:SetPoint("BOTTOM", self, "TOP", 0, -(mid - 1))
			self.quietLine:ClearAllPoints()
			self.quietLine:SetPoint("TOP", self, "TOP", 0, -(mid + 2))
			self.quietLine:SetWidth(math.max(60, self:GetWidth() - 2 * (PAD + 8)))
		end
		-- A secret name can't be compared with the last, so it's set every time.
		if issecretvalue(name) then
			self.saidMob = nil
			self.mob:SetText(name)
		elseif (name or "") ~= self.saidMob then
			self.saidMob = name or ""
			self.mob:SetText(self.saidMob)
		end
		-- Loose mobs matter more than the sort note, so they replace it.
		if loose and loose > 0 then
			if self.looseN ~= loose then self.looseN, self.looseText = loose, (LOOSE):format(loose) end
			note = self.looseText
		end
		self:InkNote()
		local named = Given(name)
		if note ~= self.saidNote or named ~= self.saidNamed then
			self.saidNote, self.saidNamed = note, named
			self.note:SetText(note and (named and SEP .. note or note) or "")
		end
		if self.noted ~= (note ~= nil) then
			self.noted = note ~= nil
			self.note:SetShown(self.noted)
			self:LayMob()
		end
		local alpha = faded and FADED or 1
		if self.alphaSet ~= alpha then
			self.alphaSet = alpha
			self:SetAlpha(alpha)
		end
	end

	function card:Scroll(delta)
		local f = self.filled
		if not f then return end
		local most = math.max(0, #f[1] - self.places)
		local offset = math.max(0, math.min(most, self.offset - delta))
		if offset == self.offset then return end
		self.offset = offset
		self:Draw()
	end

	-- Red on the lit header's red would vanish, so loose turns bright there.
	function card:InkNote()
		local f = self.filled
		local loose = f and f[7]
		local ink
		if not (loose and loose > 0) then
			ink = C.dim
		elseif self.trouble then
			ink = C.text
		else
			ink = Theme.THREAT.lost
		end
		if self.noteInk ~= ink then
			self.noteInk = ink
			UI.Ink(self.note, ink)
		end
	end

	-- Margin nil turns the light off. The gradient's two colors are made once and rewritten.
	local fromColor, toColor = CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 1)
	function card:Trouble(margin)
		if type(margin) ~= "number" or margin >= WARN or not T.db.warn then margin = nil end
		if self.told and margin == self.trouble then return end
		self.told, self.trouble = true, margin
		self:InkNote()
		if margin then
			-- A gradient takes its colors whole. It can't be tinted over.
			local r, g, b = Theme.Threat(margin)
			fromColor.r, fromColor.g, fromColor.b = r, g, b
			toColor.r, toColor.g, toColor.b = r, g, b
			self.light:SetGradient("VERTICAL", fromColor, toColor)
		end
		self:Breathe()
	end
	function card:Breathe()
		local m = self.trouble
		if not m then
			self.light:SetAlpha(0)
			return
		end
		local worry = 1 - m / WARN
		local breath = 0.5 + 0.5 * math.sin(GetTime() * math.pi * (1 + 2 * worry))
		self.light:SetAlpha((0.25 + 0.45 * worry) * (0.7 + 0.3 * breath))
	end

	if box then
		card:SetAllPoints(box)
		card:EnableMouse(true)
		card:EnableMouseWheel(true)
		card:SetScript("OnMouseWheel", function(self, delta) self:Scroll(delta) end)
		card:SetScript("OnEnter", function(self)
			local text
			if T:IsTank() then
				text = "The top row has aggro. Its number is the lead over the next player. At +30% nobody can pull it."
			else
				text = "Each bar is how close that player is to pulling it."
					.. " Melee pulls at 110% of the holder's threat, ranged at 130%."
			end
			-- Explains why rows can look out of order.
			local f = self.filled
			if f and f[7] and f[7] > 0 then
				text = text .. "\n\nLoose: mobs you're fighting that are on someone who isn't a tank."
			elseif f and f[3] == UNSORTED then
				text = text .. "\n\nThe game hides these numbers. Whoever has aggro comes first, then anyone close to pulling it, then the rest in group order."
			end
			UI.Tip(self, "Threat", text, { hints = HINTS })
		end)
		card:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	end

	ns.cards[card] = true
	card:Lay()
	card:Fill({}, nil, nil, false)
	return card
end

-- The title font can change with the theme. A hidden card waits until it shows.
local function Rewear(card)
	card:Lay()
	for _, row in ipairs(card.rows) do row.saidClass, row.saidMargin = nil, nil end
	-- (A header of another height leaves the rows another room.)
	card.places = Fits(card:GetHeight())
	if card.filled then card:Draw() end
	card.told, card.noteInk = false, nil
	card:Trouble(card.trouble)
	card:InkNote()
end
Shy:On("SHY_THEME", function() Shy.EachSeen(ns.cards, Rewear) end)

local box, card, driver
local live = false          -- the game has a table to show
local lastLive = 0
local kept                  -- the last table shown: { rows, name, sorted, key (Rd.Key) }
local gone = false          -- that table's mob died or you let go of it, so nothing lingers
local trying                -- the made-up fight's start time
local fitted                -- the width ShyDock gives it, or nil
local inFights              -- when it showed before it was kept up always: "combat" or "group"

local function On() return T.db.on == true end

local function Fighting() return UnitAffectingCombat("player") == true end

-- Lingers only while its mob is still readable (it reset, or you got away). A dead or dropped mob ends it (Look).
local function Lingering()
	return not live and kept ~= nil and not gone and GetTime() - lastLive < LINGER
end

local function Shown()
	if trying then return true end
	if not On() then return false end
	if live or Lingering() then return true end
	if T.db.when == "always" then return true end
	-- Not in solo fights (no group, no pet), where it would be empty.
	return T.db.when == "combat" and Fighting() and not ns.Read.Alone()
end

local function Sampling()
	return trying ~= nil or (HUD.Sampling(box) and not live)
end

local QUIET = {
	rest = { "All quiet", "Who has aggro shows here once a fight starts." },
	fight = { "No enemy targeted", "Target one to see who has it." },
}

local NOBODY = {}   -- one empty table, reused
local function Paint()
	if not card then return end
	if Sampling() then
		local rows, name = Rd.Sample()
		card:Fill(rows, name, nil, false, nil, "sample")
		card:Trouble(trying and 0.3 or nil)
	elseif live then
		card:Fill(Rd.rows, Rd.name, not Rd.sorted and UNSORTED or nil, false, nil, Rd.key, Shy.Aggro.Loose())
		card:Trouble(Rd.margin)
	elseif Lingering() then
		card:Fill(kept[1], kept[2], not kept[3] and UNSORTED or nil, true, nil, kept[4])
		card:Trouble(nil)
	elseif Fighting() then
		card:Fill(NOBODY, nil, nil, false, QUIET.fight)
		card:Trouble(nil)
	elseif kept then
		card:Fill(kept[1], kept[2], "last fight", false, nil, kept[4])
		card:Trouble(nil)
	else
		card:Fill(NOBODY, nil, nil, false, QUIET.rest)
		card:Trouble(nil)
	end
end

-- The driver runs only while the warning light breathes. Threat changes with no event, so during a fight or the
-- made-up fight a timer looks a few times a second. Events cover the rest.
local function Breathing()
	return card ~= nil and card.trouble ~= nil
end

local keptBox = {}   -- reused for `kept`
local lookedAt   -- GetTime() of the last look
local shownWas
local polling    -- a timer look is due
local EndLinger, Poll
local function Look(polled)
	lookedAt = GetTime()
	if trying and GetTime() - trying > TRY then trying = nil end
	local wasLive = live
	if not On() and not trying then
		live = false
	else
		live = Rd.Look() or false
		if live then
			lastLive, gone = GetTime(), false
			kept = keptBox
			kept[1], kept[2], kept[3], kept[4] = Rd.rows, Rd.name, Rd.sorted, Rd.key
		else
			-- The mob died, you dropped it, or you picked another, so the table goes at once.
			-- On "always" the last one stays.
			local mob = Rd.Mob()
			if not mob or (kept and Rd.Key(mob) ~= kept[4]) then gone = true end
			if kept and T.db.when ~= "always" and (gone or GetTime() - lastLive >= LINGER) then kept = nil end
		end
	end
	if wasLive and not live and Lingering() then C_Timer.After(LINGER - (GetTime() - lastLive) + 0.05, EndLinger) end
	Paint()
	-- Between events the box only needs telling when the meter comes or goes.
	local now = Shown()
	if box and (now ~= shownWas or not polled) then
		shownWas = now
		HUD.Update(box)
	end
	if driver then
		if Breathing() then driver:Wake() else driver:Rest() end
	end
	if (live or trying) and not polling then
		polling = true
		C_Timer.After(EVERY, Poll)
	end
end
M.Look = Look
EndLinger = function() if not live then Look() end end
Poll = Shy.Clocked("threat: the meter in a fight", function()
	polling = false
	if live or trying then Look(true) end
end)

function M.Try()
	trying = GetTime()
	Look()
end

-- For tests and the report.
function M.Awake() return (driver ~= nil and driver:Awake()) or (polling == true and (live or trying ~= nil)) end

-- Its home's width (ShyDock) or its own, at card:Most() rows. The box keeps it until you size it (Shy.HUD.Made).
function M.Planned()
	local rows = card and card:Most() or T.db.rows
	return fitted or WIDTH, Height(rows)
end
local function Plan()
	if not box then return end
	local w, h = M.Planned()
	HUD.Made(box, w, h)
end

-- The right-click menu's own row. The core adds the piece's other settings.
function M.Menu(root)
	local read = root:CreateButton("Read as")
	read:SetValue(function()
		local pick = Shy.ThreatRolePick()
		for _, choice in ipairs(M.READS) do
			if choice.value == pick then return choice.text end
		end
	end)
	ReadRadios(read)
end
function M.CogMenu(root)
	root:CreateTitle(box and box.title or "Threat meter")
	M.Menu(root)
	if not box then return end
	root:CreateDivider()
	HUD.PieceRows(root, box)
	HUD.ScreenTools(root)
end

function M.Start()
	Measure()
	box = HUD.Create({
		id = "shythreat",
		group = "screen",   -- always shown in Edit Mode
		comes = true,   -- shows and hides with fights: what is docked to it stays put
		title = "Threat meter",
		width = WIDTH,
		height = Height(T.db.rows),
		-- Without ShyDock, it sits where the damage meter usually is.
		point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -24, 260 },
		shown = Shown,
		sample = function() M.Look() end,
		grip = { flow = function(_, w, h) if card then card:Flow(w, h) end end, min = { MIN_W, Height(LEAST) } },
		-- ShyDock gives it the width of its slot.
		fit = function(_, width)
			fitted = width
			Plan()
		end,
	})
	card = ns.CreateCard(box, box)
	card:Flow(box:GetWidth(), box:GetHeight())
	HUD.Manage(box, card, M.Menu)
	-- Its controls on the layout editor's panel. Layout mode shows it whatever the setting.
	box.panel = function(panel, Put, group, width)
		local own = panel.threat
		if not own then
			own = {}
			-- Off, it goes back to what it was before: combat or group fights.
			own.out = group:SwitchRow(panel, "Show out of combat", function() return T.db.when == "always" end, function(on)
				if on and T.db.when ~= "always" then inFights = T.db.when end
				-- Through the list, so the panel's Show it row hears it.
				Shy.Settings.Change("Threat", "when", on and "always" or inFights or "combat")
			end, { desc = "Keeps the meter up between fights, with the last fight's table. Off, it shows in fights only.",
				width = width, height = 20, size = UI.TYPE.body })
			panel.threat = own
		end
		Put(own.out, 20)
	end

	driver = Shy.Driver(CreateFrame("Frame"), "threat: the light breathing", function()
		if not Breathing() then return false end
		card:Breathe()
		return true
	end)
	-- Looks again at once when a fight starts or ends, threat changes, a target changes or the group changes.
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
		"PLAYER_TARGET_CHANGED", "UNIT_TARGET", "UPDATE_MOUSEOVER_UNIT", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED",
		"EDIT_MODE_LAYOUTS_UPDATED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", Shy.Clocked("threat: a fight, a target or the group changes", function(_, event, unit)
		-- The damage meter's bars may have changed size in Edit Mode.
		if event == "EDIT_MODE_LAYOUTS_UPDATED" then return ns.Apply() end
		if not (On() or trying or HUD.Sampling(box)) then return end
		if event == "UPDATE_MOUSEOVER_UNIT" and not (T.db.hover and Fighting()) then return end
		-- A healer reads their target's target.
		if event == "UNIT_TARGET" and unit ~= "target" and unit ~= "pet" then return end
		-- The game fires a list change once per unit the mob is (target, nameplate, mouseover).
		-- Only the first in a frame is new. With no table up, every one looks.
		if (event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE") and lookedAt == GetTime() and live then return end
		Look()
	end))
	Shy:On("SHY_ROLE", Look)
	Shy:On("SHY_THREAT_ROLE", Look)
	Shy:On("SHY_AGGRO", Paint)   -- the header counts loose mobs
	table.insert(ns.appliers, function() Shy.Aggro.Want("ShyThreat", On()) end)
	local whenWas = T.db.when
	table.insert(ns.appliers, function()
		local when = T.db.when
		if when ~= "always" then inFights = when end
		-- A new pick shows at once: the last table doesn't linger.
		if when ~= whenWas and when ~= "always" then gone = true end
		whenWas = when
	end)
	table.insert(ns.appliers, function()
		Measure()
		Plan()
		if card then card:Flow(box:GetWidth(), box:GetHeight()) end
		Look()
	end)
	Plan()
	Look()
end

function M.Parts() return box, card end

-- The meter as a piece of a planned screen (ShyDock's Parts.lua). The height at n rows is head + n * row.
-- Returns nil while off. SHY_THREAT_PIECE fires when it changes, so the screen gets planned again.
function T:Piece()
	if not On() then return nil end
	local n = T.db.rows
	local head, row = TOP + Grown() - GAP + FOOT, ROW + GAP
	return { id = "shythreat", width = WIDTH, height = head + n * row, scale = box and box:GetScale() or 1,
		head = head, row = row, rows = n }
end

local said
table.insert(ns.appliers, function()
	local piece = T:Piece()
	local now = piece and piece.height or false
	if said ~= nil and said ~= now then Shy:Fire("SHY_THREAT_PIECE") end
	said = now
end)
