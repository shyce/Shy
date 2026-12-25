-- The sweep button (ShyScannerScan): a hidden secure button you can bind a key to. Its macro marks unmarked quest mobs
-- and rares with a nameplate, then targets the creatures in your pocket by exact name.
--
-- The macro never uses /cleartarget, and every /tm has an [exists,nodead] condition. So with nothing around you keep
-- your target and get no errors. It can't change in combat, so changes wait until combat ends.

local _, ns = ...
local T, Grid, Detect = ns.T, ns.Grid, ns.Detect

local Arm = {}
ns.Arm = Arm

BINDING_HEADER_SHYSCANNER = "ShyScanner"
_G["BINDING_NAME_CLICK ShyScannerScan:LeftButton"] = "Sweep nearby spawns and mark quest mobs"

local MACRO_LIMIT = 245          -- under the 255-byte button macro cap, with a margin
local QUEST_MARKERS = { 8, 7, 6, 4, 3, 2, 1 }

local scanBtn
local dirty = false
local lastMacro = ""

local function CanAutoMark()
	if T.asleep or not (T.db and T.db.autoMark) then return false end
	if IsInGroup and IsInGroup() and not T.db.markInGroup then return false end
	return true
end
Arm.CanAutoMark = CanAutoMark

local function HasLiveTarget()
	if not UnitExists then return false end
	local ex = UnitExists("target")
	if issecretvalue(ex) or not ex then return false end
	if UnitIsDead then
		local dead = UnitIsDead("target")
		if not issecretvalue(dead) and dead then return false end
	end
	return true
end

local function IsUnmarkedPlate(unit)
	if not GetRaidTargetIndex then return true end
	local idx = GetRaidTargetIndex(unit)
	if issecretvalue(idx) then return false end
	return idx == nil
end

-- Macro lines that mark unmarked quest mobs and rares with a nameplate, at most `limit` bytes (default 140), or nil.
-- "~8" does nothing if the mob has any marker, and "!8" if it has that one. reserveMarker is a marker not to use.
function Arm.MarkLines(limit, reserveMarker)
	if not CanAutoMark() then return nil end
	local budget = limit or 140
	local out, length = {}, 0
	local used = {}
	if reserveMarker then used[reserveMarker] = true end
	local fallbackIdx = 1
	for unit, info in pairs(Detect.plates) do
		-- info.marker is nil for a rare that's friendly to you.
		if (info.quest or (info.marker and T.db.rares and not T:Muted(info.id))) and IsUnmarkedPlate(unit) then
			local m = ns.WantedMarker(info.id, info.name) or info.marker
			if not m or used[m] then
				while fallbackIdx <= #QUEST_MARKERS and used[QUEST_MARKERS[fallbackIdx]] do
					fallbackIdx = fallbackIdx + 1
				end
				m = QUEST_MARKERS[fallbackIdx] or 8
			end
			local line = ("/tm [@%s,exists,nodead] ~%d"):format(unit, m)
			local add = (#out > 0 and 1 or 0) + #line
			if length + add > budget then break end
			used[m] = true
			out[#out + 1] = line
			length = length + add
		end
	end
	return #out > 0 and table.concat(out, "\n") or nil
end

local function BuildMacro()
	if T.asleep then return "" end
	local lines = {}
	local length = 0
	local function TryAdd(line)
		local add = (#lines > 0 and 1 or 0) + #line
		if length + add > MACRO_LIMIT then return false end
		lines[#lines + 1] = line
		length = length + add
		return true
	end

	local marking = CanAutoMark()
	local markBlock = marking and Arm.MarkLines(150) or nil
	if markBlock then
		TryAdd(markBlock)
	end

	local pocket = Grid.Pocket()
	local noTarget = not HasLiveTarget()
	local markFound = nil
	for i = 1, math.min(5, #pocket) do
		local c = pocket[i].creature
		if c and c.name and c.name ~= "" then
			if not TryAdd("/targetexact " .. c.name) then break end
			if not markFound then
				markFound = c.marker or (pocket[i].quest and 5 or 8)
			end
		end
	end

	-- Only without a live target, or the mark could land on the mob you're already fighting.
	if marking and noTarget and markFound and #pocket > 0 then
		TryAdd(("/tm [@target,exists,nodead] !%d"):format(markFound))
	end

	return table.concat(lines, "\n")
end
Arm.BuildMacro = BuildMacro

local function EnsureSecure()
	if scanBtn or InCombatLockdown() then return end
	scanBtn = CreateFrame("Button", "ShyScannerScan", UIParent, "SecureActionButtonTemplate")
	scanBtn:SetSize(1, 1)
	scanBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
	scanBtn:RegisterForClicks("AnyUp", "AnyDown")
	scanBtn:SetAttribute("type", "macro")
	scanBtn:SetAttribute("macrotext", "")
end

function Arm.Refresh()
	if InCombatLockdown() then
		dirty = true
		return
	end
	EnsureSecure()
	if not scanBtn then return end
	dirty = false
	local macro = BuildMacro()
	if macro ~= lastMacro then
		lastMacro = macro
		scanBtn:SetAttribute("macrotext", macro)
		Shy:Fire("SHY_SCANNER_MARKS")
	end
end

ns.ArmDirty = Arm.Refresh

function Arm.Button()
	return scanBtn
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if dirty or not scanBtn then Arm.Refresh() end
	elseif event == "GROUP_ROSTER_UPDATE" or event == "RAID_TARGET_UPDATE" then
		Arm.Refresh()
	end
end)

Shy:On("SHY_LOGIN", function()
	EnsureSecure()
	for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "RAID_TARGET_UPDATE" }) do
		events:RegisterEvent(ev)
	end
	Arm.Refresh()
end)

ns.OnApply(Arm.Refresh)
ns.OnSleep(Arm.Refresh)
ns.OnWake(Arm.Refresh)
