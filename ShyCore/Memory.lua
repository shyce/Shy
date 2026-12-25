-- Shy.Memory: where addons register what uses memory, for ShyMonitor to show. Registering costs nothing; only the
-- monitor reads it.
--
--   Shy.Memory.Cache(name, clear[, size])   a cache. clear() empties it, and it must refill by itself. size()
--                                           returns its number of entries; keep it cheap.
--   Shy.Memory.Keeps(name, table)           a table worth measuring
--   Shy.Memory.Namespace(name, space)       an addon's `ns` table, measured field by field
--   Shy.Memory.OnTidy(fn)                   fn() drops things that can be rebuilt later
--   Shy.Memory.Tidy()                       runs every OnTidy function
--   Shy.Memory.Step()                       runs a small step of garbage collection
--   Shy.Memory.Caches(), .Kept(), .Spaces() the lists registered above, each entry with its `addon`
--   Shy.Memory.Weigh(table, seen)           -> entries, tables under it. seen: a set of tables to skip; it adds to it.

local M = {}
Shy.Memory = M

local tidiers = {}
local STEP = 64   -- KB of garbage collection work per step
function M.OnTidy(fn)
	tidiers[#tidiers + 1] = fn
end
function M.Tidy()
	for _, fn in ipairs(tidiers) do fn() end
end
function M.Step()
	collectgarbage("step", STEP)
end

local spaces = {}
function M.Namespace(name, space)
	spaces[#spaces + 1] = { name = name, space = space, addon = Shy.AddonOf(2) }
end

local caches = {}
function M.Cache(name, clear, size)
	caches[#caches + 1] = { name = name, clear = clear, size = size, addon = Shy.AddonOf(2) }
end
function M.Caches() return caches end

local kept = {}
function M.Keeps(name, table)
	kept[#kept + 1] = { name = name, table = table, addon = Shy.AddonOf(2) }
end
function M.Kept() return kept end
function M.Spaces() return spaces end

local function Weigh(root, seen)
	local entries, tables = 0, 0
	local stack, top = { root }, 1
	seen[root] = true
	while top > 0 do
		local t = stack[top]
		stack[top] = nil
		top = top - 1
		tables = tables + 1
		for key, value in next, t do
			entries = entries + 1
			-- Skips frames: a frame's table has userdata at [0].
			if type(value) == "table" and not seen[value] and value ~= _G and type(rawget(value, 0)) ~= "userdata" then
				seen[value] = true
				top = top + 1
				stack[top] = value
			end
		end
	end
	return entries, tables
end
M.Weigh = Weigh
