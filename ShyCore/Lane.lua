-- Shy.UI.Lane: a row of things you can drag into a new order. The others slide aside to open a gap for the dragged one.
-- The lane only does the positions and the motion. You draw the things, read the mouse and call Step.
--
-- A thing is a table of yours with .w, its width. The lane sets .x (where it is) and .to (where it's going). A `place`
-- is its number in the list.
--
--   local lane = Shy.UI.Lane(opts)
--     list             your table of things, in order. The lane keeps it up to date
--     gap              space between two things
--     slide            speed: the share of what's left covered per second (default UI.MOTION.slide)
--     put(thing, x)    draw a thing at x from the lane's start. Required
--     cursor() -> x    where the mouse is along the lane. nil leaves the dragged thing where it is
--     hold(x, w) -> x  limits where the dragged thing can go. Default: within the lane
--     lift(thing, on)  true when picked up, false once it has slid into place after the drop
--     length(total)    the lane's length changed
--     wake()           start calling Step, until it returns false
--     rest(lane)       everything has stopped moving
--     hand             a name for Shy.HUD.Hand, which turns tooltips and handles off during the drag. Leave it out if
--                      you call that yourself
--   For another arrangement than a plain row, give all three (a `place` can then be any value):
--     lay(lane) -> length     sets .to for everything but lane.carried, leaving a gap lane.wide wide at lane.room
--     find(lane, x, w) -> place   where a thing w wide with its left at x would land. nil for nowhere
--     land(lane, thing, place)    puts a dropped thing at its place in the list
--
--   lane:Set(list)     replaces the things. nil keeps the list. New ones (no .x) appear in place without sliding
--   lane:Lay()         call after changing a thing's width
--   lane:Lift(thing, grab)    starts a drag. grab: the mouse's distance from its left. false if it can't
--   lane:Drop() -> thing, place    ends the drag and puts it in the list there
--   lane:Cancel(gone)  ends the drag and puts it back. gone: it isn't in the lane anymore
--   lane:Aim(w, x) -> place   opens a gap for something dragged in from outside, w wide with its middle at x
--   lane:Unaim() -> place     closes that gap, and returns where it was
--   lane:Move(thing, place)   slides it to another place. false if it can't
--   lane:Place(thing) -> place, count    nil if it isn't in the lane
--   lane:Step(elapsed) -> moving
--   lane:Snap()        ends any drag, and puts everything in place at once
--   lane.list, lane.carried, lane.room (the gap's place), lane.wide (its width), lane.total (the lane's length)

local UI = Shy.UI
local abs, max, min = math.abs, math.max, math.min

local Lane = {}
Lane.__index = Lane

local SLIDE = UI.MOTION.slide
local NEAR = 0.5    -- this close to its place, a thing is put there

local function Wake(self)
	local wake = self.o.wake
	if wake then wake() end
end

local function Hand(self, on)
	local who, HUD = self.o.hand, Shy.HUD
	if who and HUD and HUD.Hand then HUD.Hand(who, on) end
end

-- Calls lift(thing, false) for a dropped thing.
local function Lower(self)
	local thing = self.homing
	if not thing then return end
	self.homing = nil
	local lift = self.o.lift
	if lift then lift(thing, false) end
end

-- The default `lay`.
local function InLine(self)
	local x, i, gap = 0, 0, self.gap
	local room, carried = self.room, self.carried
	for _, thing in ipairs(self.list) do
		if thing ~= carried then
			i = i + 1
			if room == i then x = x + self.wide + gap end
			thing.to = x
			x = x + thing.w + gap
		end
	end
	if room and room > i then x = x + self.wide + gap end
	return max(0, x - gap)
end

-- The default `find`: the place whose left is nearest to x, not counting the dragged thing.
local function Nearest(self, x)
	local at, best, off, i = 0, 1, abs(x), 0
	local carried, gap = self.carried, self.gap
	for _, thing in ipairs(self.list) do
		if thing ~= carried then
			i = i + 1
			at = at + thing.w + gap
			local d = abs(x - at)
			if d < off then best, off = i + 1, d end
		end
	end
	return best
end

local function Find(self, x, w)
	local find = self.o.find
	if find then return find(self, x, w) end
	return Nearest(self, x)
end

function Lane:Lay()
	local o = self.o
	local total = (o.lay or InLine)(self) or 0
	if total ~= self.total then
		self.total = total
		if o.length then o.length(total) end
	end
end

function Lane:Set(list)
	local own, o = self.list, self.o
	if list and list ~= own then
		wipe(own)
		for i, thing in ipairs(list) do own[i] = thing end
	end
	self:Lay()
	for _, thing in ipairs(own) do
		if thing.x == nil then
			thing.x = thing.to
			o.put(thing, thing.x)
		end
	end
	Wake(self)
end

function Lane:Place(thing)
	local list = self.list
	for i, other in ipairs(list) do
		if other == thing then return i, #list end
	end
end

function Lane:Lift(thing, grab)
	if self.carried or not self:Place(thing) then return false end
	Lower(self)
	local o = self.o
	self.carried, self.grab, self.wide = thing, grab or 0, thing.w
	self.room = Find(self, thing.x, thing.w)
	if o.lift then o.lift(thing, true) end
	Hand(self, true)
	self:Lay()
	Wake(self)
	return true
end

-- Moves the dragged thing with the mouse, and the gap to where it would land.
local function Follow(self)
	local o, thing = self.o, self.carried
	local at = o.cursor and o.cursor()
	if not at then return end
	local x = at - self.grab
	if o.hold then
		x = o.hold(x, thing.w)
	else
		x = max(0, min(x, self.total - thing.w))
	end
	thing.x = x
	o.put(thing, x)
	local room = Find(self, x, thing.w)
	if room ~= self.room then
		self.room = room
		self:Lay()
	end
end

function Lane:Drop()
	local thing = self.carried
	if not thing then return nil end
	local place, o = self.room, self.o
	self.carried, self.room, self.wide = nil, nil, nil
	Hand(self, false)
	if o.land then
		o.land(self, thing, place)
	else
		local list = self.list
		for i, other in ipairs(list) do
			if other == thing then
				table.remove(list, i)
				break
			end
		end
		table.insert(list, min(place or 1, #list + 1), thing)
	end
	self.homing = thing
	self:Lay()
	Wake(self)
	return thing, place
end

function Lane:Cancel(gone)
	local thing = self.carried
	if not thing then return end
	self.carried, self.room, self.wide = nil, nil, nil
	Hand(self, false)
	self.homing = thing
	if gone then Lower(self) end
	self:Lay()
	Wake(self)
end

function Lane:Aim(w, x)
	if self.carried then return nil end
	self.wide = w
	local room = Find(self, x - w / 2, w)
	if room ~= self.room then
		self.room = room
		self:Lay()
		Wake(self)
	end
	return room
end

function Lane:Unaim()
	local room = self.room
	if self.carried or room == nil then return nil end
	self.room, self.wide = nil, nil
	self:Lay()
	Wake(self)
	return room
end

function Lane:Move(thing, to)
	local at, count = self:Place(thing)
	if not at or self.carried or to == at or to < 1 or to > count then return false end
	local list = self.list
	table.remove(list, at)
	table.insert(list, to, thing)
	self:Lay()
	Wake(self)
	return true
end

function Lane:Step(elapsed)
	local o, carried = self.o, self.carried
	local moving = false
	if carried then
		moving = true
		Follow(self)
	end
	local k = min(1, elapsed * self.slide)
	for _, thing in ipairs(self.list) do
		if thing ~= carried then
			local d = thing.to - thing.x
			if d ~= 0 then
				if abs(d) < NEAR then
					thing.x = thing.to
				else
					thing.x = thing.x + d * k
					moving = true
				end
				o.put(thing, thing.x)
			end
			if thing == self.homing and thing.x == thing.to then Lower(self) end
		end
	end
	if moving then
		self.moved = true
	elseif self.moved then
		self.moved = false
		if o.rest then o.rest(self) end
	end
	return moving
end

function Lane:Snap()
	if self.carried then self:Drop() end
	local put = self.o.put
	for _, thing in ipairs(self.list) do
		if thing.x ~= thing.to then
			thing.x = thing.to
			put(thing, thing.x)
		end
	end
	Lower(self)
end

function UI.Lane(opts)
	return setmetatable({ o = opts, list = opts.list or {}, gap = opts.gap or 0, slide = opts.slide or SLIDE, total = 0 }, Lane)
end
