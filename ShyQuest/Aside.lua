-- Quests set aside for now
-- A quest can wait: its vendor is out of what it needs (Stock.lua), or it was skipped there. Its steps of the
-- guide stand aside meanwhile, and the rest of each step goes on (Guide.lua: Dropped, Gone).
--   Aside.Set(quest, why[, index[, level]])
--                                    sets it aside at a step of the guide you follow: the one given, else the
--                                    first that works on it. false off a guide, or where it has no such step.
--                                    level: the level it waits for (Choice.lua)
--   Aside.Of(quest) -> index, here   the step it was set aside at, as the guide numbers it now (0: not a step
--                                    of the guide you are on), and whether you are on its guide. nil: not aside
--   Aside.End(quest, back)           it waits no more. back: its step is open again, unless you chose to
--                                    carry on from past it
--   Aside.List()                     what is set aside, the longest first: { quest, why, index, here, at, level }
--   Aside.Tidy()                     lets go of quests done since
-- Kept for the character (ns.char.waiting: [quest] = { key, id, why, at, level }), by the guide's key and the step's id:
-- both stay a step's own when the guide is updated.
-- (A quest you skipped is another thing: it is gone until you include it again. Route.lua, R.Skip.)

local _, ns = ...
local L, G = ns.Log, ns.Guide

local Aside = {}
ns.Aside = Aside

local function Records(make)
	if not ns.char then return nil end
	if type(ns.char.waiting) ~= "table" then
		if not make then return nil end
		ns.char.waiting = {}
	end
	return ns.char.waiting
end

function Aside.Set(quest, why, index, level)
	local guide = ns.Following() and G.current
	if not guide then return false end
	if not index then
		local asks = G.Asks(guide)
		local works = asks.complete[quest] or asks.collect[quest]
		index = works and works[1]
	end
	local id = index and G.StepId(index, guide)
	if not id then return false end
	Records(true)[quest] = { key = G.KeyOf(guide), id = id, why = why, at = time(), level = level }
	G.lib.Marked()
	return true
end

function Aside.Of(quest)
	local records = Records()
	local record = records and records[quest]
	if not record then return nil end
	local here = G.current ~= nil and G.KeyOf(G.current) == record.key
	return here and G.StepOf(record.id) or 0, here
end

function Aside.End(quest, back)
	local records = Records()
	if not records or not records[quest] then return end
	local index, here = Aside.Of(quest)
	records[quest] = nil
	G.lib.Marked()
	if next(records) == nil then ns.char.waiting = nil end
	if back and here and index > 0 then G.Reopen(index) end
end

function Aside.List()
	local out = {}
	local records = Records()
	if not records then return out end
	for quest, record in pairs(records) do
		local index, here = Aside.Of(quest)
		out[#out + 1] = { quest = quest, why = record.why, index = index, here = here, at = record.at, level = record.level }
	end
	table.sort(out, function(a, b)
		if a.at ~= b.at then return a.at < b.at end
		return a.quest < b.quest
	end)
	return out
end

function Aside.Tidy()
	local records = Records()
	if not records then return end
	for quest in pairs(records) do
		if L.Done(quest) then
			records[quest] = nil
			G.lib.Marked()
		end
	end
	if next(records) == nil then ns.char.waiting = nil end
end
