-- Shows where a carried chat window would land, on the window under it (the core's UI.Landing).
-- Over a header it would join, the carried window fades out (D.Over). The target is raised over the screen
-- (Order.lua) so its tabs and the tab preview stay readable.

local ADDON, ns = ...
local UI = Shy.UI

local D = {}
ns.Drop = D

local function Each(frame, fade)
	local O = ns.Order
	if O then O.Each(frame, fade) end
end

local function Bring(onto)
	local O = ns.Order
	if not O then return end
	if onto then O.Bring(onto) else O.Back() end
end

-- `frame` is over the header of `onto`, which it would join. `onto` is nil when it leaves.
function D.Over(frame, onto)
	local L = UI.Landing
	if L then L.Over(frame, onto, Each, Bring) end
end

-- Lights `frame` softly, or in full when the carried window would join it there.
function D.Light(frame, full)
	local L = UI.Landing
	if not L then return end
	local housing = Shy.HUD.HousingOf(frame)
	if housing then
		L.Light(frame, full, housing, 0)
	else
		local look = ns.Look
		L.Light(frame, full, frame.Background, look.STRIP + look.STRIP_FOOT)
	end
end

-- The tab preview, `wide` by `tall`. Its bottom sits `x` along and `y` up from `point` of `on`. Shows `tab`'s name.
function D.Tab(on, point, x, y, wide, tall, tab)
	local L = UI.Landing
	if L then L.Tab(on, point, x, y, wide, tall, tab and tab:GetFontString()) end
end

function D.NoTab()
	local L = UI.Landing
	if L then L.NoTab() end
end

function D.Off()
	local L = UI.Landing
	if L then L.Off() end
end

function D.Gone()
	local L = UI.Landing
	if L then L.Gone() end
end

-- For tests: the light, the tab and what is faded over what.
function D.State()
	return UI.Landing.State()
end
