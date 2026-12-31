-- The threat meter, built like the damage meter. The header holds the chooser (how the numbers read), the mob's
-- name and the cog. Rows look like the damage meter's (UI.BAR_ROW), with its height, spacing and text size.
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
-- Turns the damage meter's bar height and spacing into a row's height and the gap under it, as that meter draws them.
local function RowSize(tall, spacing)
	local reach = UI.BarReach(spacing)
	return tall + reach, spacing - reach
end
-- The damage meter's sizes (Measure). These defaults hold until it answers.
local EDIT = { tall = DAMAGE_METER_DEFAULT_BAR_HEIGHT or 25, spacing = DAMAGE_METER_DEFAULT_BAR_SPACING or 4 }
local ROW, GAP = RowSize(EDIT.tall, EDIT.spacing)
local MIN_W = 180
local SCALE = 1                     -- the damage meter's text size in Edit Mode, as a factor (Measure)
local LINE = UI.BAR_ROW             -- a row's sizes, the same as the damage meter's
local PAD, SCROLL = LINE.side, LINE.scroll
local NUMBER = 45                  -- width of the widest number, "+999%", at the default text size
local MOST_LEAD = 999               -- a larger lead is written as this
local WELL = 0.35                   -- empty place alpha
local FOOT = 5                      -- space under the last row
local SURNAME = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR   -- between first and last name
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
local SEP = "  \194\183  "
local UNSORTED = "unsorted"         -- header note while the numbers are secret
local LOOSE = "%d loose"            -- tank view: mobs on someone who isn't a tank
local BESIDE = 6                    -- between the chooser and the mob's name
local COG_GAP = 4                   -- between the cog and the text left of it
local LEAST_NAME = 40               -- a mob's name with less room than this is hidden
local UNREAD_NAME = 100             -- the width a name counts as when its width is secret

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
	bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", LINE.icon, 0)
	bar:SetPoint("BOTTOMRIGHT")
	bar:SetMinMaxValues(0, 100)
	Shy.Skin.HatchBar(bar)
	row.bar = bar
	UI.BarGround(bar)
	row.shine = {}
	for i, part in ipairs(UI.BAR_SHINE) do row.shine[i] = part.Make(bar, bar:GetStatusBarTexture()) end
	row.mine = UI.BarMine(bar)
	row.mine:Hide()

	-- As wide for every number, so the room for the name stays the same through a fight.
	row.value = UI.Words(bar, UI.BarFont(LINE.text), nil, { world = true, wrap = false })
	row.value:SetPoint("RIGHT", -LINE.inset, 0)
	row.value:SetJustifyH("RIGHT")
	row.name, row.nameClip = UI.BarName(bar)
	row.nameClip:SetPoint("LEFT", LINE.inset, 0)
	row.nameClip:SetPoint("RIGHT", row.value, "LEFT", -LINE.between, 0)
	return row
end

-- What the look and Edit Mode decide about a row: its font, text size, shine and mark.
local function DressRow(row)
	for _, fs in ipairs({ row.name, row.value }) do
		UI.BarWords(fs)
		fs:SetTextScale(SCALE)
	end
	row.value:SetWidth(NUMBER * SCALE)
	row.nameClip:SetHeight(row.name:GetLineHeight())
	local shines = UI.BarShines()
	for _, part in ipairs(row.shine) do part:SetShown(shines) end
	row.mine:Look()
end

-- Writes a row's first and last name. Either can be secret, and secret text can't be joined or compared.
local function WriteName(row, name, surname)
	if issecretvalue(name) or issecretvalue(surname) then
		row.saidName = nil
		if Given(surname) then
			row.name:SetFormattedText("%s" .. SURNAME .. "%s", name, surname)
		else
			row.name:SetText(name)
		end
		return
	end
	name, surname = name or "", surname or ""
	if row.saidName == name and row.saidSurname == surname then return end
	row.saidName, row.saidSurname = name, surname
	row.name:SetText(surname ~= "" and name .. SURNAME .. surname or name)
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
	WriteName(row, data.name, data.surname)
	if data.holder and data.lead then
		if row.saidLead ~= data.lead then
			row.saidLead, row.saidValue = data.lead, nil
			row.value:SetFormattedText("%+.0f%%", math.min(MOST_LEAD, data.lead - 100))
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

-- Reads the damage meter's bar height, spacing and text size (Edit Mode's sliders). Returns whether they changed.
local function Measure()
	local meter = rawget(_G, "DamageMeter")
	local h = meter and meter.GetBarHeight and meter:GetBarHeight()
	local s = meter and meter.GetBarSpacing and meter:GetBarSpacing()
	local t = meter and meter.GetTextScale and meter:GetTextScale()
	if type(h) == "number" and not issecretvalue(h) and h >= 12 then EDIT.tall = math.floor(h + 0.5) end
	if type(s) == "number" and not issecretvalue(s) and s >= 0 then EDIT.spacing = math.floor(s + 0.5) end
	local row, gap = RowSize(EDIT.tall, EDIT.spacing)
	local scale = (type(t) == "number" and not issecretvalue(t) and t > 0) and t or SCALE
	local changed = row ~= ROW or gap ~= GAP or scale ~= SCALE
	if scale ~= SCALE then
		SCALE = scale
		for card in pairs(ns.cards) do
			for _, line in ipairs(card.rows) do DressRow(line) end
		end
	end
	ROW, GAP = row, gap
	return changed
end
M.Measure = Measure

-- Height(n) is the card's height with n rows. Fits(height) is the rows a card that tall shows.
-- A look can make the header taller (UI.Dressed "meter"). Grown() is by how much, and the rows start that much lower.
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
	-- On one line, so the game ends a name that doesn't fit in "...". It can do that with a secret name too.
	card.mob = UI.Text(card, "", UI.TYPE.note, true, C.dim)
	card.mob:SetJustifyH("RIGHT")
	card.mob:SetWordWrap(false)
	-- Separate from the mob's name, because a secret name can't be measured together with it (FitHead).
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

	card.track = card:CreateTexture(nil, "ARTWORK")
	card.track:SetWidth(SCROLL)
	UI.Paint(card.track, C.bg, 0.5)
	card.thumb = card:CreateTexture(nil, "ARTWORK", nil, 1)
	card.thumb:SetWidth(SCROLL)
	UI.Paint(card.thumb, Theme.Accent)

	card.rows, card.wells = {}, {}
	card.places = Fits(card:GetHeight())
	card.offset = 0                        -- rows scrolled past
	card.wide = card:GetWidth()            -- the card's width, as Flow last got it

	function card:Lay()
		self.note:ClearAllPoints()
		self.head:Stand(self.view, "LEFT", "LEFT", -ROOM)
		self.head:Stand(self.cog, "RIGHT", "RIGHT", -ROOM)
		self.note:SetPoint("RIGHT", self.cog, "LEFT", -COG_GAP, 0)
		-- UI.HeadDrop: under a thick frame the light reaches down with the text.
		local drop = UI.HeadDrop(self.shyLook)
		-- Keeps the light inside the look's frame (UI.LookInside), at least 2 in.
		local il, it, ir = UI.LookInside(self.shyLook)
		il, it, ir = math.max(2, il), math.max(2, it), math.max(2, ir)
		self.light:ClearAllPoints()
		self.light:SetPoint("TOPLEFT", il, -it)
		self.light:SetPoint("TOPRIGHT", -ir, -it)
		self.light:SetHeight(math.max(1, HEAD + Grown() - it + drop))
		self.fitted = nil   -- the fonts may have changed, so the widths have too
		self:FitHead()
	end

	-- The width between the chooser and the cog.
	function card:HeadRoom()
		return self.wide - (self.head:Left() - ROOM) - self.view:GetWidth() - BESIDE
			- COG_GAP - self.cog:GetWidth() - (self.head:Right() - ROOM)
	end

	-- Fits the mob's name and the note between the chooser and the cog. When both don't fit, UNSORTED is hidden first, then the
	-- name is shortened at its end. Other notes stay, and the name gets the rest or is hidden. Runs in every Draw, so it reads
	-- no widget unless something changed. Lay clears self.fitted when the fonts or the look did.
	function card:FitHead()
		local f = self.filled
		if not f then return end
		local name, note, wide = f[2], self.noteText, self.wide
		local named, hidden = Given(name), issecretvalue(name)
		-- self.mob already has the name's text (Draw).
		local said = not hidden and name or nil
		if self.fitted and self.fitWide == wide and self.fitNote == note and self.fitHidden == hidden and self.fitName == said then return end
		self.fitted, self.fitWide, self.fitNote, self.fitHidden, self.fitName = true, wide, note, hidden, said

		local room = self:HeadRoom()
		local taken = 0   -- the note's width
		if note then
			self.note:SetText(named and SEP .. note or note)
			taken = self.note:GetUnboundedStringWidth()
			if named then
				if note ~= UNSORTED then
					named = room - taken >= LEAST_NAME
					if not named then
						self.note:SetText(note)
						taken = self.note:GetUnboundedStringWidth()
					end
				else
					local need = not hidden and self.mob:GetUnboundedStringWidth() or UNREAD_NAME
					if issecretvalue(need) then need = UNREAD_NAME end
					if taken + need > room then note = nil end
				end
			end
		end
		self.note:SetShown(note ~= nil)
		-- 0 is the width of the text. A note alone that doesn't fit is shortened at its end.
		self.note:SetWidth(note and taken > room and math.max(1, room) or 0)
		self.mob:SetShown(named)
		self.mob:ClearAllPoints()
		self.mob:SetPoint("LEFT", self.view, "RIGHT", BESIDE, 0)
		if note then
			self.mob:SetPoint("RIGHT", self.note, "LEFT", 0, 0)
		else
			self.mob:SetPoint("RIGHT", self.cog, "LEFT", -COG_GAP, 0)
		end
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
		self.wide = width
		self:Draw()
	end

	-- `name` may be secret, so `key` (Rd.Key) tells mobs apart. `note`: UNSORTED or "last fight".
	-- `faded`: lingering. `loose`: Shy.Aggro.Loose() in tank view, shown in the note's place.
	function card:Fill(rows, name, note, faded, key, loose)
		local f = self.filled
		if not f then
			f = {}
			self.filled = f
		elseif f[5] ~= key then
			self.offset = 0   -- another mob starts at the top
		end
		f[1], f[2], f[3], f[4], f[5], f[6] = rows, name, note, faded, key, loose
		self:Draw()
	end

	-- Unscrolled, your row takes the last place when it would be cut.
	function card:Draw()
		local f = self.filled
		if not f then return end
		local TOP = TOP + Grown()
		local rows, name, note, faded, loose = f[1], f[2], f[3], f[4], f[6]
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
					DressRow(row)
					self.rows[i] = row
					row.laid = nil
				end
				if lay or not row.laid then
					row.laid = true
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", PAD, top)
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
				well:SetPoint("TOPLEFT", PAD, top)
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
		self.noteText = note
		self:FitHead()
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
		local loose = f and f[6]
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
			if f and f[6] and f[6] > 0 then
				text = text .. "\n\nLoose: mobs you're fighting that are on someone who isn't a tank."
			elseif f and f[3] == UNSORTED then
				text = text .. "\n\nThe game hides these numbers. Whoever has aggro comes first, then anyone close to pulling it, then the rest in group order."
			end
			UI.Tip(self, "Threat", text)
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
	for _, row in ipairs(card.rows) do
		row.saidClass, row.saidMargin = nil, nil
		DressRow(row)
	end
	-- The new look's header may be taller or shorter, which changes how many rows fit.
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

local NOBODY = {}   -- one empty table, reused
local function Paint()
	if not card then return end
	if Sampling() then
		local rows, name = Rd.Sample()
		card:Fill(rows, name, nil, false, "sample")
		card:Trouble(trying and 0.3 or nil)
	elseif live then
		card:Fill(Rd.rows, Rd.name, not Rd.sorted and UNSORTED or nil, false, Rd.key, Shy.Aggro.Loose())
		card:Trouble(Rd.margin)
	elseif Lingering() then
		card:Fill(kept[1], kept[2], not kept[3] and UNSORTED or nil, true, kept[4])
		card:Trouble(nil)
	elseif kept and not Fighting() then
		card:Fill(kept[1], kept[2], "last fight", false, kept[4])
		card:Trouble(nil)
	else
		card:Fill(NOBODY, nil, nil, false)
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

-- The width from ShyDock or WIDTH, and the height at card:Most() rows. The box keeps both until you size it (Shy.HUD.Made).
function M.Planned()
	local rows = card and card:Most() or T.db.rows
	return fitted or WIDTH, Height(rows)
end
local planned   -- the height Plan last gave it
-- The smallest its grip lets it be: { width, height }. The grip keeps this table, and the height follows the row size.
local smallest = { MIN_W, Height(LEAST) }
local function Plan()
	if not box then return end
	local w, h = M.Planned()
	planned, smallest[2] = h, Height(LEAST)
	HUD.Made(box, w, h)
end

-- ShyDock calls this once it has placed the meter: the room for its rows (card:Most) can change while its width doesn't.
function T:Room()
	if not box then return end
	local _, h = M.Planned()
	if h ~= planned then Plan() end
end

-- Adds "Read as" to the right-click menu. ShyCore adds the piece's other settings.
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

-- Returns the height of the meter's piece (T:Piece), or false while off.
local function PieceHeight()
	local piece = T:Piece()
	return piece and piece.height or false
end
local lastPiece   -- PieceHeight as of the last check, nil before login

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
		grip = { flow = function(_, w, h) if card then card:Flow(w, h) end end, min = smallest },
		-- ShyDock gives it the width of its slot.
		fit = function(_, width)
			fitted = width
			Plan()
		end,
	})
	card = ns.CreateCard(box, box)
	card:Flow(box:GetWidth(), box:GetHeight())
	HUD.Manage(box, card, M.Menu)
	-- Its row on the Edit Mode panel. Edit Mode shows the meter whatever the setting is.
	box.panel = function(panel, Put, group, width)
		local own = panel.threat
		if not own then
			own = {}
			-- Off, it goes back to what it was before: combat or group fights.
			own.out = group:SwitchRow(panel, "Show out of combat", function() return T.db.when == "always" end, function(on)
				if on and T.db.when ~= "always" then inFights = T.db.when end
				-- Through the list, so the panel's Show it row hears it.
				Shy.Settings.Change("Threat", "when", on and "always" or inFights or "combat")
			end, { desc = "Keeps the meter up between fights, showing the last fight. With this off, you only see it in fights.",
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
	-- The appliers only run on a change, so the starting state is set here.
	Shy.Aggro.Want("ShyThreat", On())
	lastPiece = PieceHeight()
end

function M.Parts() return box, card end

-- The meter as a piece of a planned screen (ShyDock's Parts.lua). The height at n rows is head + n * row.
-- Returns nil while off. SHY_THREAT_PIECE fires when it changes, so the screen gets planned again.
-- tall, gap: the damage meter's bar height and spacing in a layout you're about to use. nil: the ones it has now.
function T:Piece(tall, gap)
	if not On() then return nil end
	local n = T.db.rows
	tall, gap = RowSize(tall or EDIT.tall, gap or EDIT.spacing)
	local head, row = TOP + Grown() - gap + FOOT, tall + gap
	return { id = "shythreat", width = WIDTH, height = head + n * row, scale = box and box:GetScale() or 1,
		head = head, row = row, rows = n }
end

table.insert(ns.appliers, function()
	local now = PieceHeight()
	if lastPiece ~= nil and lastPiece ~= now then Shy:Fire("SHY_THREAT_PIECE") end
	lastPiece = now
end)
