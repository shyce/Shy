-- For windows we also have a replacement for. While the replacement is off, this puts your theme's frame, title bar and
-- close button on the game's window. The content isn't changed. There is a switch per window (ns.Themed).
-- The flight map isn't here because its frame is built differently.

local ADDON, ns = ...

-- id: the module with our version. addon: the load-on-demand Blizzard addon that has the frame.
local FRAMES = {
	{ id = "trainer", frame = "ClassTrainerFrame", addon = "Blizzard_TrainerUI" },
	{ id = "professions", frame = "ProfessionsFrame", addon = "Blizzard_Professions" },
	{ id = "spells", frame = "PlayerSpellsFrame", addon = "Blizzard_PlayerSpells" },
	{ id = "mail", frame = "MailFrame" },
	{ id = "merchant", frame = "MerchantFrame" },
	{ id = "questwindow", frame = "QuestFrame" },
	{ id = "questwindow", frame = "GossipFrame" },
	{ id = "guild", frame = "CommunitiesFrame", addon = "Blizzard_Communities" },
}

local GAME_TITLE = 21   -- height of the game's title bar, if UI.NATIVE isn't loaded

-- Returns every frame that exists, from the i-th on.
local function Frames(i)
	local def = FRAMES[i]
	if not def then return end
	return _G[def.frame], Frames(i + 1)
end

local function Dress(kit, def)
	local frame = _G[def.frame]
	if not frame or not ns.Themed(def.id) then return end
	local made = ns.Get(def.id)
	if made and made:IsOn() then return end
	-- End our title bar where the game's ends, since its tabs and search box start right below.
	ns.Window(kit, frame, { game = true, lineAt = Shy.UI.NATIVE and Shy.UI.NATIVE.BAR.H or GAME_TITLE })
end

local framed = ns.Module({
	id = "framed",
	title = "Other windows",
	desc = "The game's trainer, mailbox and similar windows get your theme's frame while you don't use ours.",
	group = "window",
	words = "trainer professions mail vendor merchant gossip quest guild friends spellbook frame border title",

	Ready = function() return ns.Window ~= nil end,
	opens = function() return Frames(1) end,

	Hook = function(m)
		for _, def in ipairs(FRAMES) do
			if def.addon then EventUtil.ContinueOnAddOnLoaded(def.addon, function() m:Refresh() end) end
		end
	end,

	Paint = function(_, kit)
		for _, def in ipairs(FRAMES) do Dress(kit, def) end
	end,
})

-- Replaces the shared IsOn: it's on while any of the windows wears your theme, whether or not the restyle is.
function framed:IsOn()
	for _, def in ipairs(FRAMES) do
		if ns.Themed(def.id) then return true end
	end
	return false
end
framed.FRAMES = FRAMES

-- Switches every window's frame at once.
function framed:SetOn(on)
	on = on and true or false
	local T = ns.T
	T.db.modules[self.id] = on
	for _, def in ipairs(FRAMES) do T.db.themed[def.id] = on end
	if ns.WearAll then ns.WearAll() end
	self:Refresh()
	Shy.Settings.Refresh()
end

-- Call this when one of our windows is turned on or off: the game's needs its frame taken off or put back.
ns.Framed = function()
	local m = ns.Get("framed")
	if m then m:Refresh() end
end
