-- Things stood in a row and carried from place to place in it. The one carried follows the mouse, the others glide
-- aside to open its room, and it glides home where it is let go. Something from outside is shown its room the same
-- way. The owner draws its things, says where the mouse is and steps the lane; the lane keeps the places and the motion.
--
--   local lane = Shy.UI.Lane(opts)
--     list             the owner's own table of things, in order (one is made without it)
--     gap              between two things
--     slide            how fast a thing glides: the share of what is left, a second (16)
--     put(thing, x)    stand a thing at x from the lane's start
--     cursor() -> x    where the mouse is along the lane; nil while that can't be told: the carried thing waits
--     hold(x, w) -> x  where a carried thing may stand (without it: inside the lane's length)
--     lift(thing, on)  taken up; and home again, once it has glided there
--     length(total)    the lane's length changed
--     wake()           something moves: step the lane until Step says it is still
--     rest(lane)       everything is where it goes
--     hand             a name: while a thing is carried the core is told (Shy.HUD.Hand), so no hover opens and no
--                      handle lights under the mouse. Leave it out if the owner calls Shy.HUD.Hand itself
--   A lane whose things don't stand one after another (two ends and a middle) gives its own places:
--     lay(lane) -> length     sets every thing's .to but the carried one's, with room lane.wide wide left at lane.room
--     find(lane, x, w) -> place   where a thing w wide, its left at x, would land: any value, nil for nowhere
--     land(lane, thing, place)    puts a thing let go of in its place: the list in its new order
--   A thing is a table of the owner's. The owner sets .w, how wide it is. The lane keeps .x, where it stands, and
--   .to, where it is going.
--
--   lane:Set(list)     the things, in order (nil: the list as it is). One with no .x stands where it goes
--   lane:Lay()         a thing's width changed: every place again
--   lane:Lift(thing, grab)    taken up, held `grab` from its left. False when it can't be
--   lane:Drop() -> thing, place    let go of: it is in the list there
--   lane:Cancel(gone)  put down where it was. gone: it left the lane meanwhile
--   lane:Aim(w, x) -> place   room w wide shown for something from outside, its middle at x
--   lane:Unaim() -> place     the room closes: where it was
--   lane:Move(thing, place)   to another place in the list, gliding. False when it can't be
--   lane:Place(thing) -> its place in the list, how many there are
--   lane:Step(elapsed) -> true while anything moves
--   lane:Snap()        everything where it goes, at once; a carried thing is let go of
--   lane.list, lane.carried, lane.room (a place), lane.wide (its width), lane.total (the lane's length)

local UI = Shy.UI
local abs, max, min = math.abs, math.max, math.min

local Lane = {}
Lane.__index = Lane

local SLIDE = UI.MOTION.slide    -- how fast a thing glides, when the owner doesn't say
local NEAR = 0.5    -- nearer its place than this, a thing is there

local function Wake(self)
	local wake = self.o.wake
	if wake then wake() end
end

-- Tells the core that a thing is carried, or let go, for a lane made with `hand`.
local function Hand(self, on)
	local who, HUD = self.o.hand, Shy.HUD
	if who and HUD and HUD.Hand then HUD.Hand(who, on) end
end

local function Lower(self)
	local thing = self.homing
	if not thing then return end
	self.homing = nil
	local lift = self.o.lift
	if lift then lift(thing, false) end
end

-- One after another, room left at lane.room among the others.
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

-- Where among the others a thing whose left is at x would land: the place nearest it.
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

-- The carried thing under the mouse, and its room where it would land.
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
