-- ShyMonitor: the task manager. What each addon costs the game, from the totals down to the handler behind a
-- number. It reads what addons register with ShyCore (clocks, counters, memory hooks) and the game's profiler.
-- It loads when first opened and runs nothing while closed. Other addons may add rooms (Rooms.lua).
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
	share = { mine = "watch" },   -- left out of setup codes
	defaults = {
		watch = 30,   -- seconds between clean-ups while Watch is on
		room = nil,   -- the room last shown, while other addons add rooms
	},
})
ns.T = T

function T:OnLoad()
	-- Clears a saved log an older version kept here.
	if self.db then self.db.trace = nil end
end

-- Each setter writes a region only when its value changes, never on every refresh. Text, Num and Stale may
-- share one string, so each clears what the others cached.
local floor, format = math.floor, string.format
function ns.Text(fs, text)
	if fs.shyText ~= text then
		fs.shyText, fs.shyKey, fs.shyFmt = text, nil, nil
		fs:SetText(text)
	end
end
-- Remakes the text only when the shown digits change. `steps` is 10 to the number of decimals shown.
function ns.Num(fs, value, fmt, steps)
	local key = floor(value * (steps or 1) + 0.5)
	if fs.shyKey ~= key or fs.shyFmt ~= fmt then
		fs.shyKey, fs.shyFmt, fs.shyText = key, fmt, nil
		fs:SetText(format(fmt, value))
	end
end
-- For text built from several numbers. Returns true when `key` (the shown digits as one number) changed,
-- and the caller then writes the text.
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
-- Anchors TOPLEFT at (x, y), only when the place changed. Returns true if it moved.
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
-- Fills `bar` to `share` (0 to 1) in steps of 1/steps. Finer steps than a pixel would look the same.
function ns.Fill(bar, share, steps)
	local key = floor(share * steps + 0.5)
	if bar.shyFill ~= key then
		bar.shyFill = key
		bar:SetValue(key / steps)
	end
end

-- The errors open ShyCore's window until a view for them is added. With no view, opens home.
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

-- Adds another addon's view (the def W.View takes, see Window.lua). Returns the kit the built-in views use.
function T:AddView(name, def)
	ns.Window.View(name, def)
	return ns.Kit
end

local function AddonNamed(word)
	for _, addon in ipairs(Shy.order) do
		if addon.name:lower() == word or addon.suffix:lower() == word or ("shy" .. addon.suffix:lower()) == word then return addon.name end
	end
end

-- ShyCore owns the command and loads this addon on first use.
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
		T:Print("I don't know that one. Type an addon's name, or \"errors\".")
	end
end
