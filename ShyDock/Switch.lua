-- What happens to our pieces when the Edit Mode layout is switched by anything except Layout.lua: the list in our Edit
-- Mode or the game's, a specialization change, or another addon.
--
-- ShyCore's Editor keeps the positions for each layout. ShyBars' settings (size, rows, spacing) aren't kept for each
-- layout there, so they are here, in ns.char.barsBy[layout key] (a copy from ShyBars' Snapshot). Arriving on a layout:
--   you've been on it before   its positions and bar settings are put back
--   new to you                 every piece gets its default position, and ShyBars takes the bars' places from the layout
-- Back on the layout with our cooldown manager, the pieces you'd taken out of it are out again (L.PutOut).
-- All of this is done once, at the switch. Nothing is changed at login.
--
-- Gamepad mode has separate bars, and Pad.lua chooses its layout, so nothing is placed here on the way in. On the way out
-- the game switches to Modern, and Pad.lua brings your layout back half a second later. Our pieces stay where they are
-- for that time.
--
--   S.Still()   true during that half second

local ADDON, ns = ...
local T = ns.T
local L = ns.Layout

local S = {}
ns.Switch = S

local PRESETS = Enum.EditModePresetLayoutsMeta.NumValues
local ours = false    -- the bars on screen are placed for one of our layouts
local still = false

local function Bars()
	local bars = Shy.addons.Bars
	if not bars or Shy.Asleep(bars) or not (ns.Bars and ns.Bars.Ours()) then return nil end
	return bars
end

local function Kept()
	if type(ns.char.barsBy) ~= "table" then ns.char.barsBy = {} end
	return ns.char.barsBy
end

-- The index of the layout with this key, and whether it's one for gamepad mode. nil if it was deleted.
local function Lookup(info, key)
	local preset = tonumber(key:match("^preset:(%d+)$"))
	if preset then return preset, preset == Enum.EditModePresetLayouts.Gamepad + 1 end
	for i, layout in ipairs(info.layouts) do
		if Shy.HUD.Editor.KeyOf(layout) == key then
			return PRESETS + i, layout.interfaceStyle == Enum.InputDeviceInterfaceType.Gamepad
		end
	end
end

-- Runs fn with the layout you're leaving as the active one, so that Layout.lua's functions read that one.
local function AsLeft(info, index, pad, fn)
	local now = info.activeLayout
	info.activeLayout, L.padAs = index, pad
	local ok, err = pcall(fn)
	info.activeLayout, L.padAs = now, nil
	L.Forget()
	L.Side()
	if not ok then geterrorhandler()(err) end
end

Shy:On("SHY_LAYOUT_LEAVE", function(key)
	if not ns.char or T.asleep then return end
	if L.IsSwitching() then
		-- Layout.lua saved the positions itself. The bars may be changed already, so this uses the state from before.
		local was = L.TriedBars()
		if was and not still then Kept()[key] = was end
		return
	end
	L.Forget()
	local info = Shy.Layouts.Store()
	if not info then return end
	local index, pad = Lookup(info, key)
	if not index then return end
	AsLeft(info, index, pad, function()
		if not pad then ours = L.IsActive() end
		L.KeepYours(true)
		L.KeepPlaces(L.Key())
	end)
	local bars = Bars()
	if bars and bars.Snapshot and not pad then Kept()[key] = bars:Snapshot() end
end)

Shy:On("SHY_LAYOUT_ARRIVE", function(key, _, fresh)
	still = false
	if not ns.char or T.asleep or L.IsSwitching() or L.Pad() then return end
	L.Forget()
	local bars, mine = Bars(), L.IsActive()
	if not mine then ns.Places.TakeGame(true) end
	if fresh == "new" and not mine and T.db.arrange then L.Arrive() end
	if bars then
		local was = Kept()[key]
		if was and fresh == nil and bars.Restore then
			bars:Restore(was)
		elseif not mine and (fresh == "new" or ours) then
			ns.Bars.Game()
		end
		ours = mine
	end
	if fresh == nil then
		L.PutOut()
		local kept = type(ns.char.kept) == "table" and ns.char.kept[L.Key() or ""]
		if type(kept) == "table" then L.Meta.Restore(kept.meta, { fold = true }) end
	end
	T:Apply()
	L.LayNow("layout switched")
	-- These wait for EDIT_MODE_LAYOUTS_UPDATED, which may not come with a specialization change.
	if ns.Move and ns.Move.Touch then ns.Move.Touch() end
	if ns.Cockpit and ns.Cockpit.Touch then ns.Cockpit.Touch() end
	if ns.Meter and ns.Meter.SoonAndLate then ns.Meter.SoonAndLate() end
end)

-- Gamepad mode turned off and Pad.lua is about to put your layout back on. left: nil at the first layout of all, and
-- while the realm isn't known.
local function Skips(key, left)
	if not ns.char or T.asleep or L.Pad() or key ~= "preset:" .. (Enum.EditModePresetLayouts.Modern + 1) then return false end
	local pad
	if left then
		local info = Shy.Layouts.Store()
		if info then pad = select(2, Lookup(info, left)) end
	end
	if not pad and not still then return false end
	L.Forget()
	L.Side()
	still = ns.Pad ~= nil and ns.Pad.Want() == "return"
	return still
end
if Shy.HUD.Editor then Shy.HUD.Editor.Skips = Skips end
function S.Still() return still end

Shy:On("SHY_LAYOUTS", function(what, key, new)
	if not ns.char or type(ns.char.barsBy) ~= "table" then return end
	local by = ns.char.barsBy
	if what == "renamed" then
		by[new], by[key] = by[key], nil
	elseif what == "deleted" then
		by[key] = nil
	end
end)
