-- Shy.Screen: how large the interface is, and the size control in setup and the /shy window.
--
-- This changes the game's "Use UI Scale" option and its slider (0.65 to 1.15), so the two always agree. The game's
-- number means little by itself: at 1 the screen is 768 units high whatever its resolution. With the option off, the
-- game picks a scale of one unit per pixel, but never under 0.64. We call that scale "normal" and show sizes as a
-- percentage of it. On a large screen normal is already the smallest the game allows, so sizes start at 100%.
--
-- "Scale" below is the game's number, and "size" is our percentage.
--
--   Shy.Screen.Pixels()        width and height in pixels
--   Shy.Screen.Room(scale)     width and height in units, now or at that scale
--   Shy.Screen.Scale()         the scale now
--   Shy.Screen.Normal()        the scale the game picks for this screen. Saved per resolution while Use UI Scale is off
--   Shy.Screen.Own()           the scale set with Use UI Scale, or nil while it's off
--   Shy.Screen.Size(scale)     the size of a scale, or of the current one
--   Shy.Screen.ScaleOf(size)   the scale for a size. nil for 100, which means Use UI Scale off
--   Shy.Screen.Sizes()         the smallest and largest size possible on this screen
--   Shy.Screen.Suggested()     the size we suggest for this screen
--   Shy.Screen.Fits(size)      whether every layout fits at that size, or now
--   Shy.Screen.Set(size)       true, or false and "combat" or "refused". 100 or nil goes back to normal
--   Shy.Screen.GiveBack()      restores the size from before our first change. Returns the same as Set
--   Shy.Screen.Changed()       whether GiveBack would change anything
--   Shy.Screen.ROOM            the smallest screen, in units, that every layout fits on
--
-- Bus: SHY_SCREEN, a frame after the scale or resolution changed, when all frames have their new size.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local core = Shy.core
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

local Sc = {}
Shy.Screen = Sc
-- ShyCoreDB.screen, for the whole account: [resolution] = normal scale, and `was` = Own() before our first change,
-- or false if Use UI Scale was off.
core.keep.screen = true

-- The game's slider (Blizzard_SettingsDefinitions_Shared/Graphics.lua: .65 to 1.15 by .01).
local MIN, MAX = 0.65, 1.15
-- UIParent is 768 / scale units high.
local HIGH = 768
-- The lowest scale the game picks by itself. That's lower than the slider goes.
local FLOOR = 0.64
Sc.ROOM = { w = 1728, h = 1080 }
-- The fewest pixels per unit we suggest. Text gets hard to read below that.
local SHARP = 0.9

-- Rounds to the slider's steps, without 0.70000000000000007.
local function Snap(scale) return floor(scale * 100 + 0.5) / 100 end
local function Clamp(scale) return max(MIN, min(MAX, scale)) end

function Sc.Pixels()
	local w, h = GetPhysicalScreenSize()
	if not (w and h) or w <= 0 or h <= 0 then return HIGH * 16 / 9, HIGH end
	return w, h
end

local function Key()
	local w, h = Sc.Pixels()
	return w .. "x" .. h
end

function Sc.Scale()
	return UIParent:GetScale()
end

function Sc.Room(scale)
	if not scale then return UIParent:GetWidth(), UIParent:GetHeight() end
	local w, h = Sc.Pixels()
	local high = HIGH / scale
	return high * w / h, high
end

function Sc.Own()
	if not C_CVar.GetCVarBool("useUiScale") then return nil end
	return Clamp(Snap(tonumber(C_CVar.GetCVar("uiScale")) or 1))
end

local function Kept()
	local db = rawget(_G, "ShyCoreDB")
	if not db then return nil end
	db.screen = db.screen or {}
	return db.screen
end

-- With Use UI Scale on we can't see the scale the game would pick, so use the saved one or work it out.
function Sc.Normal()
	local kept = Kept()
	if not C_CVar.GetCVarBool("useUiScale") then
		local now = Sc.Scale()
		if kept then kept[Key()] = now end
		return now
	end
	local _, h = Sc.Pixels()
	return kept and kept[Key()] or max(FLOOR, HIGH / h)
end

function Sc.Size(scale)
	return floor((scale or Sc.Scale()) / Sc.Normal() * 100 + 0.5)
end

function Sc.ScaleOf(size)
	if size == nil or size == 100 then return nil end
	return Clamp(Snap(size / 100 * Sc.Normal()))
end

function Sc.Sizes()
	local normal = Sc.Normal()
	return min(100, ceil(MIN / normal * 100 - 0.001)), max(100, floor(MAX / normal * 100 + 0.001))
end

-- One unit per pixel times the system's text scaling, reduced until every layout fits (ROOM), but not below SHARP. It's
-- rounded down, since a little too much room is better than too little.
function Sc.Suggested()
	local w, h = Sc.Pixels()
	local crisp = HIGH / h
	local dpi = tonumber(GetScreenDPIScale()) or 1
	if dpi < 1 or dpi > 4 then dpi = 1 end
	local fit = HIGH / max(Sc.ROOM.h, Sc.ROOM.w * h / w)
	local scale = max(min(crisp * dpi, fit), crisp * SHARP)
	local lo, hi = Sc.Sizes()
	local size = floor(scale / Sc.Normal() * 100 + 0.001)
	if abs(size - 100) <= 1 then return 100 end
	return max(lo, min(hi, size))
end

function Sc.Fits(size)
	local w, h = Sc.Room(size and (Sc.ScaleOf(size) or Sc.Normal()))
	return w >= Sc.ROOM.w - 0.5 and h >= Sc.ROOM.h - 0.5
end

-- SetCVar fails silently for a setting addons can't change, so read it back.
local function Write(name, value)
	C_CVar.SetCVar(name, value)
	local now = C_CVar.GetCVar(name)
	return now ~= nil and abs((tonumber(now) or -1) - tonumber(value)) < 0.001
end

function Sc.Set(size)
	if InCombatLockdown() then return false, "combat" end
	Sc.Normal()   -- saves the normal scale, which can't be read once Use UI Scale is on
	local kept = Kept()
	if kept and kept.was == nil then kept.was = Sc.Own() or false end
	local scale = Sc.ScaleOf(size)
	if scale == nil then
		if not C_CVar.GetCVarBool("useUiScale") or Write("useUiScale", "0") then return true end
		return false, "refused"
	end
	local own = Sc.Own()
	if own and abs(own - scale) < 0.001 then return true end
	if not Write("uiScale", ("%.2f"):format(scale)) then return false, "refused" end
	if not C_CVar.GetCVarBool("useUiScale") and not Write("useUiScale", "1") then return false, "refused" end
	return true
end

-- Older versions didn't save `was`. Go back to normal then.
function Sc.GiveBack()
	local kept = Kept()
	local was = kept and kept.was
	local ok, why = Sc.Set(was and Sc.Size(was) or 100)
	if ok and kept then kept.was = Sc.Own() or false end
	return ok, why
end

function Sc.Changed()
	local kept, own = Kept(), Sc.Own()
	local was = kept and kept.was
	if was == nil or was == false then return own ~= nil end
	return own == nil or abs(own - was) >= 0.005
end

local WHY = {
	combat = "You're in combat. Try again after the fight.",
	refused = "The game won't let addons change this. Set it in the game's options, under Graphics.",
}

-- The game often sends both events at once. One SHY_SCREEN covers them.
local settling
local events = CreateFrame("Frame")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function()
	if settling then return end
	settling = true
	C_Timer.After(0, function()
		settling = nil
		Shy:Fire("SHY_SCREEN")
	end)
end)

-- The size control, shared by setup and the /shy window.
--
--   |  Size                 [=========o==========]  100%   [ Suggested ]  [ Normal ]  |
--   |  2560 x 1440 screen                                                              |
--      Everything has room at this size.
--
-- `state` is what's picked: plan.scale in setup, a separate table in the /shy window.
--   pick     "suggested", "game" (normal) or "own"
--   size     the size in percent, for "own"
--   live     apply each pick right away
--   follow   read the current size again on every refresh
--   failed   why the last pick wasn't applied, shown under the control

-- Returns the size a state stands for.
local function Wanted(state)
	if state.pick == "game" then return 100 end
	if state.pick == "suggested" then return Sc.Suggested() end
	return state.size
end

-- Fills a state from the current size.
local function Read(state)
	local own = Sc.Own()
	state.size = own and Sc.Size(own) or 100
	if not own then
		state.pick = "game"
	elseif state.size == Sc.Suggested() then
		state.pick = "suggested"
	else
		state.pick = "own"
	end
	return state
end

-- Applies a state, or a size. Returns nil, or a sentence about why it failed. If the screen has that size already, combat
-- isn't a failure.
local function Wear(state)
	local size = state
	if type(state) == "table" then size = Wanted(state) end
	local ok, why = Sc.Set(size)
	if ok or Sc.ScaleOf(size) == Sc.Own() then return nil end
	return WHY[why] or WHY.refused
end

local function Screen()
	local w, h = Sc.Pixels()
	return ("%d \195\151 %d"):format(w, h)
end

local function Percent(size) return size .. "%" end

local PANEL_H, EDGE, PAD = 58, 3, 16
local NAME_W = 150
local VALUE_W = 64
local PICK_H, PICK_GAP = 26, 8
local NOTE_H = 20

local function Strip(parent, width, state)
	local f = CreateFrame("Frame", nil, parent)
	-- When narrow, the two buttons go below the slider.
	local wide = width >= 700
	local panelH = wide and PANEL_H or PANEL_H + PICK_H + 10
	f:SetSize(width, panelH + 6 + NOTE_H)

	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT")
	panel:SetSize(width, panelH)
	UI.Skin(panel, C.row, C.border)
	local edge = panel:CreateTexture(nil, "ARTWORK")
	edge:SetPoint("TOPLEFT", 1, -1)
	edge:SetPoint("BOTTOMLEFT", 1, 1)
	edge:SetWidth(EDGE)
	Theme.Paint(edge, Theme.Accent, 1)

	local name = UI.Text(panel, "Size", UI.TYPE.lead, true, C.head)
	UI.HeadInk(name, "header")
	name:SetPoint("TOPLEFT", PAD + EDGE, -13)
	local screen = UI.Text(panel, "", UI.TYPE.note, false, C.dim)
	screen:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)

	local value = UI.Text(panel, "", UI.TYPE.banner, true, C.head)
	value:SetJustifyH("RIGHT")
	value:SetWidth(VALUE_W)

	local picks = {}
	local held
	local Paint
	local function Pick(pick, size)
		state.pick = pick
		if size then state.size = size end
		state.failed = state.live and Wear(state) or nil
		Paint()
	end
	picks.game = UI.Button(panel, "Normal", 92, function() Pick("game") end)
	picks.suggested = UI.Button(panel, "Suggested", 132, function() Pick("suggested") end)
	for _, b in pairs(picks) do b:SetHeight(PICK_H) end

	local lo, hi = Sc.Sizes()
	local pickW = 92 + PICK_GAP + 132
	local slideW = wide and (width - PAD - EDGE - NAME_W - VALUE_W - 14 - pickW - 2 * PAD) or (width - PAD - EDGE - NAME_W - VALUE_W - 14 - PAD)
	-- The size applies when you let go. Resizing during the drag would move the slider under the mouse.
	local slider = UI.Slider(panel, "", lo, hi, 1, function()
		return held or Wanted(state)
	end, function(v)
		held = v
		value:SetText(Percent(v))
	end, {
		width = slideW,
		format = function() return "" end,
		desc = "Smaller fits more on screen. Larger is easier to read. The game's options have the same setting.",
		settle = function(v)
			held = nil
			if v == Wanted(state) then return end
			Pick(v == 100 and "game" or v == Sc.Suggested() and "suggested" or "own", v)
		end,
	})
	slider:SetPoint("TOPLEFT", PAD + EDGE + NAME_W, -(PANEL_H - 38) / 2 + 6)
	value:SetPoint("LEFT", slider, "RIGHT", 14, -6)
	if wide then
		picks.game:SetPoint("RIGHT", panel, "TOPRIGHT", -PAD, -PANEL_H / 2)
	else
		picks.game:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -PANEL_H - 2)
	end
	picks.suggested:SetPoint("RIGHT", picks.game, "LEFT", -PICK_GAP, 0)

	local note = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	note:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", PAD + EDGE, -6)
	note:SetWidth(width - 2 * PAD)
	note:SetWordWrap(false)
	note:SetJustifyH("LEFT")

	Paint = function()
		local suggested, size = Sc.Suggested(), Wanted(state)
		screen:SetText(Screen() .. " screen")
		value:SetText(Percent(held or size))
		picks.suggested:SetLabel(suggested == 100 and "Suggested" or ("Suggested " .. Percent(suggested)))
		picks.suggested:SetPrimary(state.pick == "suggested")
		picks.game:SetPrimary(state.pick == "game")
		slider:Refresh()
		if state.failed then
			note:SetText(state.failed)
			UI.Ink(note, C.alert)
			return
		end
		local words
		if state.pick == "suggested" and suggested == 100 then
			words = "Your screen has room for everything at its normal size."
		elseif Sc.Fits(size) then
			words = size == 100 and "This is the size the game picks for your screen. Everything has room."
				or "Everything has room at this size."
		else
			words = "Some pieces move aside to fit at this size. Go smaller to give them room."
		end
		if lo >= 100 and size == 100 then words = words .. " The game can't go smaller on this screen." end
		note:SetText(words)
		UI.Ink(note, C.dim)
	end

	function f:Refresh()
		if state.follow then Read(state) end
		if state.failed == WHY.combat and not InCombatLockdown() then state.failed = nil end
		Paint()
	end
	f.slider, f.picks, f.note = slider, picks, note
	return f
end

-- Setup's step, a tab of the profile page. It comes first so later previews are drawn at the size you'll have.

Shy.Setup.Step({
	id = "scale", order = 5, title = "Size", tab = "profile", atOpen = true,
	brief = function(plan) return Percent(Wanted(plan.scale)) end,
	-- Starts from the current size. The suggested one is never picked for you.
	Plan = function(plan)
		local own = Sc.Own()
		local size = own and Sc.Size(own) or 100
		local s = { live = true, size = size }
		plan.scale = s
		s.pick = not own and "game" or size == Sc.Suggested() and "suggested" or "own"
	end,
	Build = function(parent, width, plan) return Strip(parent, width, plan.scale) end,
	-- The page is refreshed after this and shows the reason.
	Shown = function(plan) plan.scale.failed = Wear(plan.scale) end,
	Run = function(plan)
		local why = Wear(plan.scale)
		if why then core:Print(why) end
		return false
	end,
	-- For closing setup without Finish.
	Worn = function()
		local own = Sc.Own()
		return { size = own and Sc.Size(own) or 100 }
	end,
	PutBack = function(kept)
		local why = Wear(kept.size)
		if why then core:Print(why) end
	end,
})

Shy.HubSection("screen", function(page, top)
	local section = Strip(page, page.width, Read({ live = true, follow = true }))
	Shy.HubPlace(page, section, top)
	Shy:On("SHY_SCREEN", function() if section:IsVisible() then section:Refresh() end end)
	return section, function() section:Refresh() end
end, 10, "Size")

Shy.HubBrief("screen", function()
	local own = Sc.Own()
	return Percent(own and Sc.Size(own) or 100)
end, true)
Shy:On("SHY_SCREEN", function() Shy.HubBriefStale("screen") end)
