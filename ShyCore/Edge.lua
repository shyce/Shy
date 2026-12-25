-- Shy.Edge: a light around the edge of the screen, drawn in your theme's look.
--
-- Three layers: the shade (a dark fade behind it, so it shows on snow), the fall (its color fading inward) and the
-- rim (lines and corners). A look describes its rim with `edgeRim`. Looks without one use Forged's.
--
-- Only one light shows at a time, the one with the lowest order. A class addon's light has order 1.
--
--   local edge = Shy.Edge.New(order)
--   edge.Setup(onUpdate)               makes the frames. Call it before Color, Strength, Gate or Shown
--   edge.Dress()                       draws it in the current look. Runs by itself when the theme changes
--   edge.Color(r, g, b)
--   edge.Strength(fall, rim, shade)    each layer's alpha
--   edge.Gate(alpha)                   alpha for all of it. Can be a secret value
--   edge.Shown(on) -> shown            false if a light with a lower or equal order is up. A light hidden by a lower
--                                      one doesn't come back by itself: call Shown again
--   edge.Up()                          whether it's showing
--   edge.Look(), edge.Parts(), edge.Made()   the look it's drawn in, its textures, and whether Setup has run

local Shy = Shy
local UI = Shy.UI
local floor = math.floor
local ART = UI.LookArt

local E = {}
Shy.Edge = E

local CORNER = 64            -- how far the fall reaches in from the edge
local HALO = 1.8             -- how much further for a look with `halo`
local EDGE_U = 1 - 1 / 128   -- the corner art's last column and row, stretched along the edges
local BRACKET = 2            -- scale of the corner brackets
local RIVET = 9
local SOFT, SHADE = Shy.MEDIA .. "EdgeSoft", Shy.MEDIA .. "EdgeShade"

local lights = {}

-- Draws a fade around the frame from one corner texture. Adds its textures to `list` and returns the corners.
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
	Edge(bl, "TOPRIGHT", br, "BOTTOMLEFT", EDGE_U, 1, 1, 0)         -- bottom
	Edge(tl, "BOTTOMLEFT", bl, "TOPRIGHT", 0, 1, EDGE_U, 1)         -- left
	Edge(tr, "BOTTOMLEFT", br, "TOPRIGHT", 1, 0, EDGE_U, 1)         -- right
	return corners
end

local function RimLook(look)
	return UI.LookSays("edgeRim", look) and look or Shy.Theme.LOOK_DEFAULT
end
local function Rim(look)
	return UI.LookSays("edgeRim", RimLook(look))
end

-- Draws a look's rim on rimF, hidden. `colored` lists the textures that take the light's color.
local function Kit(rimF, look)
	local kit = { regions = {}, colored = {} }
	local function Add(region, colored)
		kit.regions[#kit.regions + 1] = region
		if colored then kit.colored[#kit.colored + 1] = region end
		region:Hide()
		return region
	end
	-- A line `width` thick around the screen, `inset` from its edges. The sides stop short of the top and bottom, or
	-- the corners would be drawn twice.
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
		-- Along the top, and flipped along the bottom.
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
		-- The sheet has a cell for each rivet size. This is the 12 pixel one, in the row centered on a texel.
		local RC, s = ART.RIVET_CELLS, 12
		local u = (s - RC.least) * (s + RC.least + 1) / 2
		local v0 = 3 * (RC.most + 1)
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

-- The screen only shows 256 levels, so changes smaller than that are skipped.
local function Step(a)
	return floor(a * 255 + 0.5)
end

function E.New(order)
	local L = { order = order or 50 }
	local root, gate, shadeF, fallF, rimF
	local shade, fall = {}, {}
	local parts = {}             -- look -> { regions = {}, colored = {} }
	local worn                   -- the look it's drawn in
	local glow = 0.6             -- multiplies the fall's alpha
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
			glow = rim.glow or 0.6
			alphas[1] = -1   -- makes the next Strength set it
		end
		color[1] = -1   -- makes the next Color set it
	end

	function L.Look()
		return worn
	end

	function L.Made()
		return root ~= nil
	end

	function L.Color(r, g, b)
		local q = math.floor
		if q(r * 255) == color[1] and q(g * 255) == color[2] and q(b * 255) == color[3] then return end
		color[1], color[2], color[3] = q(r * 255), q(g * 255), q(b * 255)
		for _, tex in ipairs(fall) do tex:SetVertexColor(r, g, b) end
		for _, region in ipairs(parts[worn].colored) do region:SetVertexColor(r, g, b) end
	end

	-- Runs every frame while a light pulses.
	function L.Strength(fallA, rimA, shadeA)
		local f, r, s = Step(fallA), Step(rimA), Step(shadeA)
		if f ~= alphas[1] then alphas[1] = f; fallF:SetAlpha(fallA * glow) end
		if r ~= alphas[2] then alphas[2] = r; rimF:SetAlpha(rimA) end
		if s ~= alphas[3] then alphas[3] = s; shadeF:SetAlpha(shadeA) end
	end

	-- On a separate frame, so a secret alpha (your rage in combat) never has to be read or multiplied.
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
