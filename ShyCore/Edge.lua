-- Shy.Edge: a light round the screen, worn in the look you picked for the family (Theme.Look), every edge alike:
--   forged    a solid rim with the family's brackets at the corners
--   steel     (Glass) a fine rim, your light along the top and the foot (the hover's light art)
--   clear     (Frosted) an etched pale line, the color a hair inside it
--   eclipse   a bright line with a wide halo falling in from it
--   stitched  a seam of stitches sewn in from a dark welt
--   riveted   a metal hairline, the color inside it, a rivet in each corner
-- Any other look wears the forged make. Under every look: a short dark fall, so the light reads on snow, and
-- the light's own fall in its color (normal blending, not added light).
--
-- One light at a time. Each thing that lights the edge has a light of its own, and the one with the lowest
-- order shows: a light asked for while a lower one is up isn't shown, and one that is up goes when a lower
-- one comes (a class's own light, order 1, before an alert's pulse).
--
--   local edge = Shy.Edge.New(order)
--   edge.Setup(onUpdate)               its frames, made once. onUpdate runs each frame while it is shown
--   edge.Dress()                       (again on SHY_THEME by itself: the look may have changed)
--   edge.Color(r, g, b)                only when it changed
--   edge.Strength(fall, rim, shade)    each layer's alpha
--   edge.Gate(alpha)                   over all of them: may be a secret the game evaluated (your rage)
--   edge.Shown(on) -> shown            false where a lower light holds the edge
--   edge.Look(), edge.Parts(), edge.Made()

local Shy = Shy
local UI = Shy.UI
local floor = math.floor
local ART = UI.LookArt

local E = {}
Shy.Edge = E

local CORNER = 64            -- the fall's corner pieces' size on screen (the halo's: HALO times it)
local HALO = 1.8
local EDGE_U = 1 - 1 / 128   -- the corner art's last column (and row): the edge's fall, stretched between corners
local BRACKET = 2            -- the forged corners: the family's bracket art at this many times its one size
local RIVET = 9              -- a rivet's size on screen
local SOFT, SHADE = Shy.MEDIA .. "EdgeSoft", Shy.MEDIA .. "EdgeShade"

local lights = {}            -- every light made, for the one that shows

-- Four corners and four edges of one corner art, laid round the frame.
local function Fall(parent, file, layer, list)
	local corners = {}
	local function Corner(point, l, r, t, b)
		local tex = parent:CreateTexture(nil, layer)
		tex:SetTexture(file)
		tex:SetTexCoord(l, r, t, b)
		tex:SetPoint(point)
		tex:SetSize(CORNER, CORNER)
		list[#list + 1] = tex
		corners[#corners + 1] = tex
		return tex
	end
	local tl = Corner("TOPLEFT", 0, 1, 0, 1)
	local tr = Corner("TOPRIGHT", 1, 0, 0, 1)
	local bl = Corner("BOTTOMLEFT", 0, 1, 1, 0)
	local br = Corner("BOTTOMRIGHT", 1, 0, 1, 0)
	local function Edge(a, aTo, b, bTo, l, r, t, bt)
		local tex = parent:CreateTexture(nil, layer)
		tex:SetTexture(file)
		tex:SetTexCoord(l, r, t, bt)
		tex:SetPoint("TOPLEFT", a, aTo)
		tex:SetPoint("BOTTOMRIGHT", b, bTo)
		list[#list + 1] = tex
	end
	Edge(tl, "TOPRIGHT", tr, "BOTTOMLEFT", EDGE_U, 1, 0, 1)         -- top
	Edge(bl, "TOPRIGHT", br, "BOTTOMLEFT", EDGE_U, 1, 1, 0)         -- foot
	Edge(tl, "BOTTOMLEFT", bl, "TOPRIGHT", 0, 1, EDGE_U, 1)         -- left
	Edge(tr, "BOTTOMLEFT", br, "TOPRIGHT", 1, 0, EDGE_U, 1)         -- right
	return corners
end

-- The look whose rim the edge wears: the look itself when it describes one (its `edgeRim`), else Forged.
local function RimLook(look)
	return UI.LookSays("edgeRim", look) and look or Shy.Theme.LOOK_DEFAULT
end
local function Rim(look)
	return UI.LookSays("edgeRim", RimLook(look))
end

-- A look's regions on a light's rim, made once.
local function Kit(rimF, look)
	local kit = { regions = {}, colored = {} }
	local function Add(region, colored)
		kit.regions[#kit.regions + 1] = region
		if colored then kit.colored[#kit.colored + 1] = region end
		region:Hide()
		return region
	end
	-- A line `width` thick, `inset` in from the screen's edges, as four strips (the sides between the top and
	-- the foot, so no corner is drawn twice).
	local function Lines(width, inset, colored, layer, sub)
		local strips = {}
		for i = 1, 4 do
			local t = Add(rimF:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0), colored)
			t:SetColorTexture(1, 1, 1)
			strips[i] = t
		end
		local top, foot, left, right = strips[1], strips[2], strips[3], strips[4]
		top:SetPoint("TOPLEFT", inset, -inset)
		top:SetPoint("TOPRIGHT", -inset, -inset)
		top:SetHeight(width)
		foot:SetPoint("BOTTOMLEFT", inset, inset)
		foot:SetPoint("BOTTOMRIGHT", -inset, inset)
		foot:SetHeight(width)
		left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
		left:SetPoint("BOTTOMLEFT", foot, "TOPLEFT")
		left:SetWidth(width)
		right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
		right:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
		right:SetWidth(width)
		return strips
	end
	local function Tone(strips, r, g, b, a)
		for _, t in ipairs(strips) do t:SetVertexColor(r, g, b, a) end
	end

	-- Its rim as the look describes it (its `edgeRim`): each line, the hover's light, what stands at the corners.
	local rim = Rim(look)
	for _, line in ipairs(rim.lines) do
		local strips = Lines(line[1], line[2], line[3])
		local tone = line.tone
		if type(tone) == "function" then
			Tone(strips, tone())
		elseif tone then
			Tone(strips, tone[1], tone[2], tone[3], tone[4])
		end
	end
	if rim.lights then
		-- The hover's light, along the top and (turned over) the foot.
		for _, foot in ipairs({ false, true }) do
			local light = Add(rimF:CreateTexture(nil, "ARTWORK", nil, 1), true)
			light:SetTexture(ART.LIGHT)
			light:SetBlendMode("ADD")
			light:SetHeight(ART.LIGHT_H * 1.5)
			if foot then
				light:SetTexCoord(0, 1, 1, 0)
				light:SetPoint("BOTTOMLEFT", ART.LIGHT_IN, 0)
				light:SetPoint("BOTTOMRIGHT", -ART.LIGHT_IN, 0)
			else
				light:SetPoint("TOPLEFT", ART.LIGHT_IN, 0)
				light:SetPoint("TOPRIGHT", -ART.LIGHT_IN, 0)
			end
		end
	end
	if rim.corners == "rivet" then
		local RC, s = ART.RIVET_CELLS, 12                  -- the cell drawn for a rivet 12 pixels across
		local u = (s - RC.least) * (s + RC.least + 1) / 2
		local v0 = 3 * (RC.most + 1)                        -- the row whose middle sits on a texel both ways
		for _, def in ipairs(UI.BRACKETS) do
			local t = Add(rimF:CreateTexture(nil, "OVERLAY"), false)
			t:SetTexture(ART.RIVET)
			t:SetTexCoord(u / RC.w, (u + s) / RC.w, v0 / RC.h, (v0 + s) / RC.h)
			t:SetSize(RIVET, RIVET)
			local x = def[1]:find("LEFT") and 4 or -4
			local y = def[1]:find("TOP") and -4 or 4
			t:SetPoint(def[1], x, y)
		end
	elseif rim.corners == "bracket" then
		-- The family's brackets at the corners.
		for _, def in ipairs(UI.BRACKETS) do
			local t = Add(rimF:CreateTexture(nil, "OVERLAY"), true)
			UI.Mipped(t, UI.BRACKET)
			t:SetTexCoord(def[2], def[3], def[4], def[5])
			t:SetSize(UI.BRACKET_SIZE * BRACKET, UI.BRACKET_SIZE * BRACKET)
			t:SetPoint(def[1])
		end
	end
	return kit
end

-- An alpha in the screen's 8-bit steps.
local function Step(a)
	return floor(a * 255 + 0.5)
end

function E.New(order)
	local L = { order = order or 50 }
	local root, gate, shadeF, fallF, rimF
	local shade, fall = {}, {}
	local parts = {}             -- look -> { regions = {}, colored = {} }
	local worn                   -- the look dressed now
	local glow = 0.6             -- how strong its light falls (its rim's `glow`), read as it is dressed
	local color = { -1, -1, -1 }
	local alphas = { -1, -1, -1 }
	local fallCorners

	function L.Dress()
		if not root then return end
		local look = Shy.Theme.Look()
		look = RimLook(look)
		if look ~= worn then
			if worn and parts[worn] then
				for _, region in ipairs(parts[worn].regions) do region:Hide() end
			end
			local kit = parts[look]
			if not kit then
				kit = Kit(rimF, look)
				parts[look] = kit
			end
			for _, region in ipairs(kit.regions) do region:Show() end
			worn = look
			local rim = Rim(look)
			local size = rim.halo and CORNER * HALO or CORNER
			for _, corner in ipairs(fallCorners) do corner:SetSize(size, size) end
			-- (Its light falls as this look's does: laid again at the next strength, whatever it is.)
			glow = rim.glow or 0.6
			alphas[1] = -1
		end
		-- The color is laid again on the new look's regions.
		color[1] = -1
	end

	function L.Look()
		return worn
	end

	function L.Made()
		return root ~= nil
	end

	function L.Color(r, g, b)
		-- In the screen's 8-bit steps: a glide that moves nothing visible sets nothing.
		local q = math.floor
		if q(r * 255) == color[1] and q(g * 255) == color[2] and q(b * 255) == color[3] then return end
		color[1], color[2], color[3] = q(r * 255), q(g * 255), q(b * 255)
		for _, tex in ipairs(fall) do tex:SetVertexColor(r, g, b) end
		for _, region in ipairs(parts[worn].colored) do region:SetVertexColor(r, g, b) end
	end

	-- (Every frame while a light breathes: each layer set only when it moves a step of the screen's.)
	function L.Strength(fallA, rimA, shadeA)
		local f, r, s = Step(fallA), Step(rimA), Step(shadeA)
		if f ~= alphas[1] then alphas[1] = f; fallF:SetAlpha(fallA * glow) end
		if r ~= alphas[2] then alphas[2] = r; rimF:SetAlpha(rimA) end
		if s ~= alphas[3] then alphas[3] = s; shadeF:SetAlpha(shadeA) end
	end

	-- How much of the light comes through, over the rest: a plain number, or the game's own answer handed on as
	-- it is (your rage through a curve, which the game may keep secret in a fight).
	function L.Gate(alpha)
		gate:SetAlpha(alpha)
	end

	function L.Shown(on)
		if not on then
			root:Hide()
			return false
		end
		for _, other in ipairs(lights) do
			if other ~= L and other.Up() then
				if other.order <= L.order then
					root:Hide()
					return false
				end
				other.Shown(false)
			end
		end
		root:Show()
		return true
	end

	function L.Up()
		return root ~= nil and root:IsShown()
	end

	-- The layers, for the tests: the fall's textures and the root.
	function L.Parts()
		return { root = root, gate = gate, fall = fall, shade = shade, look = worn and parts[worn] }
	end

	function L.Setup(onUpdate)
		if root then return end
		root = CreateFrame("Frame", nil, UIParent)
		root:SetAllPoints()
		root:SetFrameStrata("BACKGROUND")
		root:SetFrameLevel(0)
		root:EnableMouse(false)
		root:Hide()
		gate = CreateFrame("Frame", nil, root)
		gate:SetAllPoints()
		shadeF = CreateFrame("Frame", nil, gate)
		shadeF:SetAllPoints()
		fallF = CreateFrame("Frame", nil, gate)
		fallF:SetAllPoints()
		rimF = CreateFrame("Frame", nil, gate)
		rimF:SetAllPoints()
		Fall(shadeF, SHADE, "BACKGROUND", shade)
		for _, tex in ipairs(shade) do tex:SetVertexColor(0, 0, 0) end
		fallCorners = Fall(fallF, SOFT, "BORDER", fall)
		root:SetScript("OnUpdate", onUpdate)
		L.Dress()
		Shy:On("SHY_THEME", L.Dress)
	end

	lights[#lights + 1] = L
	return L
end
