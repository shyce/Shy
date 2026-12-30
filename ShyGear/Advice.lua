-- What to wear and what each stat is worth to you, as plain data. Published as AddonAdvice.gear (ShyCore's Core.lua).
--   T:Guidance() -> nil until it's known, or {
--     wear = { { bag, slot, item (ID), into (inventory slot), score (weighted percent) } }, best first, one per slot
--     weights = { [stat token, such as ITEM_MOD_STRENGTH_SHORT] = points of your best main stat },
--     dps = { main, off, ranged } the same for a point of each weapon's damage per second,
--     class = class token }
-- The table is shared between calls until something changes, so readers must not write to it.

local ADDON, ns = ...
local T = ns.T

local HANDS = { mainDps = "main", offDps = "off", rangedDps = "ranged" }

local advice     -- the last answer
local stale = true
local events     -- created on the first call, so nothing runs while nobody asks

local function ByScore(a, b)
	if a.score ~= b.score then return a.score > b.score end
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

local function Upgrades()
	local best = {}   -- inventory slot -> entry
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local link = C_Container.GetContainerItemLink(bag, slot)
			local verdict = link and ns.Judge(link)
			if verdict and verdict.kind == "upgrade" then
				local into, score = verdict.slot, verdict.keep
				if not best[into] or score > best[into].score then
					best[into] = { bag = bag, slot = slot, item = C_Item.GetItemInfoInstant(link), into = into, score = score }
				end
			end
		end
	end
	local wear = {}
	for _, entry in pairs(best) do wear[#wear + 1] = entry end
	table.sort(wear, ByScore)
	return wear
end

local function Weights(scale)
	local weights, dps = {}, {}
	for _, row in ipairs(scale.rows) do
		local hand = HANDS[row.key]
		if hand then
			dps[hand] = row.weight
		elseif row.weight ~= 0 then
			for _, token in ipairs(ns.STAT_BY[row.key].game) do weights[token] = row.weight end
		end
	end
	return weights, dps
end

function T:Guidance()
	if T.asleep then return nil end
	if not events then
		events = CreateFrame("Frame")
		events:RegisterEvent("BAG_UPDATE_DELAYED")
		events:SetScript("OnEvent", function() stale = true end)
		-- Runs when a verdict that waited on the game is ready, too (ShyGear.lua).
		ns.refreshers[#ns.refreshers + 1] = function() stale = true end
	end
	if not stale then return advice end
	-- nil while your stats are secret or still loading. The last answer may name an item that has moved.
	local scale = ns.Scale(nil)
	if not scale then return nil end
	stale = false
	local weights, dps = Weights(scale)
	advice = { wear = Upgrades(), weights = weights, dps = dps, class = scale.class }
	return advice
end
Shy.Advise("gear", function() return T:Guidance() end)
