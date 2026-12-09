-- The public methods of Shy.addons.Panel, used by ShyXP and ShyDock. ShyPanel.lua's header documents each one.

local ADDON, ns = ...
local T = ns.T

function T:Under()
	return ns.Bars.Under()
end

function T:Line(parent)
	return ns.Bars.Create(parent)
end

function T:Room()
	return ns.Bars.Room()
end

function T:Refresh()
	ns.Bars.Refresh()
	ns.Bars.Watch()
end
