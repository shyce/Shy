-- The cost mark (Shy.Cost) and five-second spark (Shy.Regen) on the cockpit's power bar, and on a druid's mana bar
-- while in a form.
--
-- The cockpit is the panel with your cooldowns and the game's personal resource display. Each frame here covers one
-- of the display's bars, placed from the cockpit's plan and never anchored to the bar. Cockpit.lua calls F.Lay
-- whenever it draws.

local ADDON, ns = ...

local F = {}
ns.Fight = F

local OVER = 4               -- frame levels above the game's bar
local pieces = {}            -- "power" and "mana"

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

local function Over(f, bar)
	local strata, level = bar:GetFrameStrata(), bar:GetFrameLevel()
	if issecretvalue(strata) or issecretvalue(level) then return end
	if f.strata == strata and f.level == level then return end
	f.strata, f.level = strata, level
	f:SetFrameStrata(strata)
	f:SetFrameLevel(level + OVER)
end

-- No rect hides the piece.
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

-- For tests.
function F.Pieces() return pieces end
