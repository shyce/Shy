-- Functions for other addons (ShyXP and ShyDock use them). ShyPanel.lua's header explains each one.

local ADDON, ns = ...
local T = ns.T

function T:Under()
	return ns.Bars.Under()
end

function T:Line(parent)
	local line = ns.Bars.Create(parent)
	if ns.Row then ns.Row.Over(line) end
	return line
end

function T:Room()
	-- ShyDock can ask before SHY_CONSOLE has fired for a layout change. Until then the bars still use the last layout's
	-- set and docks.
	ns.Bars.Retarget()
	ns.Bars.Stand()
	return ns.Bars.Room()
end

function T:Refresh()
	ns.Bars.Refresh()
	ns.Bars.Watch()
end
