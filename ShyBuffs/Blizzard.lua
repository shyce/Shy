-- Hides a default aura row while ours replaces it, with Frame:SetRolesets("alwaysBlocked"). Hide or SetPoint would
-- taint Edit Mode, and Blizzard shows the frame again anyway. SetRolesets is protected, so this runs out of combat.

local ADDON, ns = ...
local T = ns.T

local B = {}
ns.Blizzard = B

local BLOCKED = "alwaysBlocked"
local FRAMES = { "BuffFrame", "DebuffFrame" }

local own = {}      -- frame name -> its rolesets before we blocked it (false if none)
local refused       -- the engine didn't filter them: don't retry this session

local function Restore(name)
	_G[name]:SetRolesets(own[name] or nil)
	own[name] = nil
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

local function Wanted(name)
	if refused then return false end
	if name == "DebuffFrame" then return T.db.debuffs end
	return T.db.shelf
end

local function Sync()
	for _, name in ipairs(FRAMES) do
		local want = Wanted(name)
		if want and own[name] == nil then
			if not StandDown(name) then
				refused = true
				for stood in pairs(own) do Restore(stood) end
				T:Print("couldn't hide the game's buff row, so it's staying up.")
				return
			end
		elseif not want and own[name] ~= nil then
			Restore(name)
		end
	end
end

function B.IsDown(name)
	return own[name] ~= nil
end

local waiting
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
	if waiting then
		waiting = nil
		Sync()
	end
end)

-- The game's buff shortcut (both shoulders + Y, or View Buffs) would focus a hidden row. While rows are down it goes
-- to the missing buffs, when there are any. The shelf's icons are the game's, and its pad cursor may not rest on them in a frame of ours.
Shy.UI.PadShortcut("BUFFS", function()
	if not B.IsDown("BuffFrame") then return nil end
	local missing = Shy.HUD.Find("shybuffs-missing")
	if missing and missing:IsVisible() and ns.Shelf.AskReachable() then return missing end
end, { BuffFrame, DebuffFrame })

function B.Apply()
	if InCombatLockdown() then
		waiting = true
	else
		Sync()
	end
end
