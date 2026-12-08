-- On the cockpit's power bar: the mark at what your main ability costs, and the spark of the five seconds after
-- a spell in which spirit gives no mana back. Both are ShyCore's (Shy.Cost, Shy.Regen), the same drawing a unit
-- frame's power bar wears; this gives them a place. A druid's own mana bar, under the two bars in a form, gets
-- both as well.
--
-- The place is a frame of ours laid by the cockpit's plan where the display's power bar stands, over the
-- display, never anchored to it. It is laid again only as the cockpit draws (Cockpit.lua calls Fight.Lay), and
-- moves only when the plan's rect did. Away while the cockpit doesn't hold the display.
--
--   Fight.Lay()        Fight.Pieces() -> { power = frame, mana = frame }   (each: .mark, .spark; for the tests)

local ADDON, ns = ...

local F = {}
ns.Fight = F

local OVER = 4               -- frame levels over the display's own bar
local pieces = {}

local function Always() return true end

local function Piece(key)
	local f = pieces[key]
	if f then return f end
	f = CreateFrame("Frame", nil, UIParent)
	f:EnableMouse(false)
	f:Hide()
	local own = key == "mana"
	if Shy.Cost then f.mark = Shy.Cost.Mark(f, own and { power = Enum.PowerType.Mana } or nil) end
	if Shy.Regen then f.spark = Shy.Regen.Spark(f, own and { mana = Always } or nil) end
	pieces[key] = f
	return f
end

-- Over the display's bar, whatever layer the game gives it.
local function Over(f, bar)
	local strata, level = bar:GetFrameStrata(), bar:GetFrameLevel()
	if issecretvalue(strata) or issecretvalue(level) then return end
	if f.strata == strata and f.level == level then return end
	f.strata, f.level = strata, level
	f:SetFrameStrata(strata)
	f:SetFrameLevel(level + OVER)
end

local function Seat(key, rect, bar)
	if not rect then
		local f = pieces[key]
		if f and f.up then
			f.up = false
			f:Hide()
		end
		return
	end
	local f = Piece(key)
	ns.Cockpit.Place(f, rect)
	if bar then Over(f, bar) end
	local wide, high = rect[3] - rect[1], rect[4] - rect[2]
	if wide ~= f.wide or high ~= f.high then
		f.wide, f.high = wide, high
		if f.mark then f.mark:Fit(wide, high) end
		if f.spark then f.spark:Fit(wide, high) end
	end
	if not f.up then
		f.up = true
		f:Show()
	end
end

function F.Lay()
	if not (Shy.Cost or Shy.Regen) then return end
	local power, mana = ns.Cockpit.PowerRects()
	local display = PersonalResourceDisplayFrame
	Seat("power", power, display and display.PowerBar)
	Seat("mana", mana, display and display.AlternatePowerBar)
end

function F.Pieces() return pieces end
