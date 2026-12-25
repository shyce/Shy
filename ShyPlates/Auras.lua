-- Auras on enemy nameplates. The row above the plate (plate.auras) shows your debuffs, debuffs on your Always show
-- list from anyone, and buffs you can remove. Crowd control from anyone is larger, left of the bar (plate.auraSide).
--
-- Auras can be secret, so Blizzard's aura container filters, sorts and lays them out. It can't be reconfigured in
-- combat or while auras are secret, so changes wait for Auras.CatchUp (Auras.waiting, Auras.pending).
-- Its buttons can't take scripts, and calls into them fail while auras are secret (Shy.Scriptless, Shy.Sealed).
-- The container matches spell IDs only for debuffs on units you can't assist and buffs on units you can. So you can
-- pick an enemy's debuffs, but not its buffs.
--
-- Rows are expensive: each group added creates ten buttons. So a plate gets its row when it first needs one, with
-- groups only for the kinds switched on. Groups are added one at a time within the frame's time budget
-- (ns.Plate.Fits), your target's row first. The row stays hidden until it has them all.
-- Don't build rows ahead of time: the container's buttons can come out broken, without their private mixin.

local ADDON, ns = ...
local L = ns.Layout
local UI, Skin = Shy.UI, Shy.Skin

local Auras = {}
-- `group` is the expected time to add one group, in ms: the slowest recent add, decaying by `forget` each time.
-- Another is added only when the frame has that much time left. It starts high, so the first row of a session
-- doesn't overrun a frame that just built a plate.
local COST = { group = 1.5, forget = 0.9 }
ns.Auras = Auras

-- A kit is what buttons of one size share: icon crop, number fonts and number positions. One per icon scale and
-- number size (db.auraText).
local kits = {}
local kitTurn = 0   -- goes up when the kits are made again (Auras.Rescaled)
local WORDS = { world = true, justify = "CENTER" }
local TIME = {}   -- duration text options, shared because the game copies them
-- Create the usual fonts now, so the first row in combat doesn't have to.
UI.NumberFont(L.AURA_TIME, "OUTLINE")
UI.NumberFont(Shy.Slot.NumberSize(L.AURA_W - 2 * Shy.Slot.Face(L.AURA_W), Shy.Slot.WIDEST.stack, Shy.Slot.CountSize(L.AURA_W), Shy.Per(UIParent)), "OUTLINE")
local function Kit(scale)
	local most = ns.T.db.auraText or L.AURA_TIME
	local key = scale * 100 + most
	local kit = kits[key]
	if kit then return kit end
	local w, h = L.AURA_W * scale, L.AURA_H * scale
	local trim, Slot = UI.ICON_TRIM, Shy.Slot
	-- Crops the square icon to the button's shape, on top of the usual border trim.
	local crop = (1 - h / w) / 2 * (trim[2] - trim[1])
	local per = Shy.Per(UIParent)
	local px = per and 1 / per or 1
	-- Sized as in ShyBuffs, so auras look the same on nameplates and unit frames.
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

-- Call after a change of UI scale or resolution, then arrange the plates. Kits are measured in screen pixels.
function Auras.Rescaled()
	wipe(kits)
	kitTurn = kitTurn + 1
end

-- Applies a kit's fonts and number positions to a button that already exists.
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

-- `rim` is the border's color table, kept by reference because theme changes update it.
-- `scriptless` is true for the container's buttons. Child frames are marked right after they're created, before a
-- helper can give them a script.
local function Pieces(frame, kit, rim, scriptless)
	frame:SetSize(kit.w, kit.h)
	local icon = frame:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	local c = kit.coords
	icon:SetTexCoord(c[1], c[2], c[3], c[4])
	local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
	if scriptless then Shy.Scriptless(cooldown) end
	cooldown:SetAllPoints(icon)
	cooldown:SetReverse(true)                -- the shade grows as time runs out
	cooldown:SetDrawEdge(true)
	cooldown:SetDrawBling(false)
	cooldown:SetHideCountdownNumbers(true)   -- `time` shows it instead
	local swipe = Shy.Theme.SWIPE
	cooldown:SetSwipeColor(swipe[1], swipe[2], swipe[3], swipe[4])
	local over = CreateFrame("Frame", nil, frame)
	if scriptless then Shy.Scriptless(over) end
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

-- Container -> plate, so all plates can share one init function per group.
local containers = setmetatable({}, { __mode = "kv" })

-- Returns a group's initializeFrame. EnableMouse goes last, so the button is complete even if the game refuses it.
local function MakeInit(scale, rim)
	return function(button)
		Shy.Scriptless(button)
		local p = Pieces(button, Kit(scale), rim, true)
		p.button = button
		local plate = containers[button:GetParent()]
		if plate then
			local pieces = plate.auraPieces
			pieces[#pieces + 1] = p
		end
		button:SetIcon(p.icon)
		button:SetDurationCooldown(p.cooldown)
		button:SetDurationText(p.time, TIME)
		button:SetApplicationCount(p.count)
		button:EnableMouse(false)
	end
end

-- on     the setting that switches the group on (nil for "always", on while that list has anything)
-- most   the setting for how many it shows
-- told   the field in plate.auraSetting that remembers the `most` last applied
-- index  its order in the row, whenever it was added
-- big    icons enlarged by L.CONTROL
-- side   goes left of the bar instead of in the row
local GROUPS = {
	{ key = "control", on = "control", most = "controlMost", told = "controlTold", filter = "HARMFUL|CROWD_CONTROL", index = 1,
		big = true, side = true },
	{ key = "mine", on = "auras", most = "auraMost", told = "mineTold", filter = "HARMFUL|PLAYER|!CROWD_CONTROL", index = 2 },
	{ key = "always", most = "auraMost", told = "alwaysTold", filter = "HARMFUL|!CROWD_CONTROL", index = 3 },
	{ key = "steal", on = "steal", most = "stealMost", told = "stealTold", filter = "HELPFUL", index = 4 },
}
local RIMS = { control = Skin.colors.lit, mine = Skin.colors.metal, always = Skin.colors.idle, steal = UI.colors.alert }
local FILTER_KEYS = { "mine", "control", "always" }

-- Your Always show and Never show lists, with every rank of each debuff, as filters for the container. Shared by all
-- plates and rebuilt by Auras.Lists. `serial` goes up on each change.
local lists = { serial = 0, any = false, always = {}, hidden = {}, never = {},
	filters = { mine = {}, control = UI.ControlFilters(), always = {}, steal = { isStealable = true } } }
lists.filters.mine.excludeSpellIDs = lists.hidden
lists.filters.control.excludeSpellIDs = lists.never
lists.filters.always.includeSpellIDs = lists.always
-- Options for AddAuraGroup, shared by all plates because it copies them.
local GROUP_OPTS = {}
for _, group in ipairs(GROUPS) do
	local key = group.key
	local scale = group.big and L.CONTROL or 1
	GROUP_OPTS[key] = {
		maxFrameCount = 1,
		initializeFrame = MakeInit(scale, RIMS[key]),
		candidateFilters = lists.filters[key],
		sortMethod = AuraContainerSortMethod.Expiration,
		layout = {
			elementSpacing = L.AURA_GAP, groupSpacing = L.AURA_GAP,
			elementWidth = L.AURA_W * scale, elementHeight = L.AURA_H * scale,
			layoutIndex = group.index,
		},
	}
end
local ranks   -- spell ID -> all ranks of that debuff, built from ns.debuffs on first use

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

-- Adds every rank of the picked debuffs to `out`.
local function Spread(out, picked)
	if not picked then return end
	for id, on in pairs(picked) do
		-- The lists can come from someone else's shared settings, so check the types.
		if on == true and type(id) == "number" then
			out[id] = true
			local all = Auras.Ranks(id)
			if all then
				for i = 1, #all do out[all[i]] = true end
			end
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

-- Rebuilds `lists` from your settings. Rows pick up a new serial in Auras.Arrange.
function Auras.Lists()
	local db = ns.T.db
	local always, never, hidden = {}, {}, {}
	Spread(always, db.always)
	Spread(never, db.never)
	Spread(hidden, db.never)
	for id in pairs(always) do
		never[id] = nil      -- on both lists: show it
		hidden[id] = true    -- yours is already in the "always" group, so leave it out of "mine"
	end
	if lists.serial > 0 and Same(always, lists.always) and Same(never, lists.never) then return end
	lists.always, lists.never, lists.hidden = always, never, hidden
	lists.filters.mine = { excludeSpellIDs = hidden }
	lists.filters.control = UI.ControlFilters({ excludeSpellIDs = never })
	lists.filters.always = { includeSpellIDs = always }
	lists.any = next(always) ~= nil
	lists.serial = lists.serial + 1
end
-- Registered at load, so it runs before the plates are laid out.
ns.OnApply(Auras.Lists)

local function Filters(key)
	return lists.filters[key]
end

local function On(group, db)
	if group.on then return db[group.on] and true or false end
	return lists.any
end

local function Restricted()
	return InCombatLockdown() or C_Secrets.ShouldAurasBeSecret()
end
Auras.Restricted = Restricted

-- Your size setting, times the nameplate style's icon size if it has one (L.AURA_ROW).
local function Scale()
	local own = L.AURA_ROW
	return ns.T.db.auraSize * (own and own.size / L.AURA_W or 1)
end
Auras.Scale = Scale

-- Returns true when the row's position hasn't changed since the last call. `kept` holds the values it depends on.
local function Stood(plate, kept, rise)
	local inside, lift, own = plate.nameInside or false, plate.nameLift or 0, L.AURA_ROW or false
	local scale = own and Scale() or 1
	if kept.rise == rise and kept.inside == inside and kept.lift == lift and kept.own == own and kept.stoodAt == scale then return true end
	kept.rise, kept.inside, kept.lift, kept.own, kept.stoodAt = rise, inside, lift, own, scale
	return false
end
-- Anchors the row `rise` above the name. When the name is inside the bar, it goes above the plate instead, or above
-- the bar's left end (AURA_ROW.left). `nameLift` clears a guild line on top of the plate.
local function Stand(plate, row, rise)
	local own = L.AURA_ROW
	if plate.nameInside and own and own.left then
		-- Offsets are in the row's scale, hence the division.
		row:SetPoint("BOTTOMLEFT", plate.health, "TOPLEFT", 0, (rise + (plate.nameLift or 0)) / Scale())
	elseif plate.nameInside then
		row:SetPoint("BOTTOM", plate.root, "TOP", 0, rise + (plate.nameLift or 0))
	else
		row:SetPoint("BOTTOM", plate.name, "TOP", 0, rise)
	end
end

local function Container(plate)
	local c = CreateFrame("AuraContainer", nil, plate.root, "CustomAuraContainerTemplate")
	Shy.Scriptless(c)
	containers[c] = plate
	c:SetEnabled(false)
	c:Hide()
	return c
end

-- Places crowd control left of the bar, past whatever else is there (plate:Reach). Call it when that reach or the
-- icon size changes.
function Auras.Side(plate)
	local side, have, sample = plate.auraSide, plate.auraSetting, plate.auraSampleSide
	if not side and not sample then return end
	local x, y = -(plate:Reach() + L.AURA_GAP) / Scale(), -plate:SideDrop() / Scale()   -- in the row's scale
	if sample and (sample.x ~= x or sample.y ~= y) then
		sample.x, sample.y = x, y
		sample:ClearAllPoints()
		sample:SetPoint("RIGHT", plate.root, "LEFT", x, y)
	end
	if not side or have.side == x and have.sideDrop == y then return end
	if InCombatLockdown() and side:IsProtected() then
		Auras.waiting, Auras.pending[plate] = true, true
		return
	end
	have.side, have.sideDrop = x, y
	side:ClearAllPoints()
	side:SetPoint("RIGHT", plate.root, "LEFT", x, y)
end

-- Creates both containers, empty and hidden. The row is in plate.auraMaking until Whole moves it to plate.auras.
-- plate.auraSetting remembers what was last applied to them. Its `made` lists the groups added so far.
local function Begin(plate)
	if lists.serial == 0 then Auras.Lists() end
	plate.auraPieces = {}
	plate.auraSetting = { lists = lists.serial, made = {}, text = ns.T.db.auraText, kits = kitTurn }
	local c = Container(plate)
	local rise = ns.Game.Rise()
	Stand(plate, c, rise)
	Stood(plate, plate.auraSetting, rise)
	-- The container fits its size to the icons, so its BOTTOM anchor keeps the row centered.
	c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
	local side = Container(plate)
	side:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
	side:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
	plate.auraSide = side
	Auras.Side(plate)
	plate.auraMaking = c
	return c
end

local function Add(plate, c, group)
	local db, key = ns.T.db, group.key
	local most = db[group.most]
	local opts = GROUP_OPTS[key]
	opts.maxFrameCount = most
	opts.candidateFilters = Filters(key)
	if group.side then c = plate.auraSide end
	c:AddAuraGroup(key, group.filter, opts)
	-- New groups start enabled.
	local have = plate.auraSetting
	have.made[key], have[key], have[group.told] = true, true, most
end

-- Returns the next switched-on group the row doesn't have yet, or nil.
local function Lacks(plate)
	local made, db = plate.auraSetting.made, ns.T.db
	for _, group in ipairs(GROUPS) do
		if not made[group.key] and On(group, db) then return group end
	end
end

local function Whole(plate)
	plate.auras, plate.auraMaking = plate.auraMaking, nil
	plate:Levels()
	Auras.Arrange(plate)
end

-- Adds groups while the frame has time, but at least one. Returns true when the row has them all.
local function Grow(plate)
	local start, left = debugprofilestop(), ns.Plate.Left()
	local c = plate.auraMaking or Begin(plate)
	local group = Lacks(plate)
	while group do
		local from = debugprofilestop()
		Add(plate, c, group)
		local now = debugprofilestop()
		COST.group = math.max(now - from, COST.group * COST.forget)
		group = Lacks(plate)
		if group and left - (now - start) <= COST.group then return false end
	end
	Whole(plate)
	return true
end
local Build = Shy.Clocked("plates: a debuff row made", Grow)

-- Grow, but safe if the game refuses in combat. Then the error is reported once (Auras.said) and no row is built
-- until combat ends (Auras.refused). Returns true when the row has all its groups.
local function Make(plate)
	if Auras.refused then return false end
	local from = debugprofilestop()
	local ok, whole = pcall(Build, plate)
	ns.Plate.Spend(from)
	if ok then return whole end
	-- Drop the half-built row. The next try starts over.
	local c = plate.auraMaking or plate.auras
	if c then c:Hide() end
	if plate.auraSide then plate.auraSide:Hide() end
	plate.auras, plate.auraMaking, plate.auraSide, plate.auraPieces, plate.auraSetting = nil, nil, nil, nil, nil
	if not Auras.said then geterrorhandler()(whole) end
	Auras.said, Auras.refused, Auras.waiting = true, true, true
	return false
end

-- Returns true if any group is switched on.
function Auras.Any()
	local db = ns.T.db
	if lists.serial == 0 then Auras.Lists() end
	return (db.auras or db.control or db.steal or lists.any) and true or false
end

-- Plates waiting for a row. `queue` keeps the order and may hold stale entries; `queued` is the set that counts.
local queue, queued, kept = {}, {}, {}
local serving = false   -- a Serve is scheduled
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

-- Returns true while rows are waiting to be built. Spare plates aren't built meanwhile.
function Auras.Busy()
	return serving or next(queued) ~= nil
end

-- Returns true if your target or focus is still waiting. Its row is built before any other.
local function AimedWaits()
	local aimed = ns.Plate.aimed
	for _, plate in ipairs(queue) do
		if queued[plate] and aimed[plate] then return true end
	end
	return false
end

local function Take(plate)
	queued[plate] = nil
	Auras.Attach(plate)
end

-- Builds queued rows while the frame has time, your target and focus first. The rest continue next frame.
Serve = Shy.Clocked("plates: debuff rows made, a turn", function()
	serving = false
	local P = ns.Plate
	-- Take can put a plate back in the queue. `n` is read once, so that plate waits for the next pass.
	local n = #queue
	for i = 1, n do
		local plate = queue[i]
		if Auras.refused then break end
		if queued[plate] and P.aimed[plate] and P.Fits(COST.group) then Take(plate) end
	end
	for i = 1, n do
		local plate = queue[i]
		if Auras.refused then break end
		if queued[plate] and P.Fits(COST.group) then Take(plate) end
	end
	-- Remove stale and duplicate entries in place.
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
	if count > 0 and not Auras.refused then
		serving = true
		C_Timer.After(0, Serve)
	end
end)

Auras.pending = setmetatable({}, { __mode = "k" })   -- plates whose Arrange had to wait

-- Does the work that waited: pending settings, border colors and queued rows. Driver.lua calls it once
-- Auras.Restricted() is false.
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

-- Applies the current settings to the plate's row, touching only what changed.
function Auras.Arrange(plate)
	local c, db = plate.auras, ns.T.db
	if plate.auraSample then
		plate.auraSample:SetScale(Scale())
		plate.auraSampleSide:SetScale(Scale())
		Auras.Side(plate)
		local row, rise = plate.auraSample, ns.Game.Rise()
		if not Stood(plate, row, rise) then
			row:ClearAllPoints()
			Stand(plate, row, rise)
		end
	end
	if not c then
		if queued[plate] and Auras.refused then Auras.waiting = true end
		return
	end
	if Restricted() then
		ns.Auras.waiting = true
		Auras.pending[plate] = true
		return
	end
	Auras.pending[plate] = nil
	local have, side = plate.auraSetting, plate.auraSide
	local made = have.made
	for _, group in ipairs(GROUPS) do
		local key = group.key
		local on = On(group, db)
		local into = group.side and side or c
		if on and not made[key] then Add(plate, c, group) end
		if made[key] then
			if have[key] ~= on then
				into:SetAuraGroupEnabled(key, on)
				have[key] = on
			end
			local most = db[group.most]
			if have[group.told] ~= most then
				into:SetAuraGroupMaxFrameCount(key, most)
				have[group.told] = most
			end
		end
	end
	if have.lists ~= lists.serial then
		have.lists = lists.serial
		for i = 1, #FILTER_KEYS do
			local key = FILTER_KEYS[i]
			if made[key] then (key == "control" and side or c):SetAuraGroupCandidateFilters(key, Filters(key)) end
		end
	end
	local scale = Scale()
	if have.scale ~= scale then
		c:SetScale(scale)
		side:SetScale(scale)
		have.scale = scale
	end
	Auras.Side(plate)
	local rise = ns.Game.Rise()
	if not Stood(plate, have, rise) then
		c:ClearAllPoints()
		Stand(plate, c, rise)
	end
	-- Existing buttons get the new number size here, later ones when they're created. Only crowd control has its rim
	-- color, so that tells which scale a button has.
	if have.text ~= db.auraText or have.kits ~= kitTurn then
		have.text, have.kits = db.auraText, kitTurn
		for _, p in ipairs(plate.auraPieces) do Auras.Numbers(p, Kit(p.rim == RIMS.control and L.CONTROL or 1)) end
	end
end

-- Sample plates (Test.lua) have no real auras for the container to show, so they get plain frames that look the same.
-- These map an aura's kind to the setting that shows it, for the row and for the side.
local SAMPLE_TOP = { mine = "auras", steal = "steal" }
local SAMPLE_SIDE = { control = "control" }
local SampleCells
local function Sample(plate)
	local wanted = plate.mode == "full" and plate.sample.auras or {}
	local row, side = plate.auraSample, plate.auraSampleSide
	if not row then
		row = CreateFrame("Frame", nil, plate.root)
		row.cells = {}
		plate.auraSample = row
		side = CreateFrame("Frame", nil, plate.root)
		side.cells = {}
		plate.auraSampleSide = side
	end
	local rise = ns.Game.Rise()
	if not Stood(plate, row, rise) then
		row:ClearAllPoints()
		Stand(plate, row, rise)
	end
	Auras.Side(plate)
	SampleCells(row, wanted, SAMPLE_TOP)
	SampleCells(side, wanted, SAMPLE_SIDE)
end

-- `kinds` is SAMPLE_TOP or SAMPLE_SIDE.
function SampleCells(row, wanted, kinds)
	local db = ns.T.db
	local x, tall, n = 0, 0, 0
	for _, aura in ipairs(wanted) do
		local on = kinds[aura.kind] and db[kinds[aura.kind]]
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
	row:SetScale(Scale())
	row:SetShown(n > 0)
end

-- Shows the plate's auras, or hides them if it shouldn't have any. A missing row is built now if the frame has time,
-- otherwise queued.
function Auras.Attach(plate)
	local unit = plate.unit
	if plate.sample then
		Auras.Detach(plate)
		Sample(plate)
		return
	end
	if plate.auraSample then
		plate.auraSample:Hide()
		plate.auraSampleSide:Hide()
	end
	local db = ns.T.db
	local wanted = unit ~= nil and plate.mode == "full" and not plate.stripped and (db.auras or db.control or db.steal or lists.any) and not plate:IsFriend()
	if not wanted then
		Auras.Detach(plate)
		return
	end
	local c = plate.auras
	if not c then
		local P = ns.Plate
		if queued[plate] or not P.Fits(COST.group) or (not P.aimed[plate] and AimedWaits()) or not Make(plate) then
			Queue(plate)
			return
		end
		c = plate.auras
	end
	if plate.auraUnit ~= unit then
		c:SetUnit(unit)
		plate.auraSide:SetUnit(unit)
		plate.auraUnit = unit
	end
	if not plate.aurasOn then
		plate.aurasOn = true
		Auras.On(c)
		Auras.On(plate.auraSide)
	end
end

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
	Auras.Off(plate.auraSide)
end

-- Repaints the borders after a theme change. Waits for Auras.CatchUp while the buttons are sealed.
function Auras.Paint(plate)
	local pieces = plate.auraPieces
	if not pieces then return end
	for i = 1, #pieces do
		local p = pieces[i]
		if Shy.Sealed(p.button) then
			Auras.repaint, Auras.waiting = true, true
			return
		end
		p.edge:SetVertexColor(p.rim[1], p.rim[2], p.rim[3])
	end
end
