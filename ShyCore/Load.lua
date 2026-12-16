-- Shy.Load: run a function once the client has a spell's or an item's data in.
--
-- The game's own way (Spell:ContinueOnSpellLoad, Item:ContinueOnItemLoad and the listeners behind them) keeps every
-- caller's function for an id in one shared list and runs the list in one plain loop. A function of ours in that list
-- makes the game's functions after it run as ours. The gamepad bar's flyout cache waits in the same list: it then
-- stores its fields tainted, and a fight's secret test fails on them. So the family keeps its own list and listens
-- for the load events itself.
--
--   Shy.Load.Spell(id, fn)   fn(id, ok) once the spell's data is in, at once when it is already
--   Shy.Load.Item(id, fn)    the same for an item
-- ok is false when the client could not load it. Each fn runs once.

local Shy = Shy

local Load = {}
Shy.Load = Load

-- (Read through a function at each ask, so a test can stand its own in.)
local KINDS = {
	spell = { event = "SPELL_DATA_LOAD_RESULT",
		cached = function(id) return C_Spell.IsSpellDataCached(id) end,
		ask = function(id) C_Spell.RequestLoadSpellData(id) end },
	item = { event = "ITEM_DATA_LOAD_RESULT",
		cached = function(id) return C_Item.IsItemDataCachedByID(id) end,
		ask = function(id) C_Item.RequestLoadItemDataByID(id) end },
}

local waiting = {}   -- event -> id -> { fn, ... }
local events = CreateFrame("Frame")

local function Run(fn, id, ok)
	local done, err = pcall(fn, id, ok)
	if not done then geterrorhandler()(err) end
end

events:SetScript("OnEvent", Shy.Clocked("ShyCore load", function(_, event, id, ok)
	local list = waiting[event]
	local fns = list and list[id]
	if not fns then return end
	list[id] = nil
	for _, fn in ipairs(fns) do Run(fn, id, ok and true or false) end
end))

local function Ask(kind, id, fn)
	if kind.cached(id) then return Run(fn, id, true) end
	local list = waiting[kind.event]
	if not list then
		list = {}
		waiting[kind.event] = list
		events:RegisterEvent(kind.event)
	end
	local fns = list[id]
	if fns then
		fns[#fns + 1] = fn
		return
	end
	list[id] = { fn }
	kind.ask(id)
end

function Load.Spell(id, fn) Ask(KINDS.spell, id, fn) end
function Load.Item(id, fn) Ask(KINDS.item, id, fn) end
