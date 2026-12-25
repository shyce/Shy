-- ShyCore's shared window parts (Shy.Shop), with errors printed as ShySkin, plus gamepad keys for our windows that sit
-- inside one of Blizzard's. ShyCore doesn't show its key hints under those unless UI.PadHost is called on them.
--   Shop.Pad(box, keys)                 keys = { A = action, ... }, with actions as in UI.PadAction. B is optional.
--   Shop.Step(box, panel, to, back)     moves the pad to `to`. B then returns to `back` instead of closing. `panel` is
--                                       Blizzard's window.
--   Shop.Tabs(strip, after) -> LB, RB   actions that switch tabs. `strip` can be a function that returns it. `after` runs
--                                       once a tab opens.

local ADDON, ns = ...
local UI = Shy.UI

local Shop = setmetatable({}, { __index = Shy.Shop })
ns.Shop = Shop

function Shop.Try(module, draw)
	return Shy.Shop.Try(module, draw, function(text) ns.T:Print(text) end)
end

local steps = setmetatable({}, { __mode = "k" })   -- window -> { to, back }, the last Shop.Step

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

-- Returns the next tab that can be opened, or nil. `dir` is -1 or 1.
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
