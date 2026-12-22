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
--
-- Art files. The game loads a file after it is first asked for. A mask given a file that is still loading cuts away
-- everything it covers and stays so. So a file is held by a region of ours first, and a mask gets it once it is in.
--   Shy.Load.Art(file[, wrap[, fn]]) -> true when the file is in. Else fn() runs once it is.
--                                       wrap: a mask's wrap mode. The file is held by a mask with it.
--   Shy.Load.Mask(mask, file, wrap[, left, right, top, bottom]) -> true when the file is on the mask. Else the mask is
--                                       a plain block that cuts nothing in its rect, and takes the file once it is in.
--   Shy.Load.Unmask(mask)               the mask wears something else now. It no longer waits.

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

-- Art files

local SOLID = "Interface\\Buttons\\WHITE8X8"
-- held: [key] = the region that keeps a file in. done: [key] = true once it is in. waits: [key] = { [fn] = true }.
-- masks: [mask] = { file, wrap, left, right, top, bottom } while it waits. LOOK and SLOW: the pace it looks at, in
-- seconds, and the slow one once a file is LONG seconds late.
local art = { held = {}, done = {}, waits = {}, waiting = 0, ready = {}, masks = setmetatable({}, { __mode = "k" }),
	LOOK = 0.05, SLOW = 1, LONG = 5 }

-- The region that holds a file, and its key. A mask's file is held by a mask in use, with its wrap mode.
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

-- Looks at what waits. Whoever asked for a file that came in is told.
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
		art.late = 0   -- a new file is looked for at the quick pace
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

-- A file came in. Every mask that waits is asked again.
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
