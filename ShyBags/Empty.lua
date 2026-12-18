-- Empties a bag into the other bags so it can be taken off. The game takes one move at a time (both slots lock
-- until it lands), so each move waits for the last. Combat stops it: the action bars can't take an addon pickup then.
--   Empty.Start(bag, into)   into: the bags to fill, in order. Returns false if it didn't start (and says why)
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

-- Returns the first free slot of an ordinary bag to fill. Special bags are skipped: what comes out may not fit them.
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

-- A move that never lands ends the run. Checked WAIT seconds after each move.
local function Watch()
	local run, beat = job, job.beat
	C_Timer.After(WAIT, function()
		if job == run and run.beat == beat then Done(SAY.slow) end
	end)
end

local function Step()
	-- The game fires the lock event inside our pickup call, so this runs nested. job.busy makes that call do nothing.
	if not job or job.busy then return end
	if ns.BagBar.Fight() then return Done() end
	-- Landed means the source slot is empty and the target holds it, unlocked.
	if job.from then
		local there = C_Container.GetContainerItemInfo(job.to[1], job.to[2])
		if C_Container.GetContainerItemInfo(job.bag, job.from) or not there or there.isLocked then return end
		job.from, job.to = nil, nil
	end
	-- An item on the cursor means you took over.
	if CursorHasItem() then return Done() end
	local slot
	for at = 1, C_Container.GetContainerNumSlots(job.bag) or 0 do
		local info = C_Container.GetContainerItemInfo(job.bag, at)
		if info then
			if info.isLocked then return end   -- still moving; the next ITEM_LOCK_CHANGED checks again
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
	if job ~= run then return end   -- stopped in the meantime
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
		-- PLAYER_REGEN_DISABLED fires just before combat locks things. Nothing is moved after it.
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
