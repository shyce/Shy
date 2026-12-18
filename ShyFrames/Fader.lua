-- Fades your frame and your target's when idle (ns.Fader, T.db.fade). Off by default.
-- Shy.Visible fades through alpha only, the one secure frame property that can change in combat.
-- Secret health or power counts as hurt.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames

local Fd = {}
ns.Fader = Fd

local ID = "shyframes.fade"
local RULE = { when = { fight = true, target = true, hurt = true }, levels = { hurt = 0.75 }, rest = 0 }

local piece         -- Shy.Visible piece for all fading frames
local wanted = 1    -- target alpha, from SHY_VISIBLE
local buttons = {}

-- The HUD's idle fade takes your frame with it, so this one stands down while that's on.
function Fd.Yields()
	local hud = Shy.Immersion
	return hud ~= nil and hud.Fade ~= nil and hud.Fade() == true
end

function Fd.On()
	return T.db.fade == true and not Fd.Yields()
end

local function Fades(frame)
	return L.LAYOUTS[L.UNITS[frame.kind].layout].fades == true
end

function Fd.Busy()
	return piece ~= nil and piece:Level() ~= wanted
end

-- Returns the frame's alpha once its fade is done.
function Fd.Final(frame)
	if not piece or not Fades(frame) then return 1 end
	return wanted
end

-- A 3D head fades with its frame (Portrait.lua).
local function Heads()
	if ns.Portrait then ns.Portrait.Follow() end
end

function Fd.Shown(frame)
	frame.alpha = (piece and Fades(frame)) and piece:Level() or 1
	Heads()
end

local function Buttons()
	wipe(buttons)
	for _, frame in ipairs(F.list) do
		if Fades(frame) then buttons[#buttons + 1] = frame.button end
	end
	return buttons
end

local function Level(level)
	for _, frame in ipairs(F.list) do
		if Fades(frame) then frame.alpha = level end
	end
	Heads()
end

function Fd.Apply()
	if piece then piece:Touch() end
end

function Fd.Start()
	local V = Shy.Visible
	if V then
		Shy:On("SHY_VISIBLE", function(id, want)
			if id == ID then wanted = want end
		end)
		piece = V.Wear(ID, { title = "Your frames", frames = Buttons, rule = function() return RULE end, shown = Fd.On,
			onLevel = Level })
	end
	-- The HUD's fade toggled. This one takes over or stands down, and its setting shows or hides.
	Shy:On("SHY_IMMERSION", function(what)
		if what ~= "fade" then return end
		Fd.Apply()
		Shy.Settings.Refresh()
	end)
end
