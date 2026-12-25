-- Slabs: one long stone piece behind the main bar, the menu and the bags, with a cell for each button. Rails along the
-- top hold the experience bars. Only looks with a `slab` field have one (UI\Looks.lua), cut from the look's art.
--
-- This file draws a slab and keeps what it holds. The caller decides both.
--
--   Shy.Housings.Slab(frame, parts, k, look)   draws it along the bottom of `frame`. k: units per texel. parts nil: hides
--                                        it. look: draws that look's slab untinted, for a preview (nil: the current look)
--     parts   left to right, each { kind, x0, x1, ... }, x in units from the frame's left:
--               "bar", n        the main bar with n buttons, both ends included, Shy.Housings.SlabBar(n, k) wide
--               "cell", i, n    a cell for the i-th of n bags (or the key ring), any width
--               "board"         the plain stretch behind the menu, any width
--               "arrows"        the page arrows' cell
--               "post"          the divider between two pieces
--               "finish"        the right end
--   Shy.Housings.SlabBar(n, k, look) -> width, first, step   sizes of a "bar" part with n buttons. first: from its left to
--                                        the middle of the first button. step: from one button's middle to the next
--   Shy.Housings.HoldSlab(def)           sets what the slab holds, nil for no slab: { bar1 = true, MicroMenu = true,
--                                        BagsBar = true, rails = { [frame] = row }, on = its frame, k = its scale }.
--                                        Rows count up from 1, the lowest
--   Shy.Housings.SlabHolds(name) -> on   the slab holds that piece, so the piece shows no frame
--   Shy.Housings.SlabRail(frame) -> region   the rail that frame goes in, nil for none
--   Shy.Housings.SlabRailed() -> on      whether any rail is used
--   Bus "SHY_SLAB" when what it holds changes, then "SHY_HUD_THEIRS", which updates the pieces' frames.

local Shy = Shy
local UI = Shy.UI
local Housings = Shy.Housings
local floor, min, abs = math.floor, math.min, math.abs

local LAYER, SUBLEVEL = "BACKGROUND", -3
local SAME = 0.01   -- in units: differences below this are ignored
local CELLS = 12    -- in a whole bar

local function Art(look) return UI.LookSays("slab", look) end

-- Draws texels u0 to u1 between x0 and x1. The art is split into sheets S.SHEET texels wide, so this can take
-- several textures.
local function Cut(d, S, u0, u1, x0, x1)
	local per = (x1 - x0) / (u1 - u0)
	local u = u0
	while u < u1 do
		local sheet = floor(u / S.SHEET)
		local to = min(u1, (sheet + 1) * S.SHEET)
		d.used = d.used + 1
		local t = d[d.used]
		if not t then
			t = d.frame:CreateTexture(nil, LAYER, nil, SUBLEVEL)
			d[d.used] = t
		end
		local own = Shy.Slot.GameWear(t, S.art:format(sheet + 1), d.look)
		local l, w = own.leftTexCoord, own.rightTexCoord - own.leftTexCoord
		local a, b = u / S.SHEET - sheet, to / S.SHEET - sheet
		t:SetTexCoord(l + w * a, l + w * b, own.topTexCoord, own.bottomTexCoord)
		-- A preview ignores your theme's tint.
		if d.look then
			t:SetDesaturated(false)
			t:SetVertexColor(1, 1, 1)
		else
			Shy.Slot.BarMetal(t)
		end
		t:SetDrawLayer(LAYER, SUBLEVEL + (u0 == S.parts.post[1] and 1 or 0))   -- a post can lap over the part beside it
		t:ClearAllPoints()
		t:SetPoint("BOTTOMLEFT", d.frame, "BOTTOMLEFT", x0 + (u - u0) * per, 0)
		t:SetPoint("TOPRIGHT", d.frame, "BOTTOMLEFT", x0 + (to - u0) * per, S.TALL * d.k)
		t:Show()
		u = to
	end
end

-- Draws texels u0 to u1 at any width: `left` and `right` texels at the ends keep their size, the middle stretches.
local function Ends(d, S, u0, u1, left, right, x0, x1)
	local k = d.k
	local room = (x1 - x0) / k
	if abs(room - (u1 - u0)) < SAME or room <= left + right then return Cut(d, S, u0, u1, x0, x1) end
	Cut(d, S, u0, u0 + left, x0, x0 + left * k)
	Cut(d, S, u0 + left, u1 - right, x0 + left * k, x1 - right * k)
	Cut(d, S, u1 - right, u1, x1 - right * k, x1)
end

local DRAW = {}
function DRAW.bar(d, S, x0, x1, n)
	local P = S.parts.bar
	if n >= CELLS then return Cut(d, S, P[1], P[2], x0, x1) end
	-- The first n - 1 cells, then the art's last cell with the bar's end.
	local u = P[1] + P.lead + (n - 1) * S.PITCH
	local at = x0 + (u - P[1]) * d.k
	Cut(d, S, P[1], u, x0, at)
	Cut(d, S, P[1] + P.lead + (CELLS - 1) * S.PITCH, P[2], at, x1)
end
function DRAW.cell(d, S, x0, x1, i, n)
	local P = S.parts.cell
	-- The art's last cell is only for the last bag. The others repeat.
	local j = i == n and P.n - 1 or (i - 1) % (P.n - 1)
	local u = P[1] + j * S.PITCH
	local room = (x1 - x0) / d.k
	-- Too narrow for the art: cut the middle out and keep the right edge.
	if room < S.PITCH - SAME and room > P.right then
		Cut(d, S, u, u + room - P.right, x0, x1 - P.right * d.k)
		return Cut(d, S, u + S.PITCH - P.right, u + S.PITCH, x1 - P.right * d.k, x1)
	end
	Ends(d, S, u, u + S.PITCH, P.right, P.right, x0, x1)
end
function DRAW.board(d, S, x0, x1)
	local P = S.parts.board
	Ends(d, S, P[1], P[2], P.keep, P.keep, x0, x1)
end
local function Whole(kind)
	return function(d, S, x0, x1)
		local P = S.parts[kind]
		Cut(d, S, P[1], P[2], x0, x1)
	end
end
DRAW.arrows, DRAW.post, DRAW.finish = Whole("arrows"), Whole("post"), Whole("finish")

local drawn = setmetatable({}, { __mode = "k" })   -- frame -> its textures
function Housings.Slab(frame, parts, k, look)
	local d, S = drawn[frame], Art(look)
	if not (parts and S) then
		for _, t in ipairs(d or {}) do t:Hide() end
		return
	end
	if not d then
		d = { frame = frame }
		drawn[frame] = d
	end
	d.used, d.k, d.look = 0, k, look
	for _, p in ipairs(parts) do
		if p[3] - p[2] > SAME then DRAW[p[1]](d, S, p[2], p[3], p[4], p[5]) end
	end
	for i = d.used + 1, #d do d[i]:Hide() end
end

function Housings.SlabBar(n, k, look)
	local S = Art(look)
	local P = S.parts.bar
	local foot = P[2] - P[1] - P.lead - CELLS * S.PITCH
	return (P.lead + n * S.PITCH + foot) * k, (P.lead + S.PITCH / 2) * k, S.PITCH * k
end

---------------------------------------------------------------------------
-- What it holds
---------------------------------------------------------------------------

local held
local rails = {}   -- row -> an empty frame along the slab's top
local NAMES = { "bar1", "MicroMenu", "BagsBar" }

-- Art() is nil once you switch to a look without a slab. `held` is only cleared later, by whoever set it.
function Housings.SlabHolds(name) return held ~= nil and held[name] == true and Art() ~= nil end

function Housings.SlabRail(frame)
	local row = held and Art() and held.rails[frame]
	return row and rails[row] or nil
end
function Housings.SlabRailed() return held ~= nil and next(held.rails) ~= nil and Art() ~= nil end

local function Same(a, b)
	if not (a and b) then return a == b end
	for _, name in ipairs(NAMES) do
		if (a[name] == true) ~= (b[name] == true) then return false end
	end
	for frame, row in pairs(a.rails) do if b.rails[frame] ~= row then return false end end
	for frame, row in pairs(b.rails) do if a.rails[frame] ~= row then return false end end
	return true
end

function Housings.HoldSlab(def)
	if def then
		local S = Art()
		local tall = S.RAIL * def.k
		for _, row in pairs(def.rails) do
			local rail = rails[row]
			if not rail then
				rail = CreateFrame("Frame", nil, def.on)
				rail:EnableMouse(false)
				rails[row] = rail
			end
			local y = S.TALL * def.k + (row - 1) * tall
			if rail.shyOn ~= def.on or rail.shyY ~= y or rail.shyTall ~= tall then
				rail.shyOn, rail.shyY, rail.shyTall = def.on, y, tall
				rail:ClearAllPoints()
				rail:SetPoint("BOTTOMLEFT", def.on, "BOTTOMLEFT", 0, y)
				rail:SetPoint("BOTTOMRIGHT", def.on, "BOTTOMRIGHT", 0, y)
				rail:SetHeight(tall)
			end
		end
	end
	local same = Same(held, def)
	held = def
	if same then return end
	Shy:Fire("SHY_SLAB")
	Shy:Fire("SHY_HUD_THEIRS")
end
