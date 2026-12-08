-- Raid warnings and boss emotes: the lines the game writes large over the middle of the screen. They keep the
-- game's place (Edit Mode's), its colors, how long each stays and the swell it comes in with. Here they are
-- set in the theme's lettering, outlined, over the fine shadow words over the world have.
--
-- The game's own lines are dressed, never stood in for. A boss's words can be secret: words that can't be read
-- can't be measured or laid out by us. The game also hangs pieces of its own under its lowest line.
--
-- A line's words are never read. Only its font, color, sides and shadow are, and those are left as the game's
-- if it won't tell them. Nothing is shown, hidden, placed or sized.

local ADDON, ns = ...
local UI = Shy.UI

local SIZE = 20   -- the game's own; it swells a line from this as it comes in
local FLAGS = "OUTLINE"

-- The lines wearing our font, each with the shadow the game gave it. The game keeps its lines to use again, so
-- one dressed stays dressed.
local faced = setmetatable({}, { __mode = "k" })

-- A font object brings its own color, sides and shadow: what a line has now, or nil when the game won't say.
local function Wearing(line)
	local h, v = line:GetJustifyH(), line:GetJustifyV()
	local r, g, b, a = line:GetTextColor()
	local sx, sy = line:GetShadowOffset()
	local sr, sg, sb, sa = line:GetShadowColor()
	if not canaccessvalue(h, v, r, g, b, a, sx, sy, sr, sg, sb, sa) then return nil end
	if type(h) ~= "string" or type(v) ~= "string" or type(r) ~= "number" or type(sx) ~= "number" or type(sr) ~= "number" then return nil end
	return { h = h, v = v, r = r, g = g, b = b, a = a, sx = sx, sy = sy, sr = sr, sg = sg, sb = sb, sa = sa }
end

local function Wear(line, was)
	line:SetJustifyH(was.h)
	line:SetJustifyV(was.v)
	line:SetTextColor(was.r, was.g, was.b, was.a)
end

local function Shade(line, was)
	line:SetShadowOffset(was.sx, was.sy)
	line:SetShadowColor(was.sr, was.sg, was.sb, was.sa)
end

local function Face(kit, line)
	local was = Wearing(line)
	if not was then
		faced[line] = nil   -- (left as the game's; looked at again with its next words)
		return
	end
	kit:FontObject(line, UI.TitleFont(SIZE, FLAGS))
	Wear(line, was)
	line:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
	line:SetShadowColor(0, 0, 0, 1)
	faced[line] = faced[line] or was
end

-- The lines on screen that aren't dressed yet.
local function Dress(kit)
	for line in RaidWarningFrame.fontStringPool:EnumerateActive() do
		if not faced[line] then Face(kit, line) end
	end
end

-- The kit is our own table, so wrapping its Restore taints nothing. A line goes back to the game's font in the
-- color it has now and under the shadow it had.
local function Keep(kit)
	local restore = kit.Restore
	kit.Restore = function(self)
		local was = {}
		for line, first in pairs(faced) do was[line] = { now = Wearing(line), first = first } end
		wipe(faced)
		restore(self)
		for line, wore in pairs(was) do
			if wore.now then Wear(line, wore.now) end
			Shade(line, wore.first)
		end
	end
end

ns.Module({
	id = "warnings",
	title = "Raid warnings",
	desc = "Raid warnings and boss emotes over the middle of your screen are written in your theme's lettering.",
	group = "screen",
	words = "boss emote rw announce",

	Ready = function() return RaidWarningFrame ~= nil and RaidWarningFrame.fontStringPool ~= nil end,

	Hook = function(m)
		Keep(m.kit)
		-- (A new line is dressed as its first words go up. Four lines at most: a cheap look.)
		hooksecurefunc(RaidWarningFrame, "AddMessage", function()
			if m.on then Dress(m.kit) end
		end)
	end,

	-- Every line dressed before is dressed again, on screen or not: one left out would go back to the game's font.
	Paint = function(_, kit)
		local lines = {}
		for line in pairs(faced) do lines[#lines + 1] = line end
		for _, line in ipairs(lines) do Face(kit, line) end
		Dress(kit)
	end,
})
