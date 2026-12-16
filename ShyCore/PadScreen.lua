-- Shy.PadScreen: the screen in the game's gamepad mode. Pieces that only serve keys and mouse (the micro menu, the
-- bag bar, the gryphons at the bar's ends) go away as the mode turns on and come back as it turns off, with no
-- reload. Each has its own switch for gamepad mode, in the Settings room and in the piece's Edit Mode panel, kept in
-- ShyCoreDB.pad.shown. Away is a Shy.Visible rule that nothing brings up: the frames fade out and stop taking the
-- mouse, so they never come up under the cursor and a click there reaches the world. The game's frames are never
-- hidden or moved (that would taint Edit Mode). Put away, a piece takes no room: Edit Mode leaves it out, and what lays
-- pieces out asks Gone first. Our own pieces for keys and mouse (the bars, their ends) are hidden outright.
--
--   Shy.PadScreen.On()               the game's gamepad mode is on
--   Shy.PadScreen.Shown(key)         whether a piece shows in gamepad mode: its switch, else off
--   Shy.PadScreen.SetShown(key, on)
--   Shy.PadScreen.Away(key)          put away now: the mode is on and the piece's switch is off
--   Shy.PadScreen.Gone(frame)        whether it is a frame of a piece put away now, or the piece's box (by its id). The
--                                    game still calls it visible, but it is faded out, so it takes no room on the screen
--   Shy.PadScreen.Frames(key, fn)    an addon gives the frames of a piece it draws (fn() -> a frame, a list or nil)
--   Shy.PadScreen.PIECES             the pieces: { key, title, piece (its Edit Mode id or ids), frames(), needs }
--   Shy.PadScreen.Along(key, spec)   what an addon brings along as you switch (below): spec.says() -> a line for
--                                    the switch, or nil for nothing; spec.take() runs as you press the card's button.
--                                    spec.choice = a label: the line is a choice of its own, a box off each time the
--                                    card comes up, its line under it; take() runs only if you tick it
-- Bus: "SHY_PAD_SCREEN" (on) after the mode turned and the pieces were put away or back.
--      "SHY_PAD_SHOWN" (key) after a piece's switch was set.
--      "SHY_PAD_HOMES" after a gamepad layout's pieces were given their homes.
--
-- The switch, a job on the family's change card (Shy.Changes): a gamepad plugged in on keys and mouse offers the
-- game's gamepad screen, at login too; none left plugged in in gamepad mode offers keys and mouse back. The card's
-- button sets the game's own Gamepad UI setting, first of the card's jobs (the game takes it only straight off the
-- click), and the game reloads the UI to change over (its only way, measured in game: from an addon too). That is
-- the card's one reload: what the other jobs and the addons bring along is done in the same click. "Not now" holds
-- until the next login. A setting turns it off.
-- (Measured in game: the device list still names an unplugged pad as the game says it went, and is empty a second
-- later. The game's combined device is listed too, with no name: only a device with a name is a pad.)

local Shy = Shy
local core = Shy.core

local P = {}
Shy.PadScreen = P

-- The rule a piece wears while it is away: no condition, nothing left of it.
local AWAY = { when = {}, rest = 0 }
P.TAKES = "It's put away in gamepad mode."

local given = {}
P.PIECES = {
	{ key = "micro", title = "Micro menu", piece = "game.MicroMenuContainer",
		desc = "The game's micro menu stays on your screen in gamepad mode.",
		frames = function() return _G.MicroMenuContainer end },
	{ key = "bags", title = "Bag bar", piece = "game.BagsBar",
		desc = "Your bag buttons stay on your screen in gamepad mode.",
		frames = function() return _G.BagsBar end },
	{ key = "ends", title = "Bar ends", piece = { "shydock.ends.left", "shydock.ends.right" }, needs = "Dock",
		desc = "The gryphons at your main bar's ends stay in gamepad mode.",
		frames = function() return given.ends and given.ends() end },
}
local BY = {}
for _, def in ipairs(P.PIECES) do BY[def.key] = def end

function P.On()
	local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
	return style ~= nil and style() == Enum.InputDeviceInterfaceType.Gamepad
end

local function Kept()
	local db = core.db
	if type(db.pad) ~= "table" then db.pad = {} end
	if type(db.pad.shown) ~= "table" then db.pad.shown = {} end
	return db.pad.shown
end

function P.Shown(key)
	return Kept()[key] == true
end

function P.SetShown(key, on)
	Kept()[key] = on and true or nil
	Shy.Visible.Refresh()
	Shy.Settings.Refresh()
	Shy:Fire("SHY_PAD_SHOWN", key)
end

function P.Away(key)
	return P.On() and BY[key] ~= nil and not P.Shown(key)
end

function P.Gone(frame)
	if not (frame and P.On()) then return false end
	for _, def in ipairs(P.PIECES) do
		if P.Away(def.key) then
			local frames, piece = def.frames(), def.piece
			if frames == frame then return true end
			-- (A list of frames, not one.)
			if type(frames) == "table" and not frames.EnableMouse then
				for _, each in ipairs(frames) do
					if each == frame then return true end
				end
			end
			if frame.id ~= nil then
				if piece == frame.id then return true end
				if type(piece) == "table" then
					for _, id in ipairs(piece) do
						if id == frame.id then return true end
					end
				end
			end
		end
	end
	return false
end

function P.Frames(key, fn)
	given[key] = fn
	Shy.Visible.Refresh()
end

-- Away, a piece gives the mouse away: its frames and everything in them stop taking it, so a click there reaches the
-- world and nothing comes up under the cursor. What was taken is given back as the piece is wanted again.
local function Mouse(def)
	local off = {}
	local function Take(frame)
		if type(frame) ~= "table" or not frame.EnableMouse then return end
		if frame:IsMouseEnabled() then
			frame:EnableMouse(false)
			off[frame] = true
		end
		for _, child in ipairs({ frame:GetChildren() }) do Take(child) end
	end
	return function(on)
		if on then
			for frame in pairs(off) do
				frame:EnableMouse(true)
				off[frame] = nil
			end
			return
		end
		local frames = def.frames()
		if type(frames) ~= "table" then return end
		if frames.EnableMouse then Take(frames) else for _, frame in ipairs(frames) do Take(frame) end end
	end
end

-- Each piece wears its rule while it is away and no other's on the same frames (`takes`).
for _, def in ipairs(P.PIECES) do
	local key = def.key
	Shy.Visible.Wear("pad." .. key, {
		title = def.title, frames = def.frames, takes = P.TAKES, firm = true, stays = true, mouse = Mouse(def),
		rule = function() return P.Away(key) and AWAY or nil end,
	})
end

-- Their switches: one row each, in the Settings room and on the piece's own panel.
local list = {
	{ section = "In gamepad mode" },
	{ note = "These go away while you play with a gamepad. Tick one to keep it on your screen." },
}
for _, def in ipairs(P.PIECES) do
	local key = def.key
	list[#list + 1] = {
		id = "pad." .. key, label = def.title, desc = def.desc, piece = def.piece, needs = def.needs, default = false,
		words = "gamepad controller",
		get = function() return P.Shown(key) end,
		set = function(on) P.SetShown(key, on) end,
		shown = function() return C_GamePad.IsEnabled() == true or P.On() end,
	}
end
-- (The switch's own: whether a gamepad plugged in or out offers the other screen.)
list[#list + 1] = {
	id = "pad.offer", label = "Offer to switch", default = true, words = "gamepad controller plug unplug switch",
	desc = "Plug a gamepad in or out and Shy offers the screen that goes with it.",
	get = function() return not (core.db.pad and core.db.pad.noOffer) end,
	set = function(on)
		Kept()
		core.db.pad.noOffer = (not on) or nil
		if Shy.Changes then Shy.Changes.Check() end
		Shy.Settings.Refresh()
	end,
}
core:Settings(list)

-- Homes round the gamepad's bars, the first time a gamepad layout is seen. Your unit frames stand level with the bars
-- at either side, mirrored: you at the left, your target at the right, your pet under you, your focus over your
-- target, its target under it, the party down the left edge, the tracked bars beside you toward the edge (as a
-- layout by role has them; ShyDock's plate on the gamepad does the same). Each layout keeps its own places (Editor.lua), so what
-- you move in Edit Mode in gamepad mode stays there, and keys and mouse keep theirs. Kept once a layout has its
-- homes (ShyCoreDB.pad.homed); never in a fight (after it).
--   gap: between a frame and the bars or another frame; edge: from the screen's left; wait: after the mode turned
-- version: the newest `since` among the homes. A layout homed before a home came is given only the new ones.
P.HOME = { gap = 16, edge = 24, wait = 1.5, version = 2 }
P.HOMES = {
	{ id = "shyframes-player", side = "left" },
	{ id = "shyframes-target", side = "right" },
	{ id = "shyframes-pet", under = "shyframes-player" },
	{ id = "shyframes-focus", over = "shyframes-target" },
	{ id = "shyframes-targettarget", under = "shyframes-target" },
	{ id = "shyframes-party", edge = "left" },
	-- (The game's tracked bars: beside your own frame on its outer side, level with its foot. Your buffs sit over it.)
	{ id = "game.BuffBarCooldownViewer", beside = "shyframes-player", since = 2 },
}

-- The gamepad's bars on the screen: left, bottom, right, top (UIParent units), or nil while they don't show.
function P.Bars()
	local bars = _G.GamepadMainActionBarFrame
	if not bars then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(bars)
	if not l then return nil end
	return l, b, r, t
end

-- The layout in use is the game's gamepad layout or one made for the gamepad, and its key (Editor.lua's).
local function PadLayout()
	local store = Shy.Layouts and Shy.Layouts.Store and Shy.Layouts.Store() or C_EditMode.GetLayouts()
	local index = store and store.activeLayout
	if not index then return nil end
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	local pad = Enum.InputDeviceInterfaceType.Gamepad
	if index <= presets then
		local preset = Enum.EditModePresetLayouts.Gamepad
		return preset ~= nil and index == preset + 1 and ("preset:" .. index) or nil
	end
	local layout = store.layouts[index - presets]
	if not (layout and layout.interfaceStyle == pad) then return nil end
	local E = Shy.HUD.Editor
	return E and E.KeyOf and E.KeyOf(layout) or nil
end

local function Size(box)
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return box:GetWidth() * k, box:GetHeight() * k, k
end

-- Each piece at its home: its left and bottom (UIParent units) by its rule, from the bars and the pieces placed before it.
-- stays(home) true: the piece is where it stands now (homed before), and what is placed by it goes by that.
function P.Homes(l, b, r, t, stays)
	local HUD, gap, at = Shy.HUD, P.HOME.gap, {}
	local mid = (b + t) / 2
	for _, home in ipairs(P.HOMES) do
		local box = HUD.Find(home.id)
		local left, bottom, right, top
		if box and stays and stays(home) then
			left, bottom, right, top = Shy.UI.ScreenRect(box, true)
			-- (Not readable now: it stays where it is all the same, and nothing is placed by it.)
			if not left then box = nil end
		end
		if left then
			at[home.id] = { box = box, x = left, y = bottom, w = right - left, h = top - bottom, side = home.side, stays = true }
		elseif box then
			local w, h = Size(box)
			local x, y
			if home.side == "left" then
				x, y = l - gap - w, mid - h / 2
			elseif home.side == "right" then
				x, y = r + gap, mid - h / 2
			elseif home.under and at[home.under] then
				local o = at[home.under]
				x, y = o.x + (o.side == "right" and o.w - w or 0), o.y - gap - h
			elseif home.over and at[home.over] then
				local o = at[home.over]
				x, y = o.x + (o.side == "right" and 0 or o.w - w), o.y + o.h + gap
			elseif home.beside and at[home.beside] then
				-- Beside it toward the screen's edge, level with its foot. No room there: over it, flush with that end.
				local o = at[home.beside]
				local right = o.side == "right"
				x, y = right and o.x + o.w + gap or o.x - gap - w, o.y
				if x < P.HOME.edge or x + w > UIParent:GetWidth() - P.HOME.edge then
					x, y = right and o.x + o.w - w or o.x, o.y + o.h + gap
				end
			elseif home.edge == "left" then
				x, y = P.HOME.edge, UIParent:GetHeight() / 2 - h / 2
			end
			if x then
				x = math.max(P.HOME.edge, math.min(x, UIParent:GetWidth() - P.HOME.edge - w))
				local by = at[home.under or home.over or home.beside or ""]
				local side = home.side or (by and by.side)
				at[home.id] = { box = box, x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = w, h = h, side = side }
			end
		end
	end
	return at
end

-- The homes given to the gamepad layout in use, once. True when they were given now.
function P.Home()
	if not P.On() or InCombatLockdown() then return false end
	local key = PadLayout()
	if not key or key ~= core.db.layoutKey then return false end
	local pad = core.db.pad or {}
	core.db.pad = pad
	pad.homed = type(pad.homed) == "table" and pad.homed or {}
	-- (The newest home it was given: true from before homes had versions.)
	local given = pad.homed[key]
	given = given == true and 1 or type(given) == "number" and given or 0
	if given >= P.HOME.version then return false end
	local l, b, r, t = P.Bars()
	if not l then return false end
	local function Stays(home) return (home.since or 1) <= given end
	for _, spot in pairs(P.Homes(l, b, r, t, Stays)) do
		if not spot.stays then
			local k = select(3, Size(spot.box))
			Shy.HUD.SetSpot(spot.box, { x = spot.x / k, y = spot.y / k })
		end
	end
	pad.homed[key] = P.HOME.version
	Shy:Fire("SHY_PAD_HOMES")
	return true
end

-- The mode turns: every piece put away or back at once, and the family told. In the gamepad's layout, its homes.
local owed
local events = CreateFrame("Frame")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if owed then
			owed = nil
			P.Home()
		end
		return
	end
	if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
		Shy.Visible.Refresh()
		Shy.Settings.Refresh()
		Shy:Fire("SHY_PAD_SCREEN", P.On())
	end
	if not P.On() then return end
	C_Timer.After(P.HOME.wait, function()
		if InCombatLockdown() then owed = true else P.Home() end
	end)
end)
Shy.Entered(events)

-- The switch: the gamepad's screen offered while one is plugged in, keys and mouse while none is in gamepad mode.
local SWITCH = {
	-- gone: seconds after the game says one went before its list is read (it still names it for about a second).
	gone = 2,
	TO = {
		pad = { title = "Gamepad connected", yes = "Switch", keep = "Not now", label = "Switch to the gamepad screen",
			says = "Your gamepad is connected. Switch to the gamepad screen?" },
		keys = { title = "Gamepad unplugged", yes = "Switch back", keep = "Stay", label = "Switch back to keys and mouse",
			says = "Your gamepad is unplugged. Switch back to keys and mouse?" },
	},
}
P.SWITCH = SWITCH
local along, alongOrder, declined = {}, {}, {}

function P.Along(key, spec)
	if not along[key] then alongOrder[#alongOrder + 1] = key end
	along[key] = spec
	if Shy.Changes then Shy.Changes.Check() end
end

-- What an addon says for a switch to the gamepad now, or nil.
local function Said(key)
	local ok, words = pcall(along[key].says)
	if ok and type(words) == "string" and words ~= "" then return words end
	if not ok then geterrorhandler()(words) end
end

-- A gamepad plugged in: a device the game lists with a name (its combined device has none).
function P.Plugged()
	for _, id in ipairs(C_GamePad.GetAllDeviceIDs() or {}) do
		local raw = C_GamePad.GetDeviceRawState(id)
		if raw and type(raw.name) == "string" and raw.name ~= "" then return true end
	end
	return false
end

-- The way a switch goes now: "pad", "keys", or nil (the screen fits what's plugged in, the setting is off, or you
-- said not now).
function P.Due()
	if core.db.pad and core.db.pad.noOffer then return nil end
	local to
	if P.On() then
		if not P.Plugged() then to = "keys" end
	elseif P.Plugged() then
		to = "pad"
	end
	if to and not declined[to] then return to end
	return nil
end

-- The game's own Gamepad UI setting, as its options set it. The game reloads the UI to change over. Going to the
-- gamepad, what the addons bring along is taken first: each line, and each choice in `chosen` ("along." .. key).
function P.Switch(to, chosen)
	if InCombatLockdown() then return false end
	if to == "pad" then
		for _, key in ipairs(alongOrder) do
			local spec = along[key]
			if Said(key) and (not spec.choice or (chosen and chosen["along." .. key])) then
				local ok, err = pcall(spec.take)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
	local style = Enum.InputDeviceInterfaceType
	SetCVar("InputDeviceInterfaceStyle", to == "pad" and style.Gamepad or style.Mkb)
	return true
end

-- The card's rows: the switch, what comes along under it, and each choice an addon brings, off each time.
local function Rows()
	local to = P.Due()
	if not to then return nil end
	local says = SWITCH.TO[to]
	local rows = { { id = to, main = true, label = says.label, says = says.says } }
	if to == "pad" then
		local lines = {}
		for _, key in ipairs(alongOrder) do
			local words = Said(key)
			if words and along[key].choice then
				rows[#rows + 1] = { id = "along." .. key, label = along[key].choice, words = words, on = false, needs = to }
			elseif words then
				lines[#lines + 1] = words
			end
		end
		if #lines > 0 then rows[1].words = table.concat(lines, " ") end
	end
	return rows
end

local function Say(field)
	return function()
		local to = P.Due()
		return to and SWITCH.TO[to][field] or nil
	end
end

-- (The game switches screens only on a click of yours: with keys and mouse on, the pad's A isn't one.)
Shy.Changes.Add({
	id = "pad", order = 90, switches = true,
	title = Say("title"), yes = Say("yes"), keep = Say("keep"),
	rows = Rows,
	apply = function(chosen, rows) return P.Switch(rows[1].id, chosen) end,
	skip = function(rows) declined[rows[1].id] = true end,
})

local plug = CreateFrame("Frame")
plug:RegisterEvent("GAME_PAD_CONNECTED")
plug:RegisterEvent("GAME_PAD_DISCONNECTED")
plug:SetScript("OnEvent", function(_, event)
	if event == "GAME_PAD_CONNECTED" then
		Shy.Changes.Check()
	else
		-- (The game still lists the pad as it says it went: read again once it's gone from the list.)
		C_Timer.After(SWITCH.gone, Shy.Changes.Check)
	end
end)
