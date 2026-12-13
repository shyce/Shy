-- Invisible keybindable secure scan button and nearby quest mob auto-marker ("ShyScannerScan").
--
-- Zero floating HUD boxes: ShyScanner never puts anything on screen until a creature is actually spotted (in the
-- Core Head). Out of combat, ShyScannerScan stays silently armed with conditional nameplate raid-markers (~) for
-- visible unmarked quest mobs and rares plus /targetexact for watched elusive quest spawns in your current pocket,
-- and exposes Arm.MarkLines(limit) so ShyQuest's target buttons can auto-mark nearby quest mobs on any click too.
--
-- Never calls /cleartarget and never runs /tm without an explicit [@unit,exists,nodead] conditional, so pressing
-- your target or sweep key when nothing is around leaves your target alone and never triggers error spam.

local _, ns = ...
local T, Grid, Detect = ns.T, ns.Grid, ns.Detect

local Arm = {}
ns.Arm = Arm

BINDING_HEADER_SHYSCANNER = "ShyScanner"
_G["BINDING_NAME_CLICK ShyScannerScan:LeftButton"] = "Sweep nearby spawns and mark quest mobs"

local MACRO_LIMIT = 245          -- safe margin below WoW's 255-byte button macro cap where enforced
local QUEST_MARKERS = { 8, 7, 6, 4, 3, 2, 1 }

local scanBtn                    -- global SecureActionButtonTemplate ("ShyScannerScan")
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

-- Conditional `/tm [@nameplateN,exists,nodead] ~M` lines for visible unmarked quest mobs and rares within `limit` bytes.
function Arm.MarkLines(limit, reserveMarker)
	if not CanAutoMark() then return nil end
	local budget = limit or 140
	local out, length = {}, 0
	local used = {}
	if reserveMarker then used[reserveMarker] = true end
	local fallbackIdx = 1
	for unit, info in pairs(Detect.plates) do
		if (info.quest or (info.rare and T.db.rares)) and IsUnmarkedPlate(unit) then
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

-- Compiles the proximity sweep + nearby nameplate auto-mark macro within budget.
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

	-- Only mark [@target] when we started with no live target, so an existing fight target is never mis-marked.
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
ns.PocketUpdated = Arm.Refresh
ns.PocketDistanceUpdated = function() end

function Arm.Button()
	return scanBtn
end

function Arm.Macro()
	return lastMacro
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
