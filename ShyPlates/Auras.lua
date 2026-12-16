-- The aura row above the name: crowd control from anyone, your debuffs, the debuffs you always want to see
-- whoever cast them, stealable buffs.
-- Auras can be secret, so the game's aura container (Blizzard_AuraContainer) filters, sorts and lays them out.
-- The container can't be reconfigured in combat or while auras are secret: changes wait (Auras.waiting).
--
-- Your two lists (db.always, db.never: a debuff's first rank -> true) are handed to the container as spells to
-- let in or keep out. The game matches a spell by its ID only for a debuff on something you can't help: an
-- enemy's debuffs can be picked, its buffs can't.
--
-- A plate's row is made the first time it is to show one (Auras.Attach): a friend never has one, so most plates in a
-- town never do. It is the dearest part of a plate: the game makes ten pictures for each group as it is added, so a
-- row has a group only for a kind that is switched on (one switched on later is added then). It is made a group at a
-- time, within the frame's share of time (ns.Plate.Fits): on the spot as much as the frame has room for, the rest on
-- the frames after, your target's first. It shows once it is whole.
-- While rows were wanted lately, the store gives one ahead to each plate it keeps that has none (Auras.Ahead), out
-- of a fight, a group a turn: a pull's plates have theirs before it.
-- The game's buttons take no script of ours, and are shut to us while auras are secret (Shy.Scriptless, Shy.Sealed).

local ADDON, ns = ...
local L = ns.Layout
local UI, Skin = Shy.UI, Shy.Skin

local Auras = {}
-- Rows are made ahead while one was wanted in the last `lately` seconds. A group added on the spot only while the
-- frame has left what the dearest group lately took (`group`, ms; it forgets slowly: `forget` a group).
local AHEAD = { lately = 120, group = 0, forget = 0.9 }
ns.Auras = Auras

-- What every button of one size shares, worked out once a size and number size (db.auraText): its icon's crop, its
-- numbers' font and seats. (The game copies the time's options: one table for all.)
local kits = {}
local WORDS = { world = true, justify = "CENTER" }
local TIME = {}
-- The number face at the usual size, made now: a row first made in a fight then pays for no font of its own.
UI.NumberFont(L.AURA_TIME, "OUTLINE")
UI.NumberFont(Shy.Slot.NumberSize(L.AURA_W - 2 * Shy.Slot.Face(L.AURA_W), Shy.Slot.WIDEST.stack, Shy.Slot.CountSize(L.AURA_W), Shy.Per(UIParent)), "OUTLINE")
local function Kit(scale)
	local most = ns.T.db.auraText or L.AURA_TIME
	local key = scale * 100 + most
	local kit = kits[key]
	if kit then return kit end
	local w, h = L.AURA_W * scale, L.AURA_H * scale
	local trim, Slot = UI.ICON_TRIM, Shy.Slot
	-- A square icon cropped to the button's aspect, inside the icon's own border.
	local crop = (1 - h / w) / 2 * (trim[2] - trim[1])
	local per = Shy.Per(UIParent)
	local px = per and 1 / per or 1
	-- Match ShyBuffs' in-icon time and count sizing so nameplate and unit-frame auras read identically.
	local size = math.min(Slot.NumberSize(w, "90s", most, per), Slot.NumberSize(w + L.AURA_GAP - px, Slot.WIDEST.time, most, per))
	local countSize = Slot.NumberSize(w - 2 * Slot.Face(w), Slot.WIDEST.stack, Slot.CountSize(w), per)
	local timeSide, timeX, timeY = Slot.NumberSeat("BOTTOM", px, size, nil, Slot.Face(w) * 0.5 + px)
	local countSide, countX, countY = Slot.NumberSeat("TOPRIGHT", Slot.Face(w) + px, countSize)
	kit = { w = w, h = h, coords = { trim[1], trim[2], trim[3] + crop, trim[4] - crop },
		font = UI.NumberFont(size, "OUTLINE"), countFont = UI.NumberFont(countSize, "OUTLINE"),
		time = { timeSide, timeX, timeY }, count = { countSide, countX, countY } }
	kits[key] = kit
	TIME.textFormatter = TIME.textFormatter or UI.AuraTime()   -- "28s", not the game's wider "28 s"
	return kit
end

-- A button's time and count in its kit's font, at its seats: as it is made, and again when the number size changes.
function Auras.Numbers(p, kit)
	p.time:SetFontObject(kit.font)
	p.count:SetFontObject(kit.countFont)
	local at = kit.time
	p.time:ClearAllPoints()
	p.time:SetPoint(at[1], p.icon, "BOTTOM", at[2], at[3])
	at = kit.count
	p.count:ClearAllPoints()
	p.count:SetPoint(at[1], p.icon, "TOPRIGHT", at[2], at[3])
end

-- rim: the border's color table (kept by reference so it follows the theme).
local function Pieces(frame, kit, rim)
	frame:SetSize(kit.w, kit.h)
	local icon = frame:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	local c = kit.coords
	icon:SetTexCoord(c[1], c[2], c[3], c[4])
	local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
	cooldown:SetAllPoints(icon)
	cooldown:SetReverse(true)             -- the shade grows as time runs out
	cooldown:SetDrawEdge(true)
	cooldown:SetDrawBling(false)
	cooldown:SetHideCountdownNumbers(true)   -- the time is our own text
	local swipe = Shy.Theme.SWIPE
	cooldown:SetSwipeColor(swipe[1], swipe[2], swipe[3], swipe[4])
	local over = CreateFrame("Frame", nil, frame)
	over:SetAllPoints()
	over:SetFrameLevel(cooldown:GetFrameLevel() + 1)
	local edge = over:CreateTexture(nil, "BORDER")
	edge:SetAllPoints()
	edge:SetTexture(Skin.FRAME)
	edge:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
	edge:SetVertexColor(rim[1], rim[2], rim[3])
	local time = UI.Words(over, kit.font, nil, WORDS)
	local at = kit.time
	time:SetPoint(at[1], icon, "BOTTOM", at[2], at[3])
	local count = UI.Words(over, kit.countFont, nil, WORDS)
	at = kit.count
	count:SetPoint(at[1], icon, "TOPRIGHT", at[2], at[3])
	return { icon = icon, cooldown = cooldown, over = over, edge = edge, time = time, count = count, rim = rim }
end

-- initializeFrame for a group. The button and the frames made on it are the game's to show: no script of ours, ever
-- (said first, before anything can hook one). EnableMouse goes last: if the game refuses it, the button is already
-- complete.
local function Maker(plate, scale, rim)
	return function(button)
		Shy.Scriptless(button)
		local p = Pieces(button, Kit(scale), rim)
		Shy.Scriptless(p.cooldown)
		Shy.Scriptless(p.over)
		p.button = button
		local pieces = plate.auraPieces
		pieces[#pieces + 1] = p
		button:SetIcon(p.icon)
		button:SetDurationCooldown(p.cooldown)
		button:SetDurationText(p.time, TIME)
		button:SetApplicationCount(p.count)
		button:EnableMouse(false)
	end
end

-- A group, the setting that switches it, the one that says how many it shows at most, its filter, where it stands in
-- the row whenever it was added, and how large its icons are.
local GROUPS = {
	{ key = "control", on = "control", most = "controlMost", told = "controlTold", filter = "HARMFUL|CROWD_CONTROL", index = 1,
		big = true },
	{ key = "mine", on = "auras", most = "auraMost", told = "mineTold", filter = "HARMFUL|PLAYER|!CROWD_CONTROL", index = 2 },
	-- (On while your Always show list holds anything.)
	{ key = "always", most = "auraMost", told = "alwaysTold", filter = "HARMFUL|!CROWD_CONTROL", index = 3 },
	{ key = "steal", on = "steal", most = "stealMost", told = "stealTold", filter = "HELPFUL", index = 4 },
}
local RIMS = { control = Skin.colors.lit, mine = Skin.colors.metal, always = Skin.colors.idle, steal = UI.colors.alert }

-- Your lists, as the container takes them: every rank of each debuff picked. Built again when a list changes
-- (Auras.Lists), one set for every plate: the container keeps its own copy.
local lists = { serial = 0, any = false, always = {}, hidden = {}, never = {} }
local ranks   -- any rank -> every rank of that debuff (the generated list)

function Auras.Ranks(id)
	if not ranks then
		ranks = {}
		for _, class in pairs(ns.debuffs or {}) do
			for _, entry in ipairs(class) do
				local all = {}
				for i = 2, #entry do all[#all + 1] = entry[i] end
				for _, rank in ipairs(all) do ranks[rank] = all end
			end
		end
	end
	return ranks[id]
end

local function Spread(out, picked)
	for id, on in pairs(picked or {}) do
		-- (Only a spell's number is handed to the game: a list may come from a setup someone sent.)
		if on == true and type(id) == "number" then
			out[id] = true
			for _, rank in ipairs(Auras.Ranks(id) or {}) do out[rank] = true end
		end
	end
end

local function Same(a, b)
	for id in pairs(a) do
		if not b[id] then return false end
	end
	for id in pairs(b) do
		if not a[id] then return false end
	end
	return true
end

-- Read again from what you picked. The plates are told (their next Arrange) only when a list really changed.
function Auras.Lists()
	local db = ns.T.db
	local always, never, hidden = {}, {}, {}
	Spread(always, db.always)
	Spread(never, db.never)
	Spread(hidden, db.never)
	for id in pairs(always) do
		never[id] = nil      -- (picked for both: shown)
		hidden[id] = true    -- yours stands in the Always group, not twice
	end
	if lists.serial > 0 and Same(always, lists.always) and Same(never, lists.never) then return end
	lists.always, lists.never, lists.hidden = always, never, hidden
	lists.any = next(always) ~= nil
	lists.serial = lists.serial + 1
end
-- (Another profile, or the lists reset: read before the plates are laid out again.)
ns.OnApply(Auras.Lists)

local function Filters(key)
	if key == "mine" then return { excludeSpellIDs = lists.hidden } end
	if key == "control" then return { excludeSpellIDs = lists.never } end
	if key == "always" then return { includeSpellIDs = lists.always } end
	return { isStealable = true }
end

-- Whether a group is switched on.
local function On(group, db)
	if group.on then return db[group.on] and true or false end
	return lists.any
end

local function Restricted()
	return InCombatLockdown() or C_Secrets.ShouldAurasBeSecret()
end
Auras.Restricted = Restricted

-- The row's container, with no group yet: hidden until its row is whole (plate.auraMaking meanwhile).
-- `have`: what each group was told last (made: whether it was added).
local function Begin(plate)
	if lists.serial == 0 then Auras.Lists() end
	plate.auraPieces = {}
	plate.auraSetting = { lists = lists.serial, made = {}, text = ns.T.db.auraText }
	local c = CreateFrame("AuraContainer", nil, plate.root, "CustomAuraContainerTemplate")
	c:SetPoint("BOTTOM", plate.name, "TOP", 0, L.AURA_RISE)
	-- The container sizes to its contents, so a single BOTTOM anchor centers the row.
	c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
	c:SetEnabled(false)
	c:Hide()
	plate.auraMaking = c
	return c
end

-- One group added, as the settings and your lists stand now.
local function Add(plate, c, group)
	local db, key = ns.T.db, group.key
	local scale = group.big and L.CONTROL or 1
	local most = db[group.most]
	c:AddAuraGroup(key, group.filter, {
		maxFrameCount = most,
		initializeFrame = Maker(plate, scale, RIMS[key]),
		candidateFilters = Filters(key),
		sortMethod = AuraContainerSortMethod.Expiration,
		layout = {
			elementSpacing = L.AURA_GAP, groupSpacing = L.AURA_GAP,
			elementWidth = L.AURA_W * scale, elementHeight = L.AURA_H * scale,
			layoutIndex = group.index,
		},
	})
	-- (A group starts on.)
	local have = plate.auraSetting
	have.made[key], have[key], have[group.told] = true, true, most
end

-- Added, and the dearest lately learned from it.
local function Timed(plate, c, group)
	local from = debugprofilestop()
	Add(plate, c, group)
	local now = debugprofilestop()
	AHEAD.group = math.max(now - from, AHEAD.group * AHEAD.forget)
	return now
end

-- The next group switched on that the row lacks, or nil.
local function Lacks(plate)
	local made, db = plate.auraSetting.made, ns.T.db
	for _, group in ipairs(GROUPS) do
		if not made[group.key] and On(group, db) then return group end
	end
end

-- The row whole: it is the plate's, at the plate's level for it, and laid out.
local function Whole(plate)
	plate.auras, plate.auraMaking = plate.auraMaking, nil
	plate:Levels()
	Auras.Arrange(plate)
end

-- Groups added while the frame has room for the dearest lately (one at least); whole: true.
local function Grow(plate)
	local start, left = debugprofilestop(), ns.Plate.Left()
	local c = plate.auraMaking or Begin(plate)
	local group = Lacks(plate)
	while group do
		local now = Timed(plate, c, group)
		group = Lacks(plate)
		if group and left - (now - start) <= AHEAD.group then return false end
	end
	Whole(plate)
	return true
end
local Build = Shy.Clocked("plates: a debuff row made", Grow)

-- A turn of making on the spot. A row the game refuses (in a fight) is said once, and none is tried again until the
-- fight is over (Auras.refused, Auras.CatchUp). Whole: true.
local function Make(plate)
	if Auras.refused then return false end
	local from = debugprofilestop()
	local ok, whole = pcall(Build, plate)
	ns.Plate.Spend(from)
	if ok then return whole end
	-- (A row half made is let go: the next try makes a whole one. Tried again once the fight is over.)
	local c = plate.auraMaking or plate.auras
	if c then c:Hide() end
	plate.auras, plate.auraMaking, plate.auraPieces, plate.auraSetting = nil, nil, nil, nil
	if not Auras.said then geterrorhandler()(whole) end
	Auras.said, Auras.refused, Auras.waiting = true, true, true
	return false
end

-- A row wanted now: the time it last was, so the store makes rows ahead while they are (Auras.Ahead). Driver.lua
-- sets Auras.Wanted to hear of the first after a quiet while.
local wantedAt = -math.huge
local function Want()
	local now = GetTime()
	local quiet = now - wantedAt >= AHEAD.lately
	wantedAt = now
	if quiet and Auras.Wanted then Auras.Wanted() end
end

-- Whether the store gives its plates rows ahead now, and gives `plate` one: whole, a group a turn (the store's own
-- turns wait between them, ns.Plate.Pace). Made in the store's own turns (Driver.lua): what the game refuses goes to
-- its handler there.
function Auras.Lately()
	return GetTime() - wantedAt < AHEAD.lately
end
-- Whether any group is switched on: a foe's plate shows a row.
function Auras.Any()
	local db = ns.T.db
	if lists.serial == 0 then Auras.Lists() end
	return (db.auras or db.control or db.steal or lists.any) and true or false
end
function Auras.Ahead(plate)
	local db = ns.T.db
	if plate.auras or plate.sample or not (db.auras or db.control or db.steal or lists.any) then return end
	local c = plate.auraMaking or Begin(plate)
	local group = Lacks(plate)
	while group do
		Timed(plate, c, group)
		group = Lacks(plate)
		if group and ns.Plate.Pace then ns.Plate.Pace() end
	end
	Whole(plate)
end

-- Plates on screen waiting for their row, in order (`queued`: the plates in it; one taken out is passed over).
local queue, queued, kept = {}, {}, {}
local serving = false
local Serve
local function Queue(plate)
	if queued[plate] then return end
	queued[plate] = true
	queue[#queue + 1] = plate
	if not serving then
		serving = true
		C_Timer.After(0, Serve)
	end
end
local function Unqueue(plate) queued[plate] = nil end

-- Whether your target's or focus's row waits: then no other is made before it.
local function AimedWaits()
	local aimed = ns.Plate.aimed
	for _, plate in ipairs(queue) do
		if queued[plate] and aimed[plate] then return true end
	end
	return false
end

-- A turn: your target's and focus's first, then in order, while the frame has time (one at least). What is left, and
-- what a fight keeps waiting, is served on the frames after.
local function Take(plate)
	queued[plate] = nil
	Auras.Attach(plate)
end
Serve = Shy.Clocked("plates: debuff rows made, a turn", function()
	serving = false
	local P = ns.Plate
	-- (Stops at a refusal: a plate it sends back to the queue is passed over until the next turn.)
	local n = #queue
	for i = 1, n do
		local plate = queue[i]
		if Auras.refused then break end
		if queued[plate] and P.aimed[plate] and P.Fits(AHEAD.group) then Take(plate) end
	end
	for i = 1, n do
		local plate = queue[i]
		if Auras.refused then break end
		if queued[plate] and P.Fits(AHEAD.group) then Take(plate) end
	end
	-- (Kept in place, each once: those served or let go drop out.)
	local count = 0
	wipe(kept)
	for i = 1, #queue do
		local plate = queue[i]
		queue[i] = nil
		if queued[plate] and not kept[plate] then
			kept[plate] = true
			count = count + 1
			queue[count] = plate
		end
	end
	-- (A row refused: the rest wait for the fight's end, Auras.CatchUp.)
	if count > 0 and not Auras.refused then
		serving = true
		C_Timer.After(0, Serve)
	end
end)

Auras.pending = setmetatable({}, { __mode = "k" })   -- plates whose groups wait for the fight to end

-- The fight is over: each plate that waited has its groups set, the borders their colors, and the rows waiting are
-- made.
function Auras.CatchUp()
	Auras.waiting, Auras.refused = false, nil
	for plate in pairs(Auras.pending) do Auras.Arrange(plate) end
	if Auras.repaint then
		Auras.repaint = nil
		for plate in pairs(ns.Plate.all) do Auras.Paint(plate) end
	end
	if next(queued) and not serving then
		serving = true
		C_Timer.After(0, Serve)
	end
end

-- Applies settings: groups switched on (one the row lacks added), how many each shows, your lists, the scale. Only
-- what changed is told.
function Auras.Arrange(plate)
	local c, db = plate.auras, ns.T.db
	if plate.auraSample then plate.auraSample:SetScale(db.auraSize) end
	if not c then
		-- (A row the fight refused waits for its end: Auras.CatchUp.)
		if queued[plate] and Auras.refused then Auras.waiting = true end
		return
	end
	if Restricted() then
		-- Retried by Driver.lua once allowed, for this plate alone (Auras.CatchUp): a plate built in a fight
		-- needs its own groups set, not every plate laid out again.
		ns.Auras.waiting = true
		Auras.pending[plate] = true
		return
	end
	Auras.pending[plate] = nil
	local have = plate.auraSetting
	local made = have.made
	for _, group in ipairs(GROUPS) do
		local key = group.key
		local on = On(group, db)
		if on and not made[key] then Add(plate, c, group) end
		if made[key] then
			if have[key] ~= on then
				c:SetAuraGroupEnabled(key, on)
				have[key] = on
			end
			local most = db[group.most]
			if have[group.told] ~= most then
				c:SetAuraGroupMaxFrameCount(key, most)
				have[group.told] = most
			end
		end
	end
	if have.lists ~= lists.serial then
		have.lists = lists.serial
		for _, key in ipairs({ "mine", "control", "always" }) do
			if made[key] then c:SetAuraGroupCandidateFilters(key, Filters(key)) end
		end
	end
	if have.scale ~= db.auraSize then
		c:SetScale(db.auraSize)
		have.scale = db.auraSize
	end
	-- The number size: every button made so far takes its kit's new font (the game's ones to come take it as made).
	-- (Crowd control's are told by their rim: no more on each button.)
	if have.text ~= db.auraText then
		have.text = db.auraText
		for _, p in ipairs(plate.auraPieces) do Auras.Numbers(p, Kit(p.rim == RIMS.control and L.CONTROL or 1)) end
	end
end

-- A sample's row (Test.lua): pictures of our own where the game's row stands, since the game draws only real auras.
local function Sample(plate)
	local db, wanted = ns.T.db, plate.sample.auras
	local row = plate.auraSample
	if not row then
		row = CreateFrame("Frame", nil, plate.root)
		row:SetPoint("BOTTOM", plate.name, "TOP", 0, L.AURA_RISE)
		row.cells = {}
		plate.auraSample = row
	end
	local x, tall, n = 0, 0, 0
	for _, aura in ipairs(plate.mode == "full" and wanted or {}) do
		local on = (aura.kind == "control" and db.control) or (aura.kind == "mine" and db.auras) or (aura.kind == "steal" and db.steal)
		if on then
			n = n + 1
			local scale = aura.kind == "control" and L.CONTROL or 1
			local cell = row.cells[n]
			if not cell or cell.kind ~= aura.kind then
				if cell then cell:Hide() end
				cell = CreateFrame("Frame", nil, row)
				cell.kind = aura.kind
				cell.pieces = Pieces(cell, Kit(scale), RIMS[aura.kind])
				row.cells[n] = cell
			end
			local kit = Kit(scale)
			if cell.kit ~= kit then
				Auras.Numbers(cell.pieces, kit)
				cell.kit = kit
			end
			cell.pieces.icon:SetTexture(aura.icon)
			cell.pieces.time:SetText(aura.time or "")
			cell.pieces.count:SetText(aura.count or "")
			cell:ClearAllPoints()
			cell:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, 0)
			cell:Show()
			x = x + L.AURA_W * scale + L.AURA_GAP
			tall = math.max(tall, L.AURA_H * scale)
		end
	end
	for i = n + 1, #row.cells do row.cells[i]:Hide() end
	row:SetSize(math.max(1, x - L.AURA_GAP), math.max(1, tall))
	row:SetScale(db.auraSize)
	row:SetShown(n > 0)
end

-- Auras show only for a non-friendly unit on a full plate. A plate with no row yet makes it now while the frame has
-- time (none before your target's, when that waits); the rest waits a frame or more (Serve).
function Auras.Attach(plate)
	local unit = plate.unit
	if plate.sample then
		Auras.Detach(plate)
		Sample(plate)
		return
	end
	if plate.auraSample then plate.auraSample:Hide() end
	local db = ns.T.db
	local wanted = unit ~= nil and plate.mode == "full" and (db.auras or db.control or db.steal or lists.any) and not plate:IsFriend()
	if not wanted then
		Auras.Detach(plate)
		return
	end
	Want()
	local c = plate.auras
	if not c then
		local P = ns.Plate
		if queued[plate] or not P.Fits(AHEAD.group) or (not P.aimed[plate] and AimedWaits()) or not Make(plate) then
			Queue(plate)
			return
		end
		c = plate.auras
	end
	if plate.auraUnit ~= unit then
		c:SetUnit(unit)
		plate.auraUnit = unit
	end
	if not plate.aurasOn then
		plate.aurasOn = true
		Auras.On(c)
	end
end

-- The game's row switched on or off, under its own clock: every plate that comes or goes does it.
Auras.On = Shy.Clocked("plates: a debuff row switched on", function(c)
	c:SetEnabled(true)
	c:Show()
end)
Auras.Off = Shy.Clocked("plates: a debuff row switched off", function(c)
	c:SetEnabled(false)
	c:Hide()
end)

function Auras.Detach(plate)
	if queued[plate] then Unqueue(plate) end
	local c = plate.auras
	if not c or not plate.aurasOn then return end
	plate.aurasOn = false
	Auras.Off(c)
end

-- Repaints borders on a theme change. A button the game keeps shut while auras are secret is painted once they are
-- told again (Auras.CatchUp).
function Auras.Paint(plate)
	local pieces = plate.auraPieces
	if not pieces then return end
	for _, p in ipairs(pieces) do
		if Shy.Sealed(p.button) then
			Auras.repaint, Auras.waiting = true, true
			return
		end
		p.edge:SetVertexColor(p.rim[1], p.rim[2], p.rim[3])
	end
end
