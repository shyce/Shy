-- Quests the guide sets aside for later: their vendor is sold out (Stock.lua), or the trip isn't worth it yet
-- (Choice.lua). Guide.lua leaves their steps out until then (Dropped, Gone). A quest you skip yourself is R.Skip.
--
--   Aside.Set(quest, why[, index[, level]])
--                                    index: the guide step it's set aside at, by default the first that works on it.
--                                    level: the level it waits for. Returns false with no guide or no such step.
--   Aside.Of(quest) -> index, here   the step's current index (0 if it isn't in the guide you're on), and whether
--                                    you're on the guide it was set aside in. nil: not set aside
--   Aside.End(quest, back)           back: reopens its step, unless you started the guide from a later one
--   Aside.List()                     { quest, why, index, here, at, level } each, oldest first
--   Aside.Tidy()                     removes quests you've finished
--
-- Saved in ns.char.waiting as [quest] = { key, id, why, at, level }. The guide's key and the step's id survive a guide
-- update; an index wouldn't.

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
