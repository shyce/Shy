-- Shy.Head: what drawing a unit's head as a round portrait takes. A model takes no mask, so the head is drawn in
-- strips, each clipped by a frame of its own to a band of the circle (Strips): the strips meet inside it, and nothing
-- reaches past it.
--
--   Shy.Head.Strips(r, R) -> { { bottom, top, half width }, ... }   the bands of a circle r across, none past R
--   Shy.Head.Light() -> light                                       a head's light, for PlayerModel:SetLight
--   Shy.Head.Refocus(model) -> bool                                 framed again where it's drawn at a new size

local Head = {}
Shy.Head = Head

-- The game frames a model's camera for the size it is drawn at, and keeps it when that changes (its frame sized, or a
-- frame it hangs from scaled): the head then shrinks into the bottom left corner. Framed again when it is drawn at
-- another size than it was framed at. The caller sets its own zoom and turn again after.
function Head.Refocus(model)
	local w, h, s = model:GetWidth(), model:GetHeight(), model:GetEffectiveScale()
	if issecretvalue(w) or issecretvalue(h) or issecretvalue(s) then return false end
	w, h = w * s, h * s
	if model.shyFocusW and math.abs(model.shyFocusW - w) < 0.01 and math.abs(model.shyFocusH - h) < 0.01 then
		return false
	end
	model.shyFocusW, model.shyFocusH = w, h
	model:RefreshCamera()
	return true
end

-- From the front and a little left and above, warm, the shadow side kept soft. Made when the first head is.
local LIGHT = { point = { -1, 0.4, -0.35 }, ambient = { 0.7, 0.78, 0.78, 0.82 }, diffuse = { 0.8, 1, 0.96, 0.9 } }

function Head.Light()
	if not LIGHT.made then
		local a, d, p = LIGHT.ambient, LIGHT.diffuse, LIGHT.point
		LIGHT.made = { omnidirectional = false, point = CreateVector3D(p[1], p[2], p[3]),
			ambientIntensity = a[1], ambientColor = CreateColor(a[2], a[3], a[4]),
			diffuseIntensity = d[1], diffuseColor = CreateColor(d[2], d[3], d[4]) }
	end
	return LIGHT.made
end

-- The middle band is as wide as the circle; each further one as wide as the circle is at its near edge, and as tall
-- as that width allows inside R.
function Head.Strips(r, R)
	local out = {}
	local h = math.sqrt(math.max(0, R * R - r * r))
	out[1] = { -h, h, r }
	local y = h
	while y < r do
		local w = math.sqrt(r * r - y * y)
		local up = math.min(r, math.sqrt(R * R - w * w))
		out[#out + 1] = { y, up, w }
		out[#out + 1] = { -up, -y, w }
		y = up
	end
	return out
end
