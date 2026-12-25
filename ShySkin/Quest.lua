-- Switches the game's quest and gossip windows for ours. The window itself is in ShyCore's Talk.lua.

local ADDON, ns = ...

local function Wear(on)
	if Shy.Talk and Shy.Talk.Window then Shy.Talk.Window(on) end
end

-- The window may be made before or after this file loads.
Shy:On("SHY_TALK_WINDOW", function(win) ns.Worn("questwindow", win) end)
if Shy.Talk and Shy.Talk.Box and Shy.Talk.Box() then ns.Worn("questwindow", Shy.Talk.Box()) end

ns.Module({
	id = "questwindow",
	title = "Quest and gossip windows",
	desc = "Quest givers and other NPCs talk in a window you can resize, with voices and suggested rewards.",
	group = "rebuilt",
	words = "npc dialog talk",
	-- Immersive quest text doesn't use either window.
	shown = function() return not (Shy.Immersion and Shy.Immersion.QuestText() == "immersive") end,

	Paint = function() Wear(true) end,

	Clear = function(m)
		if not m.on then Wear(false) end
	end,
})
