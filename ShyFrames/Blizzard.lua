-- Hides the default unit frames with Frame:SetRolesets("alwaysBlocked") and keeps each frame's tags to restore.
-- Hide or SetPoint on these frames would taint Edit Mode. SetRolesets is protected, so it runs out of combat only.
-- "alwaysBlocked" is an engine name not found in Blizzard's Lua, so IsRolesetFiltered() confirms it afterwards.

local ADDON, ns = ...
local T = ns.T

local B = {}
ns.Blizzard = B

local BLOCKED = "alwaysBlocked"
-- Unit switch -> the default frame it replaces. PetFrame is listed in case Edit Mode detached it from PlayerFrame.
local FRAMES = { player = "PlayerFrame", pet = "PetFrame", target = "TargetFrame", focus = "FocusFrame", party = "PartyFrame",
	boss = "BossTargetFrameContainer" }

local RAID = "CompactRaidFrameContainer"

local own = {}      -- frame name -> its rolesets before we blocked it (false for none)
local refused       -- the engine didn't filter them: don't retry this session
local left          -- the game's raid frames were handed back for good (Shy.Leave)

local LAYOUT_CVAR = "pvpFramesDisplayOnlyHealerPowerBars"

-- Blizzard sizes the raid container by its visible groups (CompactRaidFrameContainerMixin:GetBounds). A roster change while it was
-- blocked found none and left an invalid size, so the groups have no position. CompactUnitFrameProfiles lays the raid frames out
-- again, untainted, when one of its CVars changes. Any of them does it. This one is switched and set back at once.
local function LayoutRaid()
	local value = C_CVar.GetCVar(LAYOUT_CVAR)
	if value == nil then return end
	C_CVar.SetCVar(LAYOUT_CVAR, value == "1" and "0" or "1")
	C_CVar.SetCVar(LAYOUT_CVAR, value)
end

-- SetRolesets makes the frame visible, and OnShow of the frame and its children then runs tainted by our call. The raid buttons
-- test UnitInRange there (CompactUnitFrame_UpdateInRange), which is secret for tainted code. So the frame is hidden while its tags
-- change, and SecureStateDriverManager shows it again: its OnAttributeChanged calls Show untainted. Out of combat only.
local function Restore(name)
	local frame = _G[name]
	local shown = frame:IsShown() and frame:IsRolesetFiltered()
	if shown then RegisterStateDriver(frame, "visibility", "hide") end
	frame:SetRolesets(own[name] or nil)
	own[name] = nil
	if shown then
		RegisterStateDriver(frame, "visibility", "show")
		UnregisterStateDriver(frame, "visibility")
		if name == RAID then LayoutRaid() end
	end
end

local function StandDown(name)
	local frame = _G[name]
	local tags = frame:GetRolesetNames()
	-- A frame with no tags returns "roleless".
	own[name] = (#tags > 0 and tags[1] ~= "roleless") and table.concat(tags, ",") or false
	frame:SetRolesets(BLOCKED)
	-- Only a shown frame can confirm the engine filters it.
	if frame:IsShown() and not frame:IsRolesetFiltered() then return false end
	return true
end

-- The game's raid frames hide only while ours are on (T.db.raid.on), whatever hideBlizzard says.
-- Its raid tools at the screen edge stay, since we have none. If the engine refuses, the raid stays the game's.
local function SyncRaid()
	local frame = _G[RAID]
	if not frame then return end
	local want = T.db.raid.on == "ours" and not left
	if want and own[RAID] == nil then
		if refused or not StandDown(RAID) then
			if own[RAID] ~= nil then Restore(RAID) end
			T.db.raid.on = "game"
			T:Print("couldn't hide the game's raid frames, so you'll keep using them.")
			T:Apply()
			if ns.RefreshOptions then ns.RefreshOptions() end
		end
	elseif not want and own[RAID] ~= nil then
		Restore(RAID)
	end
end

local function Sync()
	SyncRaid()
	for unit, name in pairs(FRAMES) do
		local want = T.db.hideBlizzard and T.db.units[unit] and not refused
		if want and own[name] == nil then
			if not StandDown(name) then
				refused = true
				for stood in pairs(own) do Restore(stood) end
				T:Print("couldn't hide the default unit frames, so they stay on.")
				return
			end
		elseif not want and own[name] ~= nil then
			Restore(name)
		end
	end
end

function B.RaidDown()
	return own[RAID] ~= nil
end

if Shy.Leave then
	Shy.Leave.Part({ id = "frames.raid", order = 40, title = "The game's raid frames",
		has = B.RaidDown,
		back = function()
			left = true
			if own[RAID] ~= nil then Restore(RAID) end
		end })
end

function B.IsDown(unit)
	return own[FRAMES[unit]] ~= nil
end

function B.Apply()
	ns.AfterCombat("blizzard", Sync)
end
