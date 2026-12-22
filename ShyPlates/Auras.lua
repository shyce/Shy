-- The aura row above the name: your debuffs, the debuffs you always want to see whoever cast them, stealable buffs.
-- Crowd control from anyone stands apart, larger, left of the bar (plate.auraSide), as the game's own plates have it.
-- Auras can be secret, so the game's aura container (Blizzard_AuraContainer) filters, sorts and lays them out.
-- The container can't be reconfigured in combat or while auras are secret: changes wait (Auras.waiting).
--
-- Your two lists (db.always, db.never: a debuff's first rank -> true) are handed to the container as spells to
-- let in or keep out. The game matches a spell by its ID only for a debuff on something you can't help: an
-- enemy's debuffs can be picked, its buffs can't.
--
-- A plate gets its row the first time it needs one (Auras.Attach). Friendly plates never need one, so most plates in
-- a town have none. A row is the most expensive part of a plate: the game creates ten buttons per group when the
-- group is added. So a row only gets groups for the kinds that are switched on; a kind switched on later is added
-- then. Groups are added one at a time within the frame's time budget (ns.Plate.Fits). What doesn't fit waits for
-- later frames, your target's row first. The row is hidden until all its groups are in.
-- Rows are never built ahead of time. The game once created the buttons without their private mixin there, and the
-- row broke.
-- The game's buttons take no script of ours, and are shut to us while auras are secret (Shy.Scriptless, Shy.Sealed).

local ADDON, ns = ...
local L = ns.Layout
local UI, Skin = Shy.UI, Shy.Skin

local Auras = {}
-- How long adding one group takes, in ms: the slowest recent add, decaying by `forget` on each new one. Another group
-- is only added when the frame has at least this much time left. Starts at 1.5 ms so the first enemy plate of a
-- session does not stack a full debuff group onto a frame that already spent its budget building a housing.
local COST = { group = 1.5, forget = 0.9 }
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
-- scriptless: true for buttons inside Blizzard's aura container; mark cooldown and overlay frames scriptless
-- immediately after creation, before UI.Words or any helper can attach a script handler.
local function Pieces(frame, kit, rim, scriptless)
	frame:SetSize(kit.w, kit.h)
	local icon = frame:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	local c = kit.coords
	icon:SetTexCoord(c[1], c[2], c[3], c[4])
	local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
	if scriptless then Shy.Scriptless(cooldown) end
	cooldown:SetAllPoints(icon)
	cooldown:SetReverse(true)             -- the shade grows as time runs out
	cooldown:SetDrawEdge(true)
	cooldown:SetDrawBling(false)
	cooldown:SetHideCountdownNumbers(true)   -- the time is our own text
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

-- Container -> plate map used by the shared per-group initializeFrame callbacks (avoids per-plate closures).
local containers = setmetatable({}, { __mode = "kv" })

-- initializeFrame for a group. The button and its child frames are controlled by Blizzard's aura container:
-- mark them scriptless before touching anything that might hook OnShow. EnableMouse goes last so the button
-- is still initialized if the client refuses mouse changes.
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

-- A group, the setting that switches it, the one that says how many it shows at most, its filter, where it stands in
-- the row whenever it was added, how large its icons are, and whether it stands beside the bar (side).
local GROUPS = {
	{ key = "control", on = "control", most = "controlMost", told = "controlTold", filter = "HARMFUL|CROWD_CONTROL", index = 1,
		big = true, side = true },
	{ key = "mine", on = "auras", most = "auraMost", told = "mineTold", filter = "HARMFUL|PLAYER|!CROWD_CONTROL", index = 2 },
	-- (On while your Always show list holds anything.)
	{ key = "always", most = "auraMost", told = "alwaysTold", filter = "HARMFUL|!CROWD_CONTROL", index = 3 },
	{ key = "steal", on = "steal", most = "stealMost", told = "stealTold", filter = "HELPFUL", index = 4 },
}
local RIMS = { control = Skin.colors.lit, mine = Skin.colors.metal, always = Skin.colors.idle, steal = UI.colors.alert }
local FILTER_KEYS = { "mine", "control", "always" }

-- Your lists, as the container takes them: every rank of each debuff picked. Built again when a list changes
-- (Auras.Lists), one set for every plate: the container keeps its own copy.
local lists = { serial = 0, any = false, always = {}, hidden = {}, never = {},
	filters = { mine = {}, control = UI.ControlFilters(), always = {}, steal = { isStealable = true } } }
lists.filters.mine.excludeSpellIDs = lists.hidden
lists.filters.control.excludeSpellIDs = lists.never
lists.filters.always.includeSpellIDs = lists.always
-- Per-group options tables reused across plates (AddAuraGroup copies its options synchronously).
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
	if not picked then return end
	for id, on in pairs(picked) do
		-- Only pass numeric spell IDs to the container (lists may arrive from shared settings).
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
	lists.filters.mine = { excludeSpellIDs = hidden }
	lists.filters.control = UI.ControlFilters({ excludeSpellIDs = never })
	lists.filters.always = { includeSpellIDs = always }
	lists.any = next(always) ~= nil
	lists.serial = lists.serial + 1
end
-- (Another profile, or the lists reset: read before the plates are laid out again.)
ns.OnApply(Auras.Lists)

local function Filters(key)
	return lists.filters[key]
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

-- The row stands `rise` over the name. While the name is in the bar (a nameplate style's) it stands over the plate
-- itself, and over a guild's line on it (plate.nameLift).
-- A style's row (L.AURA_ROW) starts over the bar's left end there, on the bar's own top.
-- True when it stands as `kept` (a table with its last `rise`, `inside`, `lift` and `own`) has it.
local function Scale()
	local own = L.AURA_ROW
	return ns.T.db.auraSize * (own and own.size / L.AURA_W or 1)
end
Auras.Scale = Scale
local function Stood(plate, kept, rise)
	local inside, lift, own = plate.nameInside or false, plate.nameLift or 0, L.AURA_ROW or false
	local scale = own and Scale() or 1
	if kept.rise == rise and kept.inside == inside and kept.lift == lift and kept.own == own and kept.stoodAt == scale then return true end
	kept.rise, kept.inside, kept.lift, kept.own, kept.stoodAt = rise, inside, lift, own, scale
	return false
end
local function Stand(plate, row, rise)
	local own = L.AURA_ROW
	if plate.nameInside and own and own.left then
		-- (An offset is in the row's own scale.)
		row:SetPoint("BOTTOMLEFT", plate.health, "TOPLEFT", 0, (rise + (plate.nameLift or 0)) / Scale())
	elseif plate.nameInside then
		row:SetPoint("BOTTOM", plate.root, "TOP", 0, rise + (plate.nameLift or 0))
	else
		row:SetPoint("BOTTOM", plate.name, "TOP", 0, rise)
	end
end

-- An empty container of the game's, hidden and off until the plate's row is whole.
local function Container(plate)
	local c = CreateFrame("AuraContainer", nil, plate.root, "CustomAuraContainerTemplate")
	Shy.Scriptless(c)
	containers[c] = plate
	c:SetEnabled(false)
	c:Hide()
	return c
end

-- Crowd control's spot: left of the bar, clear of the seal's dragon and the target's corners, on the bar's middle.
-- Told again when that reach changes (a unit with another rank) or the icons' size does. A sample's pictures too.
function Auras.Side(plate)
	local side, have, sample = plate.auraSide, plate.auraSetting, plate.auraSampleSide
	if not side and not sample then return end
	local x = -(plate:Reach() + L.AURA_GAP) / Scale()   -- (in the row's own scale)
	if sample and sample.x ~= x then
		sample.x = x
		sample:ClearAllPoints()
		sample:SetPoint("RIGHT", plate.root, "LEFT", x, 0)
	end
	if not side or have.side == x then return end
	if InCombatLockdown() and side:IsProtected() then
		Auras.waiting, Auras.pending[plate] = true, true
		return
	end
	have.side = x
	side:ClearAllPoints()
	side:SetPoint("RIGHT", plate.root, "LEFT", x, 0)
end

-- Creates the row's empty containers: the row over the name, and crowd control's beside the bar. They stay hidden
-- (the row in plate.auraMaking) until every group is added.
-- plate.auraSetting records what each group was last set to; `made` marks the groups already added.
local function Begin(plate)
	if lists.serial == 0 then Auras.Lists() end
	plate.auraPieces = {}
	plate.auraSetting = { lists = lists.serial, made = {}, text = ns.T.db.auraText }
	local c = Container(plate)
	local rise = ns.Game.Rise()
	Stand(plate, c, rise)
	Stood(plate, plate.auraSetting, rise)
	-- The container sizes to its contents, so a single BOTTOM anchor centers the row.
	c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
	-- Crowd control grows leftward from its RIGHT anchor.
	local side = Container(plate)
	side:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
	side:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
	plate.auraSide = side
	Auras.Side(plate)
	plate.auraMaking = c
	return c
end

-- Adds one group with the current settings and spell lists, to the row or beside the bar.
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

-- The next switched-on group the row doesn't have yet, or nil.
local function Lacks(plate)
	local made, db = plate.auraSetting.made, ns.T.db
	for _, group in ipairs(GROUPS) do
		if not made[group.key] and On(group, db) then return group end
	end
end

-- The row is complete: hand it to the plate, set its frame level and lay it out.
local function Whole(plate)
	plate.auras, plate.auraMaking = plate.auraMaking, nil
	plate:Levels()
	Auras.Arrange(plate)
end

-- Adds groups while the frame has time for one more (always at least one) and updates COST as it goes.
-- Returns true when the row is complete.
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

-- One building step. If the game refuses (in a fight), the error is reported once and no row is tried again until
-- the fight ends (Auras.refused, Auras.CatchUp). Returns true when the row is complete.
local function Make(plate)
	if Auras.refused then return false end
	local from = debugprofilestop()
	local ok, whole = pcall(Build, plate)
	ns.Plate.Spend(from)
	if ok then return whole end
	-- Drop the half-built row. The next try after the fight starts a fresh one.
	local c = plate.auraMaking or plate.auras
	if c then c:Hide() end
	if plate.auraSide then plate.auraSide:Hide() end
	plate.auras, plate.auraMaking, plate.auraSide, plate.auraPieces, plate.auraSetting = nil, nil, nil, nil, nil
	if not Auras.said then geterrorhandler()(whole) end
	Auras.said, Auras.refused, Auras.waiting = true, true, true
	return false
end

-- Whether any group is switched on, so enemy plates need a row.
function Auras.Any()
	local db = ns.T.db
	if lists.serial == 0 then Auras.Lists() end
	return (db.auras or db.control or db.steal or lists.any) and true or false
end

-- Plates on screen waiting for a row, in order. `queued` is the set of plates still waiting; a plate removed from
-- it is skipped.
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

-- True while debuff rows are queued to build across frames (used by Driver.lua so spare building yields to rows).
function Auras.Busy()
	return serving or next(queued) ~= nil
end

-- Whether your target's or focus's row is still queued. No other row is built before it.
local function AimedWaits()
	local aimed = ns.Plate.aimed
	for _, plate in ipairs(queue) do
		if queued[plate] and aimed[plate] then return true end
	end
	return false
end

-- One frame's work on the queue: target and focus first, then the rest in order, while the frame has time. What is
-- left runs on the next frames. After a refusal it waits for the fight to end.
local function Take(plate)
	queued[plate] = nil
	Auras.Attach(plate)
end
Serve = Shy.Clocked("plates: debuff rows made, a turn", function()
	serving = false
	local P = ns.Plate
	-- Stops at a refusal. A plate re-queued during this pass waits for the next one.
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
	-- Compact the queue in order, each plate once. Built or removed plates drop out.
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
	-- After a refusal the rest wait for the fight to end (Auras.CatchUp).
	if count > 0 and not Auras.refused then
		serving = true
		C_Timer.After(0, Serve)
	end
end)

Auras.pending = setmetatable({}, { __mode = "k" })   -- plates whose groups wait for the fight to end

-- After a fight: apply the group settings that waited, repaint borders if needed, and build the queued rows.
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
	-- The room under the row: ours and the game's Debuff Padding.
	local rise = ns.Game.Rise()
	if not Stood(plate, have, rise) then
		c:ClearAllPoints()
		Stand(plate, c, rise)
	end
	-- The number size: every button made so far takes its kit's new font (the game's ones to come take it as made).
	-- (Crowd control's are told by their rim: no more on each button.)
	if have.text ~= db.auraText then
		have.text = db.auraText
		for _, p in ipairs(plate.auraPieces) do Auras.Numbers(p, Kit(p.rim == RIMS.control and L.CONTROL or 1)) end
	end
end

-- A sample's row (Test.lua): pictures of our own where the game's rows stand, since the game draws only real auras.
-- The row over the name holds yours and buffs to remove; crowd control stands beside the bar.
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

-- One sample row's cells: the auras of the kinds `kinds` takes (kind -> the setting that shows it), left to right.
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

-- Auras show only for a non-friendly unit on a full plate. A plate with no row yet makes it now while the frame has
-- time (none before your target's, when that waits); the rest waits a frame or more (Serve).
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
	Auras.Off(plate.auraSide)
end

-- Repaints borders on a theme change. A button the game keeps shut while auras are secret is painted once they are
-- told again (Auras.CatchUp).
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
