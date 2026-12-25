-- Spots rares and watched spawns from nameplates, mouseover, targets, group targets, monster chat, vignettes and
-- group messages. Every read checks for secret values first.

local _, ns = ...
local T, D = ns.T, ns.Data

local Detect = {}
ns.Detect = Detect

local cooldowns = {}       -- npcID -> { at, guid } of its last alert
local activePlates = {}    -- unitToken ("nameplate3") -> { id, name, quest, marker } of a rare or quest creature
Detect.plates = activePlates

local EVENTS = {
	"NAME_PLATE_UNIT_ADDED",
	"NAME_PLATE_UNIT_REMOVED",
	"UPDATE_MOUSEOVER_UNIT",
	"PLAYER_TARGET_CHANGED",
	"UNIT_TARGET",
	"CHAT_MSG_MONSTER_YELL",
	"CHAT_MSG_MONSTER_EMOTE",
	"CHAT_MSG_MONSTER_SAY",
	"VIGNETTES_UPDATED",
}

local function CreatureIdFromGuid(guid)
	if not guid or issecretvalue(guid) or type(guid) ~= "string" then return nil end
	local kind, id = guid:match("^([^%-]+)%-[^%-]*%-[^%-]*%-[^%-]*%-[^%-]*%-(%d+)")
	if kind == "Creature" or kind == "Vehicle" then
		return tonumber(id)
	end
	return nil
end
Detect.CreatureID = CreatureIdFromGuid

local function ShouldAlert(c)
	if not c or T.asleep then return false end
	if T:Muted(c.id) then return false end
	local isQuest = ns.watchedById[c.id] ~= nil or c.kind == "quest" or c.kind == "starter"
	if isQuest then
		return T.db.quests ~= false
	end
	if not D.HostileToPlayer(c) then return false end
	return T.db.rares ~= false
end

local function DefaultMarker(c)
	if c.marker then return c.marker end
	local wanted = ns.WantedMarker(c.id, c.name)
	if wanted then return wanted end
	if c.kind == "quest" or c.kind == "starter" then return 5 end   -- Moon for quest spawns
	return 8                                                        -- Skull for rares
end

-- Alerts you to creature `c` unless it's muted, turned off or alerted a moment ago. Returns whether it did.
-- opts: { unit, guid, source, map, x, y, sender, remote, force }
--   source   a key of SOURCE_WORDS in Head.lua
--   map, x, y   where it is. Without them, your own position
--   remote   a group member sent it, so it isn't sent on
--   force    alerts even if it's muted, turned off or on cooldown
function Detect.Trigger(c, opts)
	opts = opts or {}
	if not c or T.asleep then return false end
	if not opts.force and not ShouldAlert(c) then return false end

	local now = GetTime()
	local prev = cooldowns[c.id]
	local wait = (T.db and T.db.cooldown) or 120
	if not opts.force and prev then
		-- Another GUID means another spawn of the same creature, so that one alerts right away.
		local sameGuid = opts.guid and prev.guid and opts.guid == prev.guid
		if (now - prev.at) < wait and (sameGuid or not opts.guid or not prev.guid) then
			return false
		end
	end
	-- A sample only shows in the head. It isn't saved, sent to your group or passed to other addons.
	local sample = opts.source == "test"
	if not sample then cooldowns[c.id] = { at = now, guid = opts.guid } end

	local map, hx, hy = Shy.HereOn()
	local sx = opts.x or hx
	local sy = opts.y or hy
	local smap = opts.map or map
	local watched = ns.watchedById[c.id]
	local kind = (watched and (watched.kind or "quest")) or c.kind or "rare"

	local entry = {
		id = c.id,
		name = (watched and watched.name) or c.name,
		kind = kind,
		minLevel = (watched and watched.minLevel) or c.minLevel or 0,
		maxLevel = (watched and watched.maxLevel) or c.maxLevel or 0,
		rank = (watched and watched.rank) or c.rank or (kind == "rare" and 4 or 0),
		display = (watched and watched.display) or c.display,
		drops = c.drops or (D.Creature(c.id) and D.Creature(c.id).drops) or nil,
		quest = watched and watched.quest or c.quest,
		item = watched and watched.item or c.item,
		why = watched and watched.why or c.why,
		marker = DefaultMarker(watched or c),
		unit = opts.unit,
		guid = opts.guid,
		source = opts.source or "seen",
		sender = opts.sender,
		remote = opts.remote or nil,
		map = smap,
		x = sx,
		y = sy,
		at = now,
		wall = time and time() or 0,
	}

	if not sample then
		ns.RecordSighting(entry)
		if not entry.remote then ns.BroadcastSighting(entry) end
	end
	if ns.HeadAlert then ns.HeadAlert(entry) end
	if ns.ArmDirty then ns.ArmDirty() end
	if not sample then Shy:Fire("SHY_SCANNER_SEEN", entry) end
	return true
end

local function InspectUnit(unit, source)
	if T.asleep or not unit or issecretvalue(unit) or type(unit) ~= "string" then return end
	local exists = UnitExists and UnitExists(unit)
	if issecretvalue(exists) or not exists then return end
	local guid = UnitGUID and UnitGUID(unit)
	local id = CreatureIdFromGuid(guid)
	if not id then return end

	local dead = UnitIsDead and UnitIsDead(unit)
	local isDead = not issecretvalue(dead) and dead == true

	local c = ns.watchedById[id] or D.Creature(id)
	if isDead then
		if c and T.db and T.db.seen and T.db.seen[id] then
			T:Seen(id).dead = true
			T.db.seen[id].dead = true
		end
		return
	end

	if c then
		Detect.Trigger(c, { unit = unit, guid = guid, source = source })
	end
end

-- One record per nameplate token, reused. Only rares and quest creatures go into activePlates, so players and other
-- creatures don't rebuild the sweep macro.
local plateRecords = {}

local function PlateAdded(unit)
	if not unit or issecretvalue(unit) or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return end
	local guid = UnitGUID and UnitGUID(unit)
	local id = CreatureIdFromGuid(guid)
	local had = activePlates[unit] ~= nil
	local listed = false
	if id then
		local dead = UnitIsDead and UnitIsDead(unit)
		local isDead = not issecretvalue(dead) and dead == true
		local watched = ns.watchedById[id]
		local rare = D.Creature(id)
		local name = UnitName and UnitName(unit)
		if issecretvalue(name) then name = nil end
		local wanted = ns.WantedMarker(id, name)
		local quest = watched ~= nil or wanted ~= nil
		if not isDead and (quest or rare) then
			local rec = plateRecords[unit]
			if not rec then
				rec = {}
				plateRecords[unit] = rec
			end
			rec.id, rec.name, rec.quest = id, name, quest
			rec.marker = wanted or (watched and DefaultMarker(watched)) or (rare and D.HostileToPlayer(rare) and 8) or nil
			activePlates[unit] = rec
			listed = true
		end
	end
	if not listed then activePlates[unit] = nil end
	if ns.PaintPlate then ns.PaintPlate(unit) end
	if (listed or had) and ns.ArmDirty then ns.ArmDirty() end
	InspectUnit(unit, "nameplate")
end

local function PlateRemoved(unit)
	if not unit or issecretvalue(unit) or type(unit) ~= "string" then return end
	if activePlates[unit] then
		activePlates[unit] = nil
		if ns.ArmDirty then ns.ArmDirty() end
	end
	if ns.ClearPlate then ns.ClearPlate(unit) end
end

local function CheckMonsterChat(sender, kind)
	if T.asleep or not sender or issecretvalue(sender) or type(sender) ~= "string" or sender == "" then return end
	local low = sender:lower()
	local map = Shy.HereOn and (Shy.HereOn()) or nil
	local c = ns.watchedByName[low] or (map and D.ByName(map)[low]) or nil
	if c then
		Detect.Trigger(c, { source = kind })
	end
end

local function CheckVignettes()
	if T.asleep or not (C_VignetteInfo and C_VignetteInfo.GetVignettes and C_VignetteInfo.GetVignetteInfo) then return end
	local guids = C_VignetteInfo.GetVignettes()
	if type(guids) ~= "table" or issecretvalue(guids) then return end
	local map = Shy.HereOn and (Shy.HereOn()) or nil
	for _, vguid in ipairs(guids) do
		if not issecretvalue(vguid) then
			local info = C_VignetteInfo.GetVignetteInfo(vguid)
			if type(info) == "table" and not issecretvalue(info) then
				local dead = info.isDead
				if not issecretvalue(dead) and not dead then
					local id = CreatureIdFromGuid(info.objectGUID)
					local c = id and (ns.watchedById[id] or D.Creature(id))
					if not c and info.name and not issecretvalue(info.name) then
						local low = info.name:lower()
						c = ns.watchedByName[low] or (map and D.ByName(map)[low])
					end
					if c then
						local vx, vy
						if map and C_VignetteInfo.GetVignettePosition then
							local pos = C_VignetteInfo.GetVignettePosition(vguid, map)
							if pos and not issecretvalue(pos) and pos.GetXY then
								vx, vy = pos:GetXY()
								if issecretvalue(vx) or issecretvalue(vy) then vx, vy = nil, nil end
							end
						end
						Detect.Trigger(c, { guid = not issecretvalue(info.objectGUID) and info.objectGUID or nil,
							source = "vignette", map = map, x = vx, y = vy })
					end
				end
			end
		end
	end
end

function Detect.Remote(id, map, x, y, kind, sender)
	local c = ns.watchedById[id] or D.Creature(id)
	if not c then return end
	local myMap = Shy.HereOn and (Shy.HereOn()) or nil
	if map and myMap and map ~= myMap then return end
	Detect.Trigger(c, { source = "party", remote = true, sender = sender, map = map, x = x, y = y })
end

function Detect.ScanVisiblePlates()
	wipe(activePlates)
	if T.asleep or not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		if not plate:IsForbidden() and plate.unitToken then
			PlateAdded(plate.unitToken)
		end
	end
end

local frame = CreateFrame("Frame")
local registered = false

local function Register(on)
	if on == registered then return end
	registered = on
	for _, ev in ipairs(EVENTS) do
		if on then
			pcall(frame.RegisterEvent, frame, ev)
		else
			pcall(frame.UnregisterEvent, frame, ev)
		end
	end
end

frame:SetScript("OnEvent", Shy.Clocked("scanner: detect", function(_, event, arg1, arg2)
	if T.asleep then return end
	if event == "NAME_PLATE_UNIT_ADDED" then
		PlateAdded(arg1)
	elseif event == "NAME_PLATE_UNIT_REMOVED" then
		PlateRemoved(arg1)
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		InspectUnit("mouseover", "mouseover")
	elseif event == "PLAYER_TARGET_CHANGED" then
		InspectUnit("target", "target")
		-- The target only changes the sweep macro's mark line, and that needs a pocket.
		if ns.ArmDirty and ns.Grid and #ns.Grid.Pocket() > 0 then ns.ArmDirty() end
	elseif event == "UNIT_TARGET" then
		if arg1 and not issecretvalue(arg1) and arg1 ~= "player" then
			if arg1 == "target" or arg1 == "pet" or arg1:match("^party%d+$") or arg1:match("^raid%d+$") then
				InspectUnit(arg1 .. "target", "group")
			end
		end
	elseif event == "CHAT_MSG_MONSTER_YELL" or event == "CHAT_MSG_MONSTER_EMOTE" or event == "CHAT_MSG_MONSTER_SAY" then
		CheckMonsterChat(arg2, "chat")
	elseif event == "VIGNETTES_UPDATED" then
		CheckVignettes()
	end
end))

Shy:On("SHY_LOGIN", function()
	if not T.asleep then
		Register(true)
		Detect.ScanVisiblePlates()
	end
end)

ns.OnSleep(function()
	Register(false)
	wipe(activePlates)
end)

ns.OnWake(function()
	Register(true)
	Detect.ScanVisiblePlates()
end)
