-- Turns the overlay on and off: a faint map over the whole screen while the map window is closed.
-- View.lua draws it.
--
-- The switches are the "Map overlay" key binding, the map menu, /shy maps overlay and the settings.

local ADDON, ns = ...
local T = ns.T

local Overlay = {}
ns.Overlay = Overlay

local KEY = "ShyMapsOverlayKey"

BINDING_HEADER_SHYMAPS = "ShyMaps"
_G["BINDING_NAME_CLICK " .. KEY .. ":LeftButton"] = "Map overlay"

function Overlay.Set(on)
	Shy.Settings.Change("Maps", "overlay", on == true)
end

local function WindowShown()
	return ns.Window ~= nil and ns.Window.Shown()
end

-- The key binding clicks this button. With the window open, it closes the window and turns the overlay on.
local key = CreateFrame("Button", KEY, UIParent)
key:Hide()
key:SetScript("OnClick", function()
	if WindowShown() then
		Overlay.Set(true)
		ns.Window.Set(false)
	else
		Overlay.Set(not T.db.overlay)
	end
end)

-- `menu` puts it in the map menu instead of on the bar.
T:BarButton("overlay", {
	order = -1,
	menu = function(root)
		root:CreateCheckbox("Map overlay", function() return T.db.overlay == true end, function()
			local on = not T.db.overlay
			Overlay.Set(on)
			if on and WindowShown() then ns.Window.Set(false) end
		end)
	end,
})
