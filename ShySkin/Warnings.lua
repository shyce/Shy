-- Shows raid warnings and boss emotes in the theme's font, with an outline and a shadow. The game still places, colors
-- and times them.
--
-- We restyle the game's lines and don't make new ones, because a boss's words can be a secret value, which we can't
-- measure or lay out. The font, color and shadow can be secret too. Such a line stays as the game made it.

local ADDON, ns = ...
local UI = Shy.UI

local SIZE = 20   -- the same as the game's, which makes a new line grow from this size
local FLAGS = "OUTLINE"

-- The lines that have our font -> how they were before. The game uses its lines again, so each is only done once.
local faced = setmetatable({}, { __mode = "k" })

-- Setting a font object also sets the text's color, alignment and shadow. Returns the current ones, to put them back, or
-- nil if any is secret.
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
		faced[line] = nil   -- tried again at the next message
		return
	end
	kit:FontObject(line, UI.TitleFont(SIZE, FLAGS))
	Wear(line, was)
	line:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
	line:SetShadowColor(0, 0, 0, 1)
	faced[line] = faced[line] or was
end

-- Restyles the lines on screen that don't have our font yet.
local function Dress(kit)
	for line in RaidWarningFrame.fontStringPool:EnumerateActive() do
		if not faced[line] then Face(kit, line) end
	end
end

-- Wraps kit.Restore, so a line gets the game's font and its first shadow back, but keeps its current color. The kit is
-- our table, not Blizzard's, so wrapping it doesn't taint anything.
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
	desc = "Raid warnings and boss emotes over the middle of your screen use your theme's font.",
	group = "screen",
	words = "boss emote rw announce",

	Ready = function() return RaidWarningFrame ~= nil and RaidWarningFrame.fontStringPool ~= nil end,

	Hook = function(m)
		Keep(m.kit)
		hooksecurefunc(RaidWarningFrame, "AddMessage", function()
			if m.on then Dress(m.kit) end
		end)
	end,

	-- Include the lines that aren't on screen. Any we leave out keeps the game's font, because the kit restores all of them
	-- before a repaint.
	Paint = function(_, kit)
		local lines = {}
		for line in pairs(faced) do lines[#lines + 1] = line end
		for _, line in ipairs(lines) do Face(kit, line) end
		Dress(kit)
	end,
})
