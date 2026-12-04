-- A ring of numbers of a fixed size, made once: the last n samples of something, oldest to newest.
--   ns.Ring.New(n) -> ring
--   ring:Push(v)         the newest, over the oldest once full
--   ring:Get(i)          1 is the oldest kept, ring.count the newest; nil past them
--   ring:Last()          the newest, or nil
--   ring:Max()           the largest kept (0 when empty), looked for again only once the largest has left
--   ring:Clear()
--   ring.serial          goes up with every push and clear: what was drawn from it stands until it does

local _, ns = ...
local Ring = {}
Ring.__index = Ring
ns.Ring = Ring

function Ring.New(n)
	local ring = setmetatable({ n = n, at = 0, count = 0, serial = 0, most = 0, stale = false }, Ring)
	for i = 1, n do ring[i] = 0 end
	return ring
end

function Ring:Push(v)
	local at = self.at % self.n + 1
	if self.count < self.n then
		self.count = self.count + 1
	elseif self[at] == self.most then
		self.stale = true
	end
	self[at] = v
	self.at = at
	self.serial = self.serial + 1
	if v >= self.most then self.most, self.stale = v, false end
end

function Ring:Get(i)
	if i < 1 or i > self.count then return nil end
	return self[(self.at - self.count + i - 1) % self.n + 1]
end

function Ring:Last()
	if self.count == 0 then return nil end
	return self[self.at]
end

-- (Until it is full a ring fills its slots in order: the first `count` are the ones kept.)
function Ring:Max()
	if self.stale then
		local most = 0
		for i = 1, self.count do
			local v = self[i]
			if v > most then most = v end
		end
		self.most, self.stale = most, false
	end
	return self.most
end

function Ring:Clear()
	self.at, self.count, self.most, self.stale = 0, 0, 0, false
	self.serial = self.serial + 1
end
