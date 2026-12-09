-- Where a carried chat window would go, shown on the window it is over (the core's UI.Landing). That window lights
-- whole: softly with the mouse anywhere on it, in full on its header, where the carried one would join it. There
-- the shape of a tab stands where the carried one's will once let go, with its name and no other word.
-- Over a header it would join, the carried window fades right out (D.Over) and that window's stand comes over every
-- piece of the screen (Order.lua), so its tabs and the tab to come are read whatever lay on them.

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

-- The carried window `frame` is over the header of `onto`, which it would join. onto nil: it left.
function D.Over(frame, onto)
	local L = UI.Landing
	if L then L.Over(frame, onto, Each, Bring) end
end

-- The window `frame` lights: softly, or in full (the carried one would join it there).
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

-- The tab to come: `wide` by `tall`, its foot `x` along and `y` over `point` of `on`, with `tab`'s name.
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

-- (For its tests: the light, the tab, what they are set to, what is faded over what.)
function D.State()
	return UI.Landing.State()
end
