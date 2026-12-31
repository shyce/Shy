-- Cure buttons: one tile for you and each party member. A tile lights up when that person has something you can cure,
-- and a click on it casts the cure. It is a separate piece, so clicks on your unit frames stay as they are.
--
--   one cure     it lights the whole tile, and either button casts it
--   two cures    the left half is the left button's cure, the right half the right button's
--   middle       targets that person
--
-- A tile is a secure button: its person and spells are fixed out of combat, and the game shows and hides it. What
-- lights up is a slot of the game's aura container, so it works in combat, where addons can't read auras. The game
-- decides what matches, so nobody can sort the tiles or skip clean ones. Each stays in its place.

local ADDON, ns = ...
local T, K, B = ns.T, ns.Kit, ns.GroupBuffs
local UI, Skin, Slot, HUD = Shy.UI, Shy.Skin, Shy.Slot, Shy.HUD

local C = {}
ns.Cure = C

local ID = "shybuffs-cure"
local SOLID = "Interface\\Buttons\\WHITE8X8"
local SIZE, GAP = 32, 4
local EDGE = 2             -- the colored edge of a lit half
local BADGE = { whole = 14, half = 12 }   -- the icon of the debuff's type
local BAND = 2             -- the class color along the bottom
local NAME, NAME_LEAST = 9, 7   -- a name's font size, and the smallest a long one gets
local FAR = 0.4            -- alpha of a tile whose person is out of range
local QUIET = 0.75         -- alpha of a name
local TICK = 0.25          -- seconds between range checks
local LEVEL = { lit = 2, words = 12 }   -- over the tile's level
local HALO = 2             -- how far a lit half glows past its edge
local PULSE = { alpha = 0.85, time = 0.45 }
local DRY = { 0.10, 0.22, 0.55, 0.6 }   -- over a cure you lack the mana for

-- What each class can cure, in click order. In a list the first spell you know is used. While you know one cure, both
-- buttons cast it, so the click you're used to still works once you learn the second.
local CURES = {
	MAGE = { { { 475, "Curse" } } },
	PALADIN = { { { 4987, "Magic", "Poison", "Disease" }, { 1152, "Poison", "Disease" } } },
	PRIEST = { { { 527, "Magic" } }, { { 552, "Disease" }, { 528, "Disease" } } },
	DRUID = { { { 2893, "Poison" }, { 8946, "Poison" } }, { { 2782, "Curse" } } },
	SHAMAN = { { { 526, "Poison" } }, { { 2870, "Disease" } } },
}
local CLICKS = { "Left-click", "Right-click" }

local UNITS = { "player", "party1", "party2", "party3", "party4" }
local RULE = { [0] = "[group:raid] hide; [group:party] show; hide", sample = "[nocombat] show; " }
for i = 1, 4 do RULE[i] = ("[group:raid] hide; [@party%d,exists] show; hide"):format(i) end

-- The people Edit Mode shows in empty seats. lit: which cure they need, far: out of range.
local SAMPLES = { [0] = { name = "You" }, { name = "Borin", class = "WARRIOR" }, { name = "Clara", class = "PRIEST", lit = 1 },
	{ name = "Dara", class = "ROGUE", lit = 2 }, { name = "Elwenna", class = "HUNTER", far = true } }

local box, watch
local tiles = {}
local known = {}           -- the cures in use: { id, spell, kinds = { Magic = true }, words }
local plan = ""            -- `known` as a key

local function Class()
	return UnitClassBase("player")
end

-- Whether your class has cures at all.
function C.Any()
	return CURES[Class()] ~= nil
end

-- Reads which cures you know. With `all`, the best of each, known or not, for examples.
local function Learn(all)
	wipe(known)
	for _, choices in ipairs(CURES[Class()] or {}) do
		for _, cure in ipairs(choices) do
			local spell = (all or B.Knows(cure[1])) and B.Name(cure[1])
			if spell then
				local kinds, words = {}, {}
				for i = 2, #cure do kinds[cure[i]], words[#words + 1] = true, cure[i]:lower() end
				known[#known + 1] = { id = cure[1], spell = spell, kinds = kinds, words = words }
				break
			end
		end
	end
	local ids = {}
	for i, cure in ipairs(known) do ids[i] = cure.id end
	plan = table.concat(ids, " ")
end

local function Sampling()
	return box ~= nil and HUD.Sampling(box) == true
end

local function Wanted()
	return T.db.cure == true and (#known > 0 or Sampling())
end

local function Grouped()
	return IsInGroup() and not IsInRaid()
end

-- Anchors a region to one side of a tile: half 1 is the left, 2 the right, nil the whole tile.
local function Side(region, tile, half, inset)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", tile, half == 2 and "TOP" or "TOPLEFT", inset, -inset)
	region:SetPoint("BOTTOMRIGHT", tile, half == 1 and "BOTTOM" or "BOTTOMRIGHT", -inset, inset)
end

-- What lights up, on a button of the game's (or a stand-in): the debuff's icon in an edge of its type's color, with the
-- type's icon on it, so the type doesn't rely on color alone. It flashes once as it appears.
local function Light(b, tile, half)
	b:SetSize(1, 1)   -- everything is anchored to the tile, so the button itself never takes a click meant for it
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", tile, "TOPLEFT")
	pcall(b.EnableMouse, b, false)
	local art = CreateFrame("Frame", nil, b)
	Shy.Scriptless(art)
	Side(art, tile, half, 0)
	art:SetFrameLevel(tile:GetFrameLevel() + LEVEL.lit)
	local glow = art:CreateTexture(nil, "BACKGROUND", nil, -8)
	Side(glow, tile, half, -HALO)
	glow:SetTexture(Skin.GLOW)
	glow:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
	glow:SetBlendMode("ADD")
	K.Kind(b, glow)
	local edge = art:CreateTexture(nil, "BORDER")
	edge:SetAllPoints()
	edge:SetTexture(SOLID)
	K.Kind(b, edge)
	local icon = art:CreateTexture(nil, "ARTWORK")
	Side(icon, tile, half, EDGE)
	-- A half shows the middle of the icon, not the whole of it squeezed.
	local l, r, t, d = unpack(UI.ICON_TRIM)
	local wide = half and (r - l) * (SIZE / 2 - 2 * EDGE) / (SIZE - 2 * EDGE) or r - l
	local mid = (l + r) / 2
	icon:SetTexCoord(mid - wide / 2, mid + wide / 2, t, d)
	b:SetIcon(icon)
	local badge = art:CreateTexture(nil, "OVERLAY", nil, 2)
	local size = half and BADGE.half or BADGE.whole
	badge:SetSize(size, size)
	badge:SetPoint("TOP", icon, "TOP")
	b:AddDispelTypeTexture(badge, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.Icon })
	local flash = art:CreateTexture(nil, "OVERLAY", nil, 6)
	Side(flash, tile, half, EDGE)
	flash:SetColorTexture(1, 1, 1)
	flash:SetAlpha(0)
	local pulse = flash:CreateAnimationGroup()
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(PULSE.alpha)
	fade:SetToAlpha(0)
	fade:SetDuration(PULSE.time)
	fade:SetSmoothing("OUT")
	b:AddAuraShownAnimation(pulse)
end

-- A lone cure has the whole tile.
local function Half(i)
	return #known > 1 and i or nil
end

-- The game's slots for the cures you know now. A container's slots can't be changed, so there is one container per set
-- of cures, kept for reuse. A character has a few at most.
local function Slots(tile)
	local c = tile.sets[plan]
	if not c then
		c = K.Container(tile, { point = "TOPLEFT", across = "Right", up = "Down" })
		c:SetPoint("TOPLEFT", tile, "TOPLEFT")
		c:SetSize(1, 1)
		for i, cure in ipairs(known) do
			local half = Half(i)
			K.AddSlot(c, "cure" .. i, "HARMFUL", function(b) Light(b, tile, half) end, { includeDispelTypes = cure.kinds })
		end
		tile.sets[plan] = c
	end
	return c
end

-- Sets the font size of a tile's name. Setting the font object resets the color, which Who sets after this.
local function NameSize(fs, size)
	if fs.points == size then return end
	fs.points = size
	fs:SetFontObject(UI.NameFont(size, "OUTLINE"))
end

-- The width can stay secret after a secret name was in the string. It then counts as too wide.
local function Fits(fs)
	local wide = fs:GetUnboundedStringWidth()
	return not issecretvalue(wide) and wide <= SIZE - 1
end

-- Writes a name whole, in a smaller font if it's long. One too wide at NAME_LEAST is cut to the letters that fit. A
-- secret name can't be measured: the game cuts it at the tile's width.
local function Named(tile, name)
	local fs = tile.name
	if issecretvalue(name) then
		NameSize(fs, NAME)
		fs:SetText(name)
		return
	end
	name = name or ""
	fs:SetText(name)
	for size = NAME, NAME_LEAST, -1 do
		NameSize(fs, size)
		if Fits(fs) then return end
	end
	for n = UI.Letters(name) - 1, 1, -1 do
		fs:SetText(UI.Cut(name, 1, n))
		if Fits(fs) then return end
	end
end

local function Who(tile)
	local sample = tile.sampled and SAMPLES[tile.index]
	local name, class
	if sample then
		name, class = sample.name, sample.class or Class()
	else
		name = UnitName(tile.unit)
		class = select(2, UnitClass(tile.unit))
	end
	tile.known = not issecretvalue(name) and name or nil
	Named(tile, name)
	local color = Shy.ClassColor(class)
	local r, g, b = 0.6, 0.6, 0.6
	if color then r, g, b = color:GetRGB() end
	tile.band:SetVertexColor(r, g, b)
	tile.name:SetTextColor(r, g, b, QUIET)
end

local function TipOf(tile)
	local lines = {}
	for i, cure in ipairs(known) do
		local on = #known == 1 and "Click" or CLICKS[i]
		lines[i] = ("%s: %s, for %s."):format(on, cure.spell, table.concat(cure.words, ", "):gsub(", (%a+)$", " and %1"))
	end
	lines[#lines + 1] = "Middle-click: target them."
	if tile.far then lines[#lines + 1] = "Out of range." end
	return tile.unit == "player" and "You" or tile.known or "Party member", table.concat(lines, "\n")
end
C.TipOf = TipOf   -- for tests

local function Make(index)
	local unit = UNITS[index + 1]
	local tile = CreateFrame("Button", "ShyBuffsCure" .. index, box, "SecureActionButtonTemplate")
	tile.index, tile.unit, tile.sets = index, unit, {}
	tile:SetSize(SIZE, SIZE)
	-- On the press, not the release: a cure can't wait.
	tile:RegisterForClicks("LeftButtonDown", "RightButtonDown", "MiddleButtonDown")
	tile:SetAttribute("useOnKeyDown", true)
	tile:SetAttribute("unit", unit)
	tile:SetAttribute("*type3", "target")
	Slot.New(tile, { size = SIZE })
	local words = CreateFrame("Frame", nil, tile)
	words:SetAllPoints()
	words:SetFrameLevel(tile:GetFrameLevel() + LEVEL.words)
	tile.dry = {}
	for i = 1, 2 do
		local dry = words:CreateTexture(nil, "BACKGROUND", nil, i)
		dry:SetColorTexture(DRY[1], DRY[2], DRY[3])
		dry:SetAlpha(0)
		tile.dry[i] = dry
	end
	local shade = words:CreateTexture(nil, "BORDER")
	shade:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", EDGE, EDGE)
	shade:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -EDGE, EDGE)
	shade:SetHeight(SIZE * 0.45)
	shade:SetColorTexture(1, 1, 1)
	Shy.Gradient(shade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	tile.band = words:CreateTexture(nil, "ARTWORK")
	tile.band:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", EDGE, EDGE)
	tile.band:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -EDGE, EDGE)
	tile.band:SetHeight(BAND)
	tile.band:SetTexture(SOLID)
	tile.name = UI.Words(words, UI.NameFont(NAME, "OUTLINE"), UI.colors.worldInk, { world = true, justify = "CENTER", wrap = false })
	tile.name:SetPoint("BOTTOM", tile.band, "TOP", 0, 0)
	tile.name:SetWidth(SIZE)
	Shy.Hover.Attach(tile, function(self) return (TipOf(self)) end, function(self) return (select(2, TipOf(self))) end)
	tile:Hide()
	tiles[index] = tile
	return tile
end

-- `sampled`: Edit Mode shows an example in this seat.
local function Example(tile)
	local lit = tile.sampled and #known > 0 and SAMPLES[tile.index].lit or nil
	lit = lit and math.min(lit, #known)
	local key = lit and plan .. "/" .. lit or nil
	local up = tile.example
	if (up and up.key) == key then return end
	if up then
		up:Hide()
		tile.example = nil
	end
	if not lit then return end
	tile.examples = tile.examples or {}
	local b = tile.examples[key]
	if not b then
		b = ns.Grid.Button(tile)
		b.key = key
		Light(b, tile, Half(lit))
		tile.examples[key] = b
	end
	local kind = known[lit].words[1]:gsub("^%l", string.upper)
	local picture = ns.Grid.HarmIcon()
	ns.Grid.Tell(b, picture or nil, nil, nil, kind)
	if not picture then AuraUtil.SetAuraDispelTypeIcon(b.icon, kind) end
	for _, entry in ipairs(b.kinds) do
		if entry[2].style == Enum.CustomAuraButtonDispelTypeTextureStyle.Icon then AuraUtil.SetAuraDispelTypeIcon(entry[1], kind) end
	end
	b:Show()
	tile.example = b
end

-- Range and mana can both be secret. Then the game picks the alpha.
local function Fade(region, value, yes, no)
	if issecretvalue(value) then region:SetAlphaFromBoolean(value, yes, no) else region:SetAlpha(value and yes or no) end
end

local function Reach()
	local first = known[1]
	if not first then return end
	for i = 0, 4 do
		local tile = tiles[i]
		if tile.sampled then
			tile.far = SAMPLES[i].far == true
			tile:SetAlpha(tile.far and FAR or 1)
		elseif UnitExists(tile.unit) then
			local near = i == 0 or C_Spell.IsSpellInRange(first.spell, tile.unit) or false
			tile.far = not issecretvalue(near) and not near
			Fade(tile, near, 1, FAR)
		end
	end
end

local function Mana()
	for i, cure in ipairs(known) do
		local _, dry = C_Spell.IsSpellUsable(cure.spell)
		for n = 0, 4 do Fade(tiles[n].dry[i], dry, DRY[4], 0) end
	end
	if #known < 2 then
		for n = 0, 4 do tiles[n].dry[2]:SetAlpha(0) end
	end
end

-- The game has no event for someone moving in or out of range, so this asks while you're in a party.
local Looked = Shy.Clocked("ShyBuffs: who your cures reach", Reach)
local function Watch()
	local want = Wanted() and Grouped() and true or false
	if want == (watch ~= nil) then return end
	if want then
		watch = C_Timer.NewTicker(TICK, Looked)
	else
		watch:Cancel()
		watch = nil
	end
end

local run
local function Lay()
	if run == T.db.cureRun then return end
	run = T.db.cureRun
	local down = run == "down"
	local long = 5 * SIZE + 4 * GAP
	for i = 0, 4 do
		local tile, at = tiles[i], i * (SIZE + GAP)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", box, "TOPLEFT", down and 0 or at, down and -at or 0)
	end
	HUD.Resize(box, down and SIZE or long, down and long or SIZE)
end

-- What a click casts and what lights a tile, for the cures in use.
local function Arm(tile, on)
	for n = 1, 2 do
		local cure = known[n] or known[1]
		tile:SetAttribute("*type" .. n, cure and "spell" or nil)
		tile:SetAttribute("*spell" .. n, cure and cure.spell or nil)
		Side(tile.dry[n], tile, Half(n), EDGE)
	end
	local set = on and #known > 0 and Slots(tile) or nil
	if tile.set and tile.set ~= set then K.Watch(tile.set, tile.unit, false) end
	if set and tile.set ~= set then K.Watch(set, tile.unit, true) end
	tile.set = set
end

-- Out of combat, with auras readable. Edit Mode asks often, so only what changed is done.
local function Applied()
	Learn(false)
	local sampling = T.db.cure and Sampling()
	if sampling and #known == 0 then Learn(true) end
	local on = Wanted()
	local arms = plan .. (on and " on" or " off")
	Lay()
	for i = 0, 4 do
		local tile = tiles[i]
		local sampled = sampling and not (Grouped() and UnitExists(tile.unit)) or false
		local rule = sampled and RULE.sample .. RULE[i] or RULE[i]
		if tile.rule ~= rule then
			tile.rule = rule
			RegisterStateDriver(tile, "visibility", rule)
		end
		if tile.arms ~= arms then
			tile.arms = arms
			Arm(tile, on)
		end
		if tile.sampled ~= sampled then
			tile.sampled = sampled
			Who(tile)
		end
		Example(tile)
	end
	HUD.Update(box)
	if on then
		Reach()
		Mana()
	end
	Watch()
end

-- Takes the examples away at once, in combat too: a real person may take the seat next.
local function Bare()
	for i = 0, 4 do
		local tile = tiles[i]
		if tile and tile.sampled then
			tile.sampled = false
			Example(tile)
			Who(tile)
		end
	end
end

local was
function C.Apply()
	if not box then return end
	local on = T.db.cure == true
	if was ~= nil and was ~= on then HUD.Switched(box) end
	was = on
	ns.WhenFree("cure", Applied)
end

-- Someone else may sit in a seat now. The game rereads their auras only when told, and it can be told in combat.
local function Seats()
	for i = 0, 4 do
		local tile = tiles[i]
		if tile.set then ns.Try(tile.set.UpdateAllAuras, tile.set) end
		if not tile.sampled then Who(tile) end
	end
	Reach()
	Watch()
	if Sampling() then C.Apply() end
end

function C.Start()
	if not C.Any() then return end
	box = HUD.Create({
		id = ID, title = "Cure buttons",
		group = "party",
		strata = "LOW",   -- under every window, like the game's aura frames
		width = 5 * SIZE + 4 * GAP, height = SIZE,
		point = { "CENTER", "CENTER", -300, 60 },
		secure = true, inCombat = true,
		shown = Wanted,
		empty = function() return not Grouped() end,
		sample = function(on)
			if not on then Bare() end
			C.Apply()
		end,
		switch = {
			get = function() return T.db.cure == true end,
			set = function(on) Shy.Settings.Change("Buffs", "cure", on) end,
		},
		shows = { secure = true, mouse = function(on)
			if InCombatLockdown() then return end
			for _, tile in pairs(tiles) do tile:EnableMouse(on) end
		end },
	})
	for i = 0, 4 do Make(i) end
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("UNIT_NAME_UPDATE")
	events:RegisterEvent("SPELL_UPDATE_USABLE")
	events:SetScript("OnEvent", Shy.Clocked("ShyBuffs: cure buttons", function(_, event, unit)
		if event == "SPELL_UPDATE_USABLE" then
			if watch then Mana() end
		elseif event == "UNIT_NAME_UPDATE" then
			for i = 1, 4 do if tiles[i].unit == unit and not tiles[i].sampled then Who(tiles[i]) end end
		else
			Seats()
		end
	end))
	Shy:On("SHY_SPELLS", C.Apply)
end

-- For tests: a tile by seat (0 is you), and the cures in use.
function C.Tile(index) return tiles[index] end
function C.Known() return known end
