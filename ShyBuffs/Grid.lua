-- The marks inside a cell of ShyFrames' healing grid (your party and you), each in a fixed spot:
--
--   your heals   along the bottom of the health bar from the left, one seat each (Data/Heals.lua, by class).
--                A spell's lockout (the shield's Weakened Soul) takes its seat once the spell is gone.
--   a debuff     at the bottom right. One you can remove goes first and lights the whole cell in its type's
--                color. No outline, since an outline means your target.
--
-- Each mark is a slot in the game's aura container, so it works in combat, where addons can't read auras. Marks
-- ignore the mouse, so a click on a cell clicks the cell. While a cell is in the grid, its icon row and reminders
-- are off.
--
-- One plan (Marks) builds both the game's slots (Build) and the stand-ins on ShyFrames' test party (Stand).
-- Sample members have no auras for the game to draw, so the same recipes run on our buttons.

local ADDON, ns = ...
local T, K = ns.T, ns.Kit
local Skin, Theme = Shy.Skin, Shy.Theme

local G = {}
ns.Grid = G

local SOLID = "Interface\\Buttons\\WHITE8X8"
local LEVEL = 8            -- marks' frame level over the cell's bars and text (ShyFrames' text sits at +7)
local OVER = 2             -- a mark covering another in the same seat sits this much higher
-- Glow for a debuff you can remove, within the cell's levels: over its bars, under its text.
local LIGHT = { level = 6, wash = 0.14, glow = 1, low = 0.5, beat = 0.75, reach = 1 }

local frames               -- ShyFrames
local cells = {}           -- key -> { c, unit, button, bar, index, sample }
local was = false          -- whether the grid's marks were on, when last applied

-- Whether marks show: ShyFrames' party is in grid mode, and the frames show buffs and debuffs at all.
function G.On()
	return frames ~= nil and T.db.frames and frames:Grid() and true or false
end

-- Lights the cell by debuff type while its member has one you can remove. It's all children of the mark, so it
-- shows and hides with it, and none of it takes the mouse.
local function Light(button, cell)
	local level = cell:GetFrameLevel() + LIGHT.level
	local glow = CreateFrame("Frame", nil, button)
	glow:SetPoint("TOPLEFT", cell, "TOPLEFT", -LIGHT.reach, LIGHT.reach)
	glow:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", LIGHT.reach, -LIGHT.reach)
	glow:SetFrameLevel(level)
	glow:SetAlpha(LIGHT.glow)
	local soft = glow:CreateTexture(nil, "ARTWORK")
	soft:SetAllPoints()
	soft:SetTexture(Skin.GLOW)
	soft:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
	soft:SetBlendMode("ADD")
	K.Kind(button, soft)
	local breath = glow:CreateAnimationGroup()
	breath:SetLooping("BOUNCE")
	local fade = breath:CreateAnimation("Alpha")
	fade:SetFromAlpha(LIGHT.glow)
	fade:SetToAlpha(LIGHT.low)
	fade:SetDuration(LIGHT.beat)
	fade:SetSmoothing("IN_OUT")
	button:AddAuraShownAnimation(breath)
	local wash = CreateFrame("Frame", nil, button)
	wash:SetPoint("TOPLEFT", cell, "TOPLEFT", 2, -2)
	wash:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 2)
	wash:SetFrameLevel(level)
	wash:SetAlpha(LIGHT.wash)
	local fill = wash:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetTexture(SOLID)
	K.Kind(button, fill)
end

-- A cell's marks, in build order:
--   { key, filter, spec (Kit.Maker's), corner, x (from the health bar's corner), lift (levels over the
--     container), filters (candidate filters), light (it lights the cell), seat (which of your seats) }
local function Marks(room, seats)
	local heal = { size = room.mark, plain = true, mine = true, foot = room.hair, through = true }
	local after = { size = room.mark, plain = true, harm = true, through = true }
	local harm = { size = room.harm, harm = true, through = true }
	local marks = {}
	for i, seat in ipairs(seats) do
		if i > room.seats then break end
		local x = room.ends + (i - 1) * (room.mark + room.gap)
		-- A spell's lockout: any debuff of yours on them lasting no longer than the lockout. The game can't match a
		-- friend's debuff by spell ID.
		if seat.after then
			marks[#marks + 1] = { key = seat.key .. "-after", filter = "HARMFUL|PLAYER", spec = after, corner = "BOTTOMLEFT", x = x,
				lift = 0, filters = { maxDuration = seat.after } }
		end
		marks[#marks + 1] = { key = seat.key, filter = "HELPFUL|PLAYER", spec = heal, corner = "BOTTOMLEFT", x = x, lift = OVER,
			filters = { includeSpellIDs = seat.spells }, seat = i }
	end
	-- Any debuff. Above it, one you can remove (the game checks that: "RAID" in the filter).
	marks[#marks + 1] = { key = "harm", filter = "HARMFUL", spec = harm, corner = "BOTTOMRIGHT", x = -room.ends, lift = 0 }
	marks[#marks + 1] = { key = "cure", filter = "HARMFUL|RAID", spec = harm, corner = "BOTTOMRIGHT", x = -room.ends, lift = OVER,
		light = true }
	return marks
end

local function Make(mark, b, level, cell, bar, room)
	pcall(b.SetFrameLevel, b, level + 1 + mark.lift)   -- set before its pieces exist, so they sit above it
	K.Maker(mark.spec)(b)
	b:ClearAllPoints()
	b:SetPoint(mark.corner, bar, mark.corner, mark.x, room.foot)
	if mark.light then Light(b, cell) end
end

local function Build(key, unit, button, bar, room, seats, into)
	local c = K.Container(button, { point = "BOTTOMLEFT", across = "Right", up = "Up" })
	c:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	c:SetSize(1, 1)
	c:SetFrameLevel(button:GetFrameLevel() + LEVEL)
	local level = c:GetFrameLevel()
	for _, mark in ipairs(Marks(room, seats)) do
		K.AddSlot(c, mark.key, mark.filter, function(b) Make(mark, b, level, button, bar, room) end, mark.filters)
	end
	(into or cells)[key] = { c = c, unit = unit, button = button, bar = bar, index = tonumber(key:match("^party(%d)$")) }
end

local function BuildAll()
	local room = frames:GridRoom()
	local seats = ns.Heals and ns.Heals[UnitClassBase("player")] or {}
	frames:EachCell(function(key, unit, button, bar)
		if not cells[key] then Build(key, unit, button, bar, room, seats) end
	end)
end

-- What a sample member has on, by party index: which of your seats are lit (fraction of time left;
-- `count` on a seat is its stack size), a debuff's type, and whether you could remove it.
local SAMPLE = {
	{ seats = { 0.8, 0.35, 0.6 }, count = { [3] = 3 }, harm = "None" },
	{ seats = {} },
	{ seats = { false, 0.5 }, harm = "Poison", cure = true },
	{ seats = { 0.25, false, false, 0.9 } },
}

-- A stand-in that records what the game's aura button would be given, so the recipe builds exactly what it
-- builds on the game's.
local function Button(parent)
	local b = CreateFrame("Frame", nil, parent)
	b.kinds, b.shown = {}, {}
	function b:SetIcon(texture) self.icon = texture end
	function b:SetDurationCooldown(cooldown) self.cooldown = cooldown end
	function b:SetDurationText(text) self.time = text end
	function b:SetDurationBar(bar) self.bar = bar end
	function b:SetApplicationCount(text) self.count = text end
	function b:AddDispelTypeTexture(texture, options) self.kinds[#self.kinds + 1] = { texture, options } end
	function b:AddAuraShownAnimation(group) self.shown[#self.shown + 1] = group end
	function b:SetCancelAuraButtons() end
	function b:SetTooltipAnchorPoint() end
	return b
end

-- A debuff icon for a stand-in: an enemy spell from your spellbook (real debuff art, any class), or none, so the
-- type's icon shows.
local harmIcon
local BANDAGED = 11196   -- Recently Bandaged, a debuff without a dispel type
local function HarmIcon()
	if harmIcon == nil then
		harmIcon = false
		local bank = Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if info and not info.isGuild and not info.offSpecID then
				for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
					if item and item.spellID and item.iconID and not item.isPassive and C_Spell.IsSpellHarmful(item.spellID) then
						harmIcon = item.iconID
						return harmIcon
					end
				end
			end
		end
	end
	return harmIcon
end

-- Gives a stand-in what the game would give the real mark: its icon, time left (0 to 1), count and debuff type
-- (`kind`). Then plays its on-show animation.
local function Tell(b, picture, left, count, kind)
	if b.icon and picture then b.icon:SetTexture(picture) end
	if b.bar then b.bar:SetValue(left or 1) end
	if b.count then b.count:SetText(count and tostring(count) or "") end
	for _, entry in ipairs(b.kinds) do
		local texture, options = entry[1], entry[2]
		local color = options.customDispelColorMap and (options.customDispelColorMap[kind] or options.customDispelColorMap.None)
		if color then texture:SetVertexColor(color.r, color.g, color.b, 1) end
		texture:Show()
	end
	for _, group in ipairs(b.shown) do group:Play() end
end

-- One stand-in on `holder` for `mark`, if the sample member's `plan` has a buff or debuff for it.
local function StandIn(holder, level, mark, plan, cell, room, seats)
	local left = mark.seat and plan.seats[mark.seat]
	local harm = plan.harm and ((mark.key == "cure" and plan.cure) or (mark.key == "harm" and not plan.cure))
	if not (left or harm) then return end
	local b = Button(holder)
	Make(mark, b, level, cell.button, cell.bar, room)
	if left then
		local first
		for id in pairs(seats[mark.seat].spells) do
			if not first or id < first then first = id end
		end
		Tell(b, C_Spell.GetSpellTexture(first), left, plan.count and plan.count[mark.seat])
	else
		-- "None" has no icon, and SetAuraDispelTypeIcon errors on it.
		local picture = HarmIcon() or plan.harm == "None" and C_Spell.GetSpellTexture(BANDAGED) or nil
		Tell(b, picture, nil, nil, plan.harm)
		if not picture and b.icon then AuraUtil.SetAuraDispelTypeIcon(b.icon, plan.harm) end
	end
end

-- A sample member's stand-ins, one for each mark in its plan. Each is made separately, so an error in one doesn't
-- stop the rest. The holder is kept either way and never rebuilt.
local function Stand(cell, room, seats)
	local plan = cell.plan or SAMPLE[cell.index] or SAMPLE[2]
	local button = cell.button
	local holder = CreateFrame("Frame", nil, button)
	holder:SetAllPoints(button)
	holder:SetFrameLevel(button:GetFrameLevel() + LEVEL)
	local level = holder:GetFrameLevel()
	for _, mark in ipairs(Marks(room, seats)) do
		ns.Try(StandIn, holder, level, mark, plan, cell, room, seats)
	end
	return holder
end

-- The same stand-ins, for the party's icon rows (Plates.lua).
G.Button, G.Tell, G.HarmIcon = Button, Tell, HarmIcon

-- Stand-ins show on every cell holding a sample member, and nowhere else. They're built out of combat (a cell is
-- a secure button) but can show and hide any time.
local function Sample()
	local on = G.On() and frames.Sampling ~= nil and frames:Sampling()
	local room, seats
	for _, cell in pairs(cells) do
		local show = on and cell.index ~= nil and not UnitExists(cell.unit)
		if show and not cell.sample and not InCombatLockdown() then
			room = room or frames:GridRoom()
			seats = seats or (ns.Heals and ns.Heals[UnitClassBase("player")] or {})
			cell.sample = Stand(cell, room, seats)
		end
		if cell.sample then cell.sample:SetShown(show and true or false) end
	end
end

-- ShyFrames' raid cells get the same marks. The game decides who is in a cell, so its marks are set again whenever
-- that changes, and after combat.
local raid = {}            -- key -> { c, unit, button, bar, live, plan, sample, stands = { plan -> holder } }
local raidDue = false

function G.RaidOn()
	return frames ~= nil and T.db.frames and frames.RaidOn ~= nil and frames:RaidOn() and true or false
end

local function RaidCells()
	raidDue = false
	for _, cell in pairs(raid) do cell.live = false end
	local room, seats
	if G.RaidOn() then
		room = frames:RaidRoom()
		seats = ns.Heals and ns.Heals[UnitClassBase("player")] or {}
		frames:EachRaidCell(function(key, unit, button, bar)
			local cell = raid[key]
			if not cell then
				Build(key, unit, button, bar, room, seats, raid)
				cell = raid[key]
				cell.stands = {}
			end
			cell.unit, cell.live = unit, true
			-- A lower cell has smaller marks. They hang from the bar's corners, so they stay in its foot.
			local scale = room.scale or 1
			if cell.scale ~= scale then
				cell.scale = scale
				cell.c:SetScale(scale)
				for _, stand in pairs(cell.stands) do stand:SetScale(scale) end
			end
		end)
	end
	for key, cell in pairs(raid) do
		K.Watch(cell.c, cell.unit, cell.live and cell.unit ~= nil)
		local sample = cell.live and cell.unit == nil and frames:RaidSample(key)
		local plan = sample and sample.marks or nil
		local stand = plan and cell.stands[plan]
		if plan and not stand then
			cell.plan = plan
			stand = Stand(cell, room, seats)
			stand:SetScale(cell.scale)
			cell.stands[plan] = stand
		end
		if cell.sample and cell.sample ~= stand then cell.sample:Hide() end
		cell.sample = stand or nil
		if stand then stand:Show() end
	end
end

local function RaidDue()
	ns.WhenFree("grid-raid", RaidCells)
end
function G.RaidApply()
	if raidDue or not (frames and frames.EachRaidCell) then return end
	raidDue = true
	C_Timer.After(0, RaidDue)
end

-- The raid changed, so a cell in the same seat may hold someone else now. Only those are reread.
local function RaidSeats()
	for _, cell in pairs(raid) do
		if cell.live and cell.unit then
			local guid = UnitGUID(cell.unit)
			local known = not issecretvalue(guid)
			if not known or guid ~= cell.guid then
				cell.guid = known and guid or nil
				ns.Try(cell.c.UpdateAllAuras, cell.c)
			end
		end
	end
end

-- A raid cell's container and what it was told, for tests.
function G.RaidCell(key)
	return raid[key]
end

-- Builds the test party's stand-ins ahead of time, hidden, after the frames. The first time you arrange the
-- screen, they only need showing.
local function Ahead()
	if not G.On() or InCombatLockdown() then return end
	local room, seats
	for _, cell in pairs(cells) do
		if cell.index and not cell.sample then
			room = room or frames:GridRoom()
			seats = seats or (ns.Heals and ns.Heals[UnitClassBase("player")] or {})
			cell.sample = Stand(cell, room, seats)
			cell.sample:Hide()
		end
	end
	if room then Sample() end   -- show them now if the test party is already up
end

local function Applied()
	local on = G.On()
	if on and not next(cells) then
		BuildAll()
		if frames.Later then frames:Later("buffs grid stand-ins", function() ns.WhenFree("grid ahead", Ahead) end) end
	end
	for _, cell in pairs(cells) do K.Watch(cell.c, cell.unit, on) end
	Sample()
	if on ~= was then
		was = on
		-- Turns the cells' icon rows and reminders off for the grid, or back on.
		ns.Plates.Apply()
		ns.Missing.Apply()
	end
end

function G.Apply()
	if not frames then return end
	ns.WhenFree("grid", Applied)
end

-- A cell's container and what it was told, for tests: { c, unit, button, bar, index, sample }.
function G.Cell(key)
	return cells[key]
end

function G.Start()
	frames = Shy.addons.Frames
	if not (frames and frames.EachCell and frames.Grid) then
		frames = nil
		return
	end
	-- The frames were laid out again, so the party may have switched into or out of grid mode. `whose` says which
	-- cells: "party", "raid", or nil for both. Only those are redone.
	Shy:On("SHY_FRAMES_FIT", function(whose)
		if whose ~= "raid" then G.Apply() end
		if whose ~= "party" then G.RaidApply() end
	end)
	Shy:On("SHY_FRAMES_CELL", G.RaidApply)
	-- A seat may hold someone else now. The game refreshes on aura events, not on this.
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:SetScript("OnEvent", function()
		for _, cell in pairs(cells) do ns.Try(cell.c.UpdateAllAuras, cell.c) end
		RaidSeats()
		Sample()   -- a sample member's seat may belong to a real player now, or be empty
	end)
end
