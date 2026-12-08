-- What the rest of the family asks of the bars (ShyPanel.lua lists it).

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
