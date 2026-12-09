-- ShyMonitor: the task manager. What every addon costs the game, from all of them down to the one handler
-- behind a number, read from what the addons register with ShyCore (the clocks, counters and memory
-- hooks) and from the game's own profiler. Loaded when first opened; closed, nothing of it runs. Other addons
-- may add rooms to it (Rooms.lua).
--
--   /shy monitor           open or close the window
--   /shy monitor <addon>   open at that addon (the name, or its suffix: quest, way)
--   /shy monitor errors    the errors
--   Shy.Monitor(view, key) opens it from anywhere (ShyCore loads it); a room's key opens that room

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyMonitor\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Monitor",
	category = "interface",
	icon = MEDIA .. "ShyMonitor",
	smallIcon = MEDIA .. "ShyMonitorSmall",
	savedVariables = "ShyMonitorDB",
	share = { mine = "watch" },   -- nothing of it goes into a code of your setup
	defaults = {
		watch = 30,   -- seconds between clean-ups while Watch is on
		room = nil,   -- the room last shown, while other addons add rooms
	},
})
ns.T = T

function T:OnLoad()
	-- (A log of a piece kept here once; it is kept elsewhere now.)
	if self.db then self.db.trace = nil end
end

-- Set only what changed: a region is given a value once per change, never per refresh. Words, a number
-- and words made of several numbers may share one string: each way forgets what the others last wrote.
local floor, format = math.floor, string.format
function ns.Text(fs, text)
	if fs.shyText ~= text then
		fs.shyText, fs.shyKey, fs.shyFmt = text, nil, nil
		fs:SetText(text)
	end
end
-- A number shown with `fmt`: the text is remade only when its shown digits change (`steps` an
-- integer, the digits past the point as a power of ten).
function ns.Num(fs, value, fmt, steps)
	local key = floor(value * (steps or 1) + 0.5)
	if fs.shyKey ~= key or fs.shyFmt ~= fmt then
		fs.shyKey, fs.shyFmt, fs.shyText = key, fmt, nil
		fs:SetText(format(fmt, value))
	end
end
-- Words made of several numbers: true once `key` (the digits shown, as one number) has changed, and the
-- caller writes them again.
function ns.Stale(fs, key)
	if fs.shyKey == key and fs.shyFmt == nil then return false end
	fs.shyKey, fs.shyFmt, fs.shyText = key, nil, nil
	return true
end
function ns.Width(region, w)
	if region.shyW ~= w then
		region.shyW = w
		region:SetWidth(w)
	end
end
function ns.Height(region, h)
	if region.shyH ~= h then
		region.shyH = h
		region:SetHeight(h)
		return true
	end
	return false
end
-- A region hung from its parent's top left at (x, y), again only when the place changed.
function ns.At(region, x, y)
	if region.shyX ~= x or region.shyY ~= y then
		region.shyX, region.shyY = x, y
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT", x, -y)
		return true
	end
	return false
end
function ns.Shown(region, on)
	on = on and true or false
	if region.shyShown ~= on then
		region.shyShown = on
		region:SetShown(on)
	end
end
-- A bar filled to `share` (0 to 1), in steps of a `steps`th: finer than a pixel of it, so it looks the same.
function ns.Fill(bar, share, steps)
	local key = floor(share * steps + 0.5)
	if bar.shyFill ~= key then
		bar.shyFill = key
		bar:SetValue(key / steps)
	end
end

-- The errors are ShyCore's own window, until the task manager has a view of them. A room's key opens the room.
-- Nothing asked: where it opens by itself.
function T:Open(view, key)
	local W = ns.Window
	if view == nil then return W.OpenHome() end
	if view == "errors" and not W.Views().errors then
		Shy.Errors.Open()
		return
	end
	if not W.Views()[view] then
		local room = ns.Rooms and ns.Rooms.Find(view)
		if room then return W.Open(room.view, key or room.viewKey) end
	end
	W.Open(view, key)
end

function T:OpenWindow()
	ns.Window.OpenHome()
end

-- Another addon's view in the window: the def as W.View takes it (Window.lua's header). Returns the kit this
-- addon's own views draw with, so it looks and costs the same.
function T:AddView(name, def)
	ns.Window.View(name, def)
	return ns.Kit
end

local function AddonNamed(word)
	for _, addon in ipairs(Shy.order) do
		if addon.name:lower() == word or addon.suffix:lower() == word or ("shy" .. addon.suffix:lower()) == word then return addon.name end
	end
end

-- /shy monitor and what was typed after it: nothing opens or closes the window, a room's key or name opens that
-- room, an addon's name opens it at that addon, "errors" opens the errors caught. (The core has the command:
-- this addon loads when it is first used.)
function T:Ask(words)
	local cmd = strtrim(words or ""):lower()
	local room = ns.Rooms and ns.Rooms.Find(cmd)
	if cmd == "" then
		ns.Window.Toggle()
	elseif cmd == "errors" then
		T:Open("errors")
	elseif room then
		ns.Window.Open(room.view, room.viewKey)
	elseif AddonNamed(cmd) then
		ns.Window.Open("addon", AddonNamed(cmd))
	else
		T:Print("add an addon's name, or \"errors\".")
	end
end
