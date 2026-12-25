-- Shy.HUD.Match: makes one piece the size of another you click, in Edit Mode.
--
-- After Begin, the piece under the mouse lights up with the size you'd get, and a click takes it. Esc, or a click on
-- the piece itself or on nothing, cancels.
--
--   Match.Begin(box, what)   what: "w", "h" or "wh"
--   Match.End()              cancels
--   Match.Now() -> box, what the piece being sized, or nil
--   Match.Take(target) -> width, height, how, near   gives the piece target's size. Returns the size it has now, `how`
--                            from HUD.SizeTo, and near: true if it couldn't match exactly. nil if it can't be sized
--   Match.Words(what)        "width", "height" or "size"
-- Bus: "SHY_HUD_MATCH" (box, what) when one starts, (nil, nil, said) when it ends. said: a message for you, or nil.

local Shy = Shy
local HUD = Shy.HUD
local Act = HUD.Act

local M = { WORDS = { w = "width", h = "height", wh = "size" } }
HUD.Match = M

local from, what   -- Begin's box and what
local lit          -- the piece under the mouse
local catcher

function M.Words(way) return M.WORDS[way] end

function M.Now() return from, what end

local function Whole(v) return math.floor(v + 0.5) end

-- "Width 240", "Height 60" or "240 by 60"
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
		-- Behind every piece, so it only gets clicks on nothing.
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
	-- Scaling changes both ways even when you asked for one, so say what it is now.
	local said
	if how == "scale" then
		said = "It only scales: " .. Whole(w) .. " by " .. Whole(h)
	elseif near then
		said = "As near as it goes: " .. Whole(w) .. " by " .. Whole(h)
	end
	M.End(said)
	return w, h, how, near
end

-- HUD.OnPress, OnLook and KeyDown are chains: each file calls the one that was there before.
local Press = HUD.OnPress
function HUD.OnPress(box)
	if from then
		if box == from then M.End() else M.Take(box) end
		return true
	end
	return Press ~= nil and Press(box) or false
end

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
