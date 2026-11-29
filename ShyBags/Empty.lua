-- A bag emptied into others, so it can be taken off: what it holds is moved an item at a time into the free
-- slots of ordinary bags. The game takes one move at a time (the two slots are locked until it has landed), so
-- the next waits for the last. It stops when the bag is empty, when the others are full, when you pick
-- something up yourself, and when a fight begins: a move is a pickup of ours, which the game's action bars
-- can't follow for an addon in one.
--   Empty.Start(bag, into)   into: the bags to fill, in order. False when it didn't start (it says why)
--   Empty.Stop()
--   Empty.Bag()              the bag being emptied, or nil
--   Empty.Holds(bag)         how many of its slots hold something
--   Empty.OnChange(fn)       fn(bag or nil) when one starts or ends

local ADDON, ns = ...
local T = ns.T

local Empty = {}
ns.Empty = Empty

local WAIT = 3   -- seconds a move may take to land before the rest is called off
local SAY = {
	held = "put down what you're holding first.",
	full = "your other bags are full. %d %s still in that bag.",
	slow = "that bag stopped emptying. Try it again.",
	fight = "a fight began. The rest stays in that bag for now.",
}

local job        -- { bag, into, from = the slot being moved out, to = { bag, slot }, beat = moves begun }
local events
local listeners = {}

function Empty.Bag() return job and job.bag or nil end
function Empty.OnChange(fn) listeners[#listeners + 1] = fn end

function Empty.Holds(bag)
	local n = 0
	for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
		if C_Container.GetContainerItemID(bag, slot) then n = n + 1 end
	end
	return n
end

-- The first free slot of an ordinary bag among those to fill. (A bag for one kind of thing is passed by: what
-- comes out of this one may not fit it.)
local function Room(into)
	for _, bag in ipairs(into) do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if family == 0 and (free or 0) > 0 then
			for slot = 1, C_Container.GetContainerNumSlots(bag) do
				if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
			end
		end
	end
end

local function Done(say)
	if not job then return end
	job = nil
	events:UnregisterAllEvents()
	if say then T:Print(say) end
	for _, fn in ipairs(listeners) do ns.Guard(fn, nil) end
end

-- A move that never lands (the game said no, or no answer came) ends the run: checked WAIT after each began.
local function Watch()
	local run, beat = job, job.beat
	C_Timer.After(WAIT, function()
		if job == run and run.beat == beat then Done(SAY.slow) end
	end)
end

local function Step()
	-- (job.busy: a move of ours is being made. The game tells of the lock inside the pickup call itself, so this
	-- is called again from within it: that call is left alone.)
	if not job or job.busy then return end
	if ns.BagBar.Fight() then return Done() end
	-- The move before this one: landed once its slot is empty and the one it went to holds it, unlocked.
	if job.from then
		local there = C_Container.GetContainerItemInfo(job.to[1], job.to[2])
		if C_Container.GetContainerItemInfo(job.bag, job.from) or not there or there.isLocked then return end
		job.from, job.to = nil, nil
	end
	-- (Something on the cursor is yours: you took over.)
	if CursorHasItem() then return Done() end
	local slot
	for at = 1, C_Container.GetContainerNumSlots(job.bag) or 0 do
		local info = C_Container.GetContainerItemInfo(job.bag, at)
		if info then
			if info.isLocked then return end   -- (on its way somewhere: the next lock change looks again)
			slot = at
			break
		end
	end
	if not slot then return Done() end
	local bag, to = Room(job.into)
	if not bag then
		local left = Empty.Holds(job.bag)
		return Done(SAY.full:format(left, left == 1 and "item is" or "items are"))
	end
	local run = job
	run.busy = true
	C_Container.PickupContainerItem(run.bag, slot)
	local placed = CursorHasItem()
	if placed then
		C_Container.PickupContainerItem(bag, to)
		placed = not CursorHasItem()
		if not placed then ClearCursor() end
	end
	run.busy = nil
	if job ~= run then return end   -- (stopped meanwhile)
	if not placed then return Done(SAY.slow) end
	run.from, run.to, run.beat = slot, { bag, to }, run.beat + 1
	Watch()
end

function Empty.Stop()
	Done()
end

function Empty.Start(bag, into)
	Done()
	if ns.BagBar.Fight() then return false end
	if CursorHasItem() then
		T:Print(SAY.held)
		return false
	end
	if Empty.Holds(bag) == 0 then return false end
	if not events then
		events = CreateFrame("Frame")
		-- (PLAYER_REGEN_DISABLED comes just before the fight locks things: nothing more is moved from there on.)
		events:SetScript("OnEvent", function(_, event)
			if event == "PLAYER_REGEN_DISABLED" then Done(SAY.fight) else Step() end
		end)
	end
	for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED" }) do
		events:RegisterEvent(event)
	end
	job = { bag = bag, into = into, beat = 0 }
	for _, fn in ipairs(listeners) do ns.Guard(fn, bag) end
	Watch()
	Step()
	return job ~= nil
end
