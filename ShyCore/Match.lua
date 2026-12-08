-- Shy.HUD.Match: one piece made as wide, as tall, or both, as another you click.
--
-- Pick a piece, choose what to match (the strip's Match), then click the piece to match. The one under the
-- mouse lights and says what it would give. A click takes it; Esc, a click on nothing or on the piece itself
-- lets go. Nothing happens by resting the mouse.
--
-- The size is given the way a handle gives it (HUD.SizeTo): a piece that flows takes it exactly, a game frame
-- the engine sizes takes it within its bounds, and one that only scales takes the nearest size and says so.
--
--   Match.Begin(box, what)   what: "w", "h" or "wh"
--   Match.End()              let go of, nothing changed
--   Match.Now() -> box, what the match in hand, or nil
--   Match.Take(target) -> width, height, how, near   as a click on `target` does: the size `box` has after, how
--                            it took it, and near: true where that isn't quite the size asked for. Nil: it can't
--   Match.Words(what)        "width", "height", "size"
-- Bus: "SHY_HUD_MATCH" (box, what) as one begins, (nil) as it ends; (nil, nil, said) with what came of it.

local Shy = Shy
local HUD = Shy.HUD
local Act = HUD.Act

local M = { WORDS = { w = "width", h = "height", wh = "size" } }
HUD.Match = M

local from, what   -- the piece being sized, and which way
local lit          -- the piece lit under the mouse
local catcher

function M.Words(way) return M.WORDS[way] end

function M.Now() return from, what end

local function Whole(v) return math.floor(v + 0.5) end

-- What a piece would give: "Width 240", "Height 60", "240 by 60".
local function Gives(target)
	local _, _, w, h = Act.Rect(HUD.FaceFor(target, from))
	if not w then return nil end
	if what == "w" then return "Width " .. Whole(w) end
	if what == "h" then return "Height " .. Whole(h) end
	return Whole(w) .. " by " .. Whole(h)
end

local function Unlight()
	if not lit then return end
	lit = nil
	HUD.Light(nil)
end

function M.End(said)
	if not from then return end
	from, what = nil, nil
	Unlight()
	if catcher then catcher:Hide() end
	Shy:Fire("SHY_HUD_MATCH", nil, nil, said)
end

function M.Begin(box, way)
	if not (box and M.WORDS[way]) or not HUD.IsUnlocked() then return end
	if from then M.End() end
	from, what = box, way
	if not catcher then
		-- Under every mover and over the world: a click that lands on nothing lets go.
		catcher = CreateFrame("Frame", nil, UIParent)
		catcher:SetAllPoints()
		catcher:SetFrameStrata("BACKGROUND")
		catcher:SetFrameLevel(2)
		catcher:EnableMouse(true)
		catcher:SetScript("OnMouseDown", function() M.End() end)
	end
	catcher:Show()
	Shy:Fire("SHY_HUD_MATCH", box, way)
end

function M.Take(target)
	if not (from and target and HUD.SizeTo) or target == from then return nil end
	local _, _, tw, th = Act.Rect(HUD.FaceFor(target, from))
	if not tw then return nil end
	local box, way = from, what
	local wide, tall = way ~= "h" and tw or nil, way ~= "w" and th or nil
	local w, h, how = HUD.SizeTo(box, wide, tall)
	if not w then return nil end
	local near = (wide ~= nil and math.abs(w - wide) >= 1) or (tall ~= nil and math.abs(h - tall) >= 1)
	if HUD.Undo then HUD.Undo.Note(box, "matched") end
	-- (A piece that scales changed both ways, whichever was asked: said, with the size it has now.)
	local said
	if how == "scale" then
		said = "It only scales: " .. Whole(w) .. " by " .. Whole(h)
	elseif near then
		said = "As near as it goes: " .. Whole(w) .. " by " .. Whole(h)
	end
	M.End(said)
	return w, h, how, near
end

-- A press on a mover while a match is in hand is the click that takes it (or, on the piece itself, lets go).
local Press = HUD.OnPress
function HUD.OnPress(box)
	if from then
		if box == from then M.End() else M.Take(box) end
		return true
	end
	return Press ~= nil and Press(box) or false
end

-- The piece under the mouse lights, with what it would give.
local Looked = HUD.OnLook
function HUD.OnLook(box)
	if Looked then Looked(box) end
	if not from then return end
	local over = box ~= from and box.mover ~= nil and box.mover.over == true
	if over then
		local words = Gives(box)
		if words then
			lit = box
			HUD.Light(box, words)
		end
	elseif lit == box then
		Unlight()
	end
end

local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	if from and key == "ESCAPE" then
		M.End()
		return true
	end
	return Keys ~= nil and Keys(key) or false
end

Shy:On("SHY_HUD_LAYOUT", function() M.End() end)
