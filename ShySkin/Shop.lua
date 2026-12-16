-- The shop's parts are ShyCore's (Shy.Shop, Shop.lua there: the attic, the desk, buttons, steppers and the rest); a
-- failed draw says so here in ShySkin's voice.
--
-- Gamepad: the keys of a window of ours standing in a game window (a desk, the mailbox, the professions). The core
-- lays its footer under a window it was handed itself; one standing in the game's is said as under a host
-- (UI.PadHost), so what A, X, Y and the shoulders do there shows too. B says Close, or Back where a step ends.
--   Shop.Pad(box, keys)              keys: { A = action, X = action, ... } as UI.PadAction takes them, on the window
--   Shop.Step(box, panel, to, back)  UI.PadStep from `back` on to `to`; B says Back while the pad is there
--   Shop.Tabs(strip, after) -> LB, RB   the shoulders for a UI.Tabs strip in such a window (strip: or function() ->
--                                    one); after(): once a tab is opened (the pad put on what the page shows)

local ADDON, ns = ...
local UI = Shy.UI

local Shop = setmetatable({}, { __index = Shy.Shop })
ns.Shop = Shop

function Shop.Try(module, draw)
	return Shy.Shop.Try(module, draw, function(text) ns.T:Print(text) end)
end

local steps = setmetatable({}, { __mode = "k" })   -- window -> { to, back }: the step the pad is on

function Shop.Pad(box, keys)
	local step = steps[box] or {}
	steps[box] = step
	UI.PadHost(box, {})
	for key, action in pairs(keys) do UI.PadAction(box, key, action) end
	if keys.B then return end
	UI.PadAction(box, "B", { text = function(at)
		if at == step.to then return BACK end
		if at == step.back then step.to, step.back = nil, nil end
		return CLOSE
	end })
end

function Shop.Step(box, panel, to, back)
	if not UI.PadOn() then return end
	local step = steps[box]
	if step then step.to, step.back = to, back end
	UI.PadStep(panel, to, back)
end

-- The open tab's neighbour that way that can be opened, or nil.
local function Neighbour(strip, dir)
	if type(strip) == "function" then strip = strip() end
	local i = strip and strip:IsVisible() and strip.selected
	if not i then return nil end
	local j = i + dir
	while strip.tabs[j] do
		local t = strip.tabs[j]
		if t:IsShown() and not t.locked then return t end
		j = j + dir
	end
end

function Shop.Tabs(strip, after)
	local function Side(dir)
		return {
			text = function()
				local t = Neighbour(strip, dir)
				return t and t.text and t.text:GetText() or nil
			end,
			run = function()
				local t = Neighbour(strip, dir)
				if not t then return end
				t:Click()
				if after then after() end
			end,
		}
	end
	return Side(-1), Side(1)
end
