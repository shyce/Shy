-- Shy.Load: runs a function once spell data, item data or an art file has loaded.
--
-- Use these instead of Spell:ContinueOnSpellLoad and Item:ContinueOnItemLoad. Those keep all callbacks for an id in
-- one shared list, so an addon function in it taints the game's callbacks that run after it. The gamepad bar's flyout
-- cache is one of them: its fields end up tainted, and its secret value checks then fail in combat.
--
--   Shy.Load.Spell(id, fn)   runs fn(id, ok) once, right away if the data is cached. ok is false if loading failed
--   Shy.Load.Item(id, fn)    the same for an item
--
-- The game loads an art file only when it's first used. A mask that gets a file still loading hides everything under
-- it and stays that way. So a hidden region loads the file first, and the mask gets it when it's ready.
--   Shy.Load.Art(file[, wrap[, fn]]) -> true if it has loaded. Otherwise false, and fn(key, true) runs once it has.
--                                       wrap: pass the wrap mode if the file is for a mask.
--   Shy.Load.Mask(mask, file, wrap[, left, right, top, bottom]) -> true if the mask has the file. Otherwise false: the
--                                       mask is a solid block that hides nothing, until the file has loaded.
--   Shy.Load.Unmask(mask)               stops waiting. Call it when the mask gets something else.

local Shy = Shy

local Load = {}
Shy.Load = Load

-- The API is looked up on every call, so tests can replace it.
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

-- Art files

local SOLID = "Interface\\Buttons\\WHITE8X8"
-- held: [key] = the hidden region that loads the file. done: [key] = true once loaded. waits: [key] = { [fn] = true }.
-- masks: [mask] = { file, wrap, left, right, top, bottom } while it waits.
-- Seconds: files are checked every LOOK, then every SLOW once one has taken longer than LONG.
local art = { held = {}, done = {}, waits = {}, waiting = 0, ready = {}, masks = setmetatable({}, { __mode = "k" }),
	LOOK = 0.05, SLOW = 1, LONG = 5 }

-- Returns the hidden region that loads a file, and its key. A mask's file needs a mask that's in use, with the same
-- wrap mode.
local function Held(file, wrap)
	local key = wrap and (file .. "|" .. wrap) or file
	local region = art.held[key]
	if region then return region, key end
	local frame = art.frame
	if not frame then
		frame = CreateFrame("Frame", nil, UIParent)
		frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
		frame:SetSize(1, 1)
		frame:SetAlpha(0)
		art.frame = frame
	end
	if wrap then
		region = frame:CreateMaskTexture()
		region:SetAllPoints(frame)
		region:SetBlockingLoadsRequested(true)
		region:SetTexture(file, wrap, wrap)
		local under = frame:CreateTexture()
		under:SetAllPoints(frame)
		under:SetColorTexture(1, 1, 1)
		under:AddMaskTexture(region)
	else
		region = frame:CreateTexture()
		region:SetAllPoints(frame)
		region:SetBlockingLoadsRequested(true)
		region:SetTexture(file)
	end
	art.held[key] = region
	return region, key
end

-- The driver's step: runs the callbacks of files that have loaded. Returns false when nothing waits, to stop it.
local function Look(elapsed)
	local ready, n = art.ready, 0
	for key in pairs(art.waits) do
		if art.held[key]:IsObjectLoaded() then
			n = n + 1
			ready[n] = key
		end
	end
	for i = 1, n do
		local key = ready[i]
		local fns = art.waits[key]
		ready[i] = nil
		art.done[key], art.waits[key] = true, nil
		art.waiting = art.waiting - 1
		for fn in pairs(fns) do Run(fn, key, true) end
	end
	if art.waiting == 0 then
		art.late = 0
		return false
	end
	art.late = (art.late or 0) + elapsed
	art.driver:Pace(art.late > art.LONG and art.SLOW or art.LOOK)
	return true
end

function Load.Art(file, wrap, fn)
	local region, key = Held(file, wrap)
	if art.done[key] then return true end
	if region:IsObjectLoaded() then
		art.done[key] = true
		return true
	end
	local fns = art.waits[key]
	if not fns then
		fns = {}
		art.waits[key] = fns
		art.waiting = art.waiting + 1
		art.late = 0   -- back to checking every LOOK
	end
	if fn then fns[fn] = true end
	if art.driver then
		art.driver:Pace(art.LOOK)
		art.driver:Wake()
	else
		art.driver = Shy.Driver(art.frame, "ShyCore art", Look, nil, art.LOOK)
	end
	return false
end

-- Runs when a mask's file has loaded: tries every waiting mask again.
local function Masks()
	for mask, w in pairs(art.masks) do Load.Mask(mask, w[1], w[2], w[3], w[4], w[5], w[6]) end
end

function Load.Mask(mask, file, wrap, left, right, top, bottom)
	local w = art.masks[mask]
	if Load.Art(file, wrap, Masks) then
		if w then art.masks[mask] = nil end
		mask:SetTexture(file, wrap, wrap)
		mask:SetTexCoord(left or 0, right or 1, top or 0, bottom or 1)
		return true
	end
	if not w then
		w = {}
		art.masks[mask] = w
	end
	w[1], w[2], w[3], w[4], w[5], w[6] = file, wrap, left, right, top, bottom
	mask:SetTexture(SOLID, wrap, wrap)
	mask:SetTexCoord(0, 1, 0, 1)
	return false
end

function Load.Unmask(mask)
	art.masks[mask] = nil
end
