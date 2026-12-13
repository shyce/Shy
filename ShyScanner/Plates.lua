-- Rare emblems on nameplates. Uses ShyPlates' :Tag interface when ShyPlates is running (yielding whenever
-- ShyQuest already owns the plate's tag), or draws a single anchored rare emblem on default nameplates.

local _, ns = ...
local T, D, Detect = ns.T, ns.Data, ns.Detect
local UI = Shy.UI

local Plates = {}
ns.Plates = Plates

local SIZE = 18
local GAP = 4
local RARE_COLOR = { 1.0, 0.72, 0.24 }
local marks = setmetatable({}, { __mode = "k" })   -- default plate -> texture
local ourPlates = setmetatable({}, { __mode = "k" }) -- plate -> true when ShyScanner gave ShyPlates its tag
local rareTag

local function RareTag()
	if rareTag then return rareTag end
	local file = (Shy.Art and Shy.Art.File and Shy.Art.File("rare")) or T.icon
	rareTag = {
		texture = file,
		color = RARE_COLOR,
		lead = true,
		scanner = true,
		flat = { texture = file, color = RARE_COLOR },
	}
	return rareTag
end

local function QuestOwnsPlate(unit)
	local quest = Shy.addons.Quest
	if quest and quest.UnitTag then
		return quest:UnitTag(unit) ~= nil
	end
	return false
end

local function HideOwn(plate)
	local m = plate and marks[plate]
	if m then m:Hide() end
end

function Plates.Paint(unit)
	if not unit or issecretvalue(unit) or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return end
	local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
	if not plate or plate:IsForbidden() then return end

	local guid = UnitGUID and UnitGUID(unit)
	local id = Detect.CreatureID(guid)
	local rare = (not T.asleep and T.db and T.db.plates and id and D.Creature(id)) or nil
	if rare and (T:Muted(id) or not D.HostileToPlayer(rare)) then rare = nil end

	-- Yield to ShyQuest whenever the creature is an active quest objective or guide target.
	local quest = Shy.addons.Quest
	local hasQuestMark = quest ~= nil and ns.watchedById[id] ~= nil
	if hasQuestMark or QuestOwnsPlate(unit) then rare = nil end

	local shyPlates = Shy.addons.Plates
	if shyPlates and shyPlates.Tag then
		HideOwn(plate)
		if rare then
			ourPlates[plate] = true
			shyPlates:Tag(plate, RareTag())
		elseif ourPlates[plate] then
			ourPlates[plate] = nil
			shyPlates:Tag(plate, nil)
		end
		return
	end

	if not rare then
		HideOwn(plate)
		return
	end

	local m = marks[plate]
	if not m then
		m = plate:CreateTexture(nil, "OVERLAY")
		m:SetSize(SIZE, SIZE)
		m:SetPoint("RIGHT", plate, "LEFT", -GAP, 0)
		marks[plate] = m
	end
	local tag = RareTag()
	UI.Mipped(m, tag.texture)
	m:SetVertexColor(tag.color[1], tag.color[2], tag.color[3])
	m:Show()
end
ns.PaintPlate = Plates.Paint

function Plates.Clear(unit)
	if not unit or issecretvalue(unit) or type(unit) ~= "string" then return end
	local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
	if plate then
		ourPlates[plate] = nil
		HideOwn(plate)
	end
end
ns.ClearPlate = Plates.Clear

function Plates.RefreshAll()
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		if not plate:IsForbidden() and plate.unitToken then
			Plates.Paint(plate.unitToken)
		end
	end
end
ns.RefreshPlates = Plates.RefreshAll

Shy:On("SHY_LOGIN", function()
	Shy:On("SHY_NAMEPLATE", Plates.Paint)
	Shy:On("SHY_NAMEPLATES", Plates.RefreshAll)
end)

ns.OnApply(Plates.RefreshAll)
ns.OnSleep(function()
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	local shyPlates = Shy.addons.Plates
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		if not plate:IsForbidden() then
			HideOwn(plate)
			if ourPlates[plate] and shyPlates and shyPlates.Tag then
				ourPlates[plate] = nil
				shyPlates:Tag(plate, nil)
			end
		end
	end
end)
ns.OnWake(Plates.RefreshAll)
