-- What changes your rested XP. The numbers are in Data/Rest.lua.
--   Well Rested    a Legacy talent. You gain rested XP faster and can hold more
--   Camp tent      raises your rested XP to a set amount, then has a cooldown
--   Sleeping bag   an XP bonus that stacks
--
-- The tent and bag are auras, which are secret in combat, so the last reading is kept until combat ends.

local ADDON, ns = ...

local Rest = {}
ns.Rest = Rest

local BASE = { rate = 0.05 / 8, cap = 1.5 }   -- levels gained an hour, and the most you can hold

local ranks                  -- ranks of Well Rested. nil: read them again
local unread                 -- when reading them last failed, so it's tried once a frame
-- bag: stacks. tent: one is nearby. sitting: by a campfire. had: when the tent's cooldown ends, nil without one.
local camp = { bag = 0, tent = false, sitting = false }

local function Data()
	return ns.data and ns.data.rest
end

-- 0 while the talent tree can't be read yet.
function Rest.Ranks()
	if ranks then return ranks end
	local talent = Data() and Data().talent
	if not talent or unread == GetTime() then return 0 end
	local config = C_Traits.GetConfigIDByTreeID(talent.tree)
	local info = config and C_Traits.GetNodeInfo(config, talent.node)
	-- A different number of ranks than in our data means a patch changed the talent, so don't guess.
	if not info or issecretvalue(info.ranksPurchased) or info.maxRanks ~= #talent.rate then
		unread = GetTime()
		return 0
	end
	ranks = info.ranksPurchased
	return ranks
end

-- Returns levels gained an hour, the most you can hold, then Well Rested's rank and its two bonuses in percent
-- (faster, more).
function Rest.Rules()
	local talent = Data() and Data().talent
	local rank = Rest.Ranks()
	if rank <= 0 then return BASE.rate, BASE.cap, 0, 0, 0 end
	local faster, more = talent.rate[rank], talent.cap[rank]
	return BASE.rate * (1 + faster / 100), BASE.cap * (1 + more / 100), rank, faster, more
end

-- Well Rested in the game's language. nil until the spell loads.
function Rest.TalentName()
	local talent = Data() and Data().talent
	return talent and C_Spell.GetSpellName(talent.spell)
end

-- Returns the sleeping bag's XP bonus in percent, its stacks, and the most stacks.
function Rest.Bag()
	local data = Data()
	if not data or camp.bag <= 0 then return 0, 0, data and data.bagMost or 0 end
	return camp.bag * data.bagEach, camp.bag, data.bagMost
end

-- Returns seconds left on the tent's cooldown (nil if it's ready), whether a tent is nearby, and the share of a level
-- it raises your rested XP to.
function Rest.Tent()
	local data = Data()
	if not data then return nil, false, 0 end
	local left = camp.had and camp.had - GetTime()
	return left and left > 0 and left or nil, camp.tent, data.tentShare / 100
end

-- IsResting only covers inns and cities.
function Rest.Resting()
	return IsResting() or camp.sitting or camp.tent
end

local function Aura(spell)
	local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
	if aura == nil or issecretvalue(aura) then return nil end
	return aura
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

local function ReadCamp()
	local data = Data()
	if not data or InCombatLockdown() then return end
	local bag, tent, had, sitting = Aura(data.bag), Aura(data.tent), Aura(data.had), Aura(data.sitting)
	-- One stack reads as 0.
	local stacks = bag and math.max(1, Plain(bag.applications) or 1) or 0
	local back = had and Plain(had.expirationTime)
	back = back and back > 0 and back or nil
	local changed = stacks ~= camp.bag or (tent ~= nil) ~= camp.tent or (sitting ~= nil) ~= camp.sitting or back ~= camp.had
	camp.bag, camp.tent, camp.sitting, camp.had = stacks, tent ~= nil, sitting ~= nil, back
	if changed then ns.Soon() end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "UNIT_AURA" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
		ReadCamp()
	else
		-- Talent events come in bursts, so just mark the ranks to be read again.
		ranks, unread = nil, nil
		ns.Soon()
	end
end)

function Rest.Start()
	events:RegisterUnitEvent("UNIT_AURA", "player")
	for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_LIST_UPDATED",
		"TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	ReadCamp()
end
