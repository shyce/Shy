-- Quest marks on nameplates: creatures your quests need, and the NPC your route leads to.
--
-- A "tag" describes one mark. With ShyPlates on, it draws the tag (Shy.addons.Plates:Tag). Otherwise we put a
-- texture beside the default nameplate. `lead = true` means it's the NPC you're heading for.
--
-- Nameplates can't be measured, so the texture has one anchor and a fixed size. They're also reused, so every
-- unit is checked again.

local ADDON, ns = ...
local T = ns.T
local I, D, R = ns.Index, ns.Data, ns.Route

local SIZE = 18
local GAP = 3
local LEAD = 1.3            -- scale of a lead's mark on a default nameplate
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local WHITE = { 1, 1, 1 }
local marks = setmetatable({}, { __mode = "k" })   -- plate -> mark
local placed = setmetatable({}, { __mode = "k" })  -- mark -> last placement key

-- The count on the mark: the fewest left of any objective that needs more than one.
local function Left(id)
	local least
	for _, tie in ipairs(I.Npc(id) or {}) do
		local goal = tie.goal
		if goal and not tie.done and tie.kind ~= "sells" and goal.need and goal.have and goal.need > 1 then
			local left = goal.need - goal.have
			if left > 0 and (not least or left < least) then least = left end
		end
	end
	return least
end

-- Leads

-- Returns the route's first stop if this creature is its NPC.
local function Heading(id)
	local stop = R.stops[1]
	local thing = stop and stop.thing
	if not thing or thing.id ~= id then return nil end
	if stop.kind ~= "turnin" and stop.kind ~= "pickup" and stop.kind ~= "fly" then return nil end
	-- An object can have the same ID as a creature, so match the name too.
	local npc = D.Npc(id)
	if not npc or npc.name ~= stop.who then return nil end
	-- `from` means it drops the item that starts the quest. You kill it, not talk to it.
	for _, action in ipairs(stop.actions or {}) do
		if action.from then return nil end
	end
	return stop
end

-- Returns the sign for a vendor or trainer on your route, first stop or not. `with` lists others at the same stop.
local function Errand(id)
	for _, stop in ipairs(R.stops) do
		if stop.kind == "errand" and stop.thing and ns.StopMark(stop) == stop.mark then
			local npc = D.Npc(id)
			if stop.thing.id == id and npc and npc.name == stop.who then return stop.mark end
			for _, other in ipairs(stop.with or {}) do
				if other.id == id and npc and npc.name == other.name then return stop.mark end
			end
		end
	end
end

-- Vendors your guide steps send you to sell to. PaintAll clears this, `buyers` and `named` when the route changes.
local sellers

local function Seller(id)
	if not sellers then
		sellers = {}
		for _, stop in ipairs(R.stops) do
			for _, npc in ipairs(stop.kind == "guide" and stop.view.sells or {}) do sellers[npc] = true end
		end
	end
	return sellers[id] and D.Npc(id) ~= nil
end

-- Vendors to buy a quest item from.
local buyers

local function Buyer(id)
	if not buyers then
		buyers = {}
		for _, stop in ipairs(R.stops) do
			for _, npc in ipairs(stop.kind == "guide" and stop.view.buys or {}) do buyers[npc] = true end
			if stop.seller then buyers[stop.seller] = true end
		end
	end
	return buyers[id] and D.Npc(id) ~= nil
end

-- The guide steps' targets, by name and by NPC ID if they have one.
local named

local function Named()
	if named then return named end
	named = {}
	if ns.StepTargets then
		local list, marker = ns.StepTargets()
		for _, target in ipairs(list) do
			local entry = { kind = target.kind, marker = marker[target.name], npc = target.npc }
			named[target.name] = entry
			if target.npc then named[target.npc] = entry end
		end
	end
	return named
end

-- Names can be secret in instances. Those match nothing.
local function Step(unit, id)
	local list = Named()
	if list[id] then return list[id] end
	local name = UnitName(unit)
	if issecretvalue(name) or name == nil then return nil end
	local entry = list[name]
	-- A target with an ID must match by ID.
	if entry and not entry.npc then return entry end
end

-- Tags

-- Tags are kept and shared, so an unchanged mark gets the same table and nothing is redrawn. Don't change a tag
-- after making it. Forget clears them when colors or settings change.
local kept = { goal = {}, stop = {}, sign = {}, chip = {}, room = {} }
local function Slot(of, key)
	local slot = of[key]
	if not slot then
		slot = {}
		of[key] = slot
	end
	return slot
end
local function Forget()
	for _, of in pairs(kept) do wipe(of) end
end

-- `tone` picks the picture: kill, loot and so on (KIND in Marks.lua).
local function Tag(count, tone)
	count = count and math.min(count, 99) or false
	local of = Slot(kept.goal, tone or false)
	local tag = of[count]
	if not tag then
		local base = ns.MarkTag("goal", tone)
		tag = { texture = base.texture, coords = base.coords, color = base.color, flat = base.flat,
			count = count or nil, objective = true }
		of[count] = tag
	end
	return tag
end

-- For a creature that shares its spawn with one you need (I.Blocks). Killing it makes room but doesn't count, so
-- the picture is grey with no number.
local function RoomTag(tone)
	local key = tone or false
	local tag = kept.room[key]
	if not tag then
		local whole = ns.MarkTag("goal", tone)
		local steel = ns.MARK.steel
		tag = { texture = whole.texture, coords = whole.coords, color = steel,
			flat = { texture = whole.flat.texture, coords = whole.flat.coords, color = steel } }
		kept.room[key] = tag
	end
	return tag
end

local function Tone(id)
	for _, tie in ipairs(I.Npc(id) or {}) do
		if not tie.done and tie.kind ~= "turnin" and tie.kind ~= "pickup" and tie.kind ~= "sells" then return ns.TieTone(tie) end
	end
end

local function StopTag(stop)
	local tag = kept.stop[stop.kind]
	if not tag then
		local base = ns.MarkTag(stop.kind)
		tag = { texture = base.texture, coords = base.coords, color = base.color, flat = base.flat, lead = true }
		kept.stop[stop.kind] = tag
	end
	return tag
end

-- `many` means several NPCs would do, so none of them is the lead.
local function SignTag(sign, many)
	many = many and true or false
	local of = Slot(kept.sign, sign)
	local tag = of[many]
	if not tag then
		local base = ns.MarkTag(sign)
		tag = { texture = base.texture, coords = base.coords, color = base.color, flat = base.flat, lead = not many }
		of[many] = tag
	end
	return tag
end

-- A guide target shows its raid marker. `mark` lets ShyPlates avoid showing the same marker twice.
local function ChipTag(step, count)
	local many = step.kind == "mob"
	count = many and count and math.min(count, 99) or false
	local of = Slot(Slot(kept.chip, step.marker), many)
	local tag = of[count]
	if not tag then
		tag = { texture = RAID_ICON .. step.marker, color = WHITE, mark = step.marker, count = count or nil, lead = not many }
		of[count] = tag
	end
	return tag
end

local function UnitTag(unit)
	local guid = UnitGUID(unit)
	if issecretvalue(guid) then return nil end
	local id = ns.Hover.CreatureID(guid)
	if not id then return nil end            -- a player or pet
	local stop = Heading(id)
	if stop then return StopTag(stop) end
	local sign = Errand(id) or (Seller(id) and "sell") or (Buyer(id) and "buy")
	if sign then return SignTag(sign) end
	local step = Step(unit, id)
	if step then return ChipTag(step, Left(id)) end
	local mark = I.Mark(id)
	if mark == "goal" then return Tag(Left(id), Tone(id)) end
	-- Quest givers are left out: the game already marks them.
	if mark ~= "turnin" and mark ~= "pickup" and I.Sells(id) then return SignTag("buy", true) end
	if mark ~= "turnin" and mark ~= "pickup" then
		local _, tie = I.Blocks(id)
		if tie then return RoomTag(ns.TieTone(tie)) end
	end
	if mark ~= nil then return nil end
	local related = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
	if not issecretvalue(related) and related == true then return Tag() end
end
ns.UnitTag = UnitTag

-- Whether the other quest addon marks this unit too (Yield.lua).
local function Theirs(unit)
	return ns.Yield ~= nil and ns.Yield.To("plates", unit)
end

-- Returns the tag to show, or nil, and whether the other addon's icon is there too. If it is, we leave objectives
-- to that addon and only mark the NPCs you're sent to.
local function Wanted(unit)
	if not T.db.plates.on then return nil end
	local tag = UnitTag(unit)
	local theirs = tag ~= nil and Theirs(unit)
	if theirs and tag.objective then return nil end
	return tag, theirs
end

-- Default nameplates

-- `beside` means the other addon's icon is on the left, so ours goes on the right.
local function Place(plate, mark, grown, beside)
	local where, size = T.db.plates.where, SIZE * T.db.plates.size * grown
	if beside and where == "left" then where = "right" end
	local key = where .. size
	if placed[mark] == key then return end
	placed[mark] = key
	mark:SetSize(size, size)
	mark:ClearAllPoints()
	if where == "above" then
		mark:SetPoint("BOTTOM", plate, "TOP", 0, GAP)
	elseif where == "right" then
		mark:SetPoint("LEFT", plate, "RIGHT", GAP, 0)
	else
		mark:SetPoint("RIGHT", plate, "LEFT", -GAP, 0)
	end
end

local function Picture(texture, file, coords, color)
	Shy.UI.Mipped(texture, file)
	if coords then texture:SetTexCoord(unpack(coords)) else texture:SetTexCoord(0, 1, 0, 1) end
	texture:SetVertexColor(color[1], color[2], color[3])
end

local function Hide(mark)
	if not mark or mark.tag == nil then return end
	mark.tag = nil
	mark:Hide()
end

local function Paint(unit)
	if issecretvalue(unit) or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return end
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	if not plate or plate:IsForbidden() then return end
	local tag, beside = Wanted(unit)
	local mark = marks[plate]
	-- True when ShyPlates draws this plate. A nil tag clears its mark.
	local plates = Shy.addons.Plates
	if (plates and plates.Tag and plates:Tag(plate, tag)) or not tag then
		Hide(mark)
		return
	end
	if not mark then
		mark = plate:CreateTexture(nil, "OVERLAY")
		marks[plate] = mark
	end
	Place(plate, mark, tag.lead and LEAD or 1, beside)
	if mark.tag == tag then return end
	mark.tag = tag
	Picture(mark, tag.texture, tag.coords, tag.color)
	mark:Show()
end

local function Clear(unit)
	if issecretvalue(unit) or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return end
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	Hide(plate and marks[plate])
end

local function PaintAll()
	named, sellers, buyers = nil, nil, nil
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		if not plate:IsForbidden() then
			local unit = plate.unitToken
			if unit then Paint(unit) end
		end
	end
end
ns.ApplyPlates = PaintAll

Shy:On("SHY_LOGIN", function()
	local events = CreateFrame("Frame")
	events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	events:SetScript("OnEvent", function(_, event, unit)
		if event == "NAME_PLATE_UNIT_ADDED" then Paint(unit) else Clear(unit) end
	end)
	ns.OnApply(function()
		Forget()
		PaintAll()
	end)
	-- Repaint when the route changed, or when only its first NPC did. `changes.same` means a rebuild changed nothing.
	local headed
	ns.OnRoute(function(rebuilt, changes)
		local stop = R.stops[1]
		local now = stop and stop.thing or nil
		if (rebuilt and not (changes and changes.same)) or now ~= headed then PaintAll() end
		headed = now
	end, true)
	Shy:On("SHY_NAMEPLATE", Paint)
	Shy:On("SHY_NAMEPLATES", PaintAll)
	Shy:On("SHY_THEME", function()
		Forget()
		PaintAll()
	end)
end)
