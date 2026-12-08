-- The game's own windows that a window made new stands in for (the trainer, your professions, the mailbox, a vendor,
-- quest givers, your guild, your friends, the spellbook), framed in your theme while you haven't had that one made
-- new: the title bar, the border and the × every window the skin dresses wears (ns.Window), what is inside left as
-- the game has it. Each by its own switch (ns.Themed: the table's Standard), as soon as its part of the game is
-- loaded, and again as a window made new comes or goes. (The flight map is a frame of another make: it waits for a
-- dressing of its own.)

local ADDON, ns = ...

-- Each window: the part made new that stands in for it, its frame, and the game's part that makes it (loaded on
-- demand, or with the interface when none is named here).
local FRAMES = {
	{ id = "trainer", frame = "ClassTrainerFrame", addon = "Blizzard_TrainerUI" },
	{ id = "professions", frame = "ProfessionsFrame", addon = "Blizzard_Professions" },
	{ id = "spells", frame = "PlayerSpellsFrame", addon = "Blizzard_PlayerSpells" },
	{ id = "mail", frame = "MailFrame" },
	{ id = "merchant", frame = "MerchantFrame" },
	{ id = "questwindow", frame = "QuestFrame" },
	{ id = "questwindow", frame = "GossipFrame" },
	{ id = "guild", frame = "CommunitiesFrame", addon = "Blizzard_Communities" },
	{ id = "social", frame = "FriendsFrame" },
}

local GAME_TITLE = 21   -- the game's title bar, while the game's own look isn't loaded to say (UI.NATIVE.BAR.H)

-- Every window it may frame, from the i-th on.
local function Frames(i)
	local def = FRAMES[i]
	if not def then return end
	return _G[def.frame], Frames(i + 1)
end

-- A window framed while it is in your theme and its own made new is off.
local function Dress(kit, def)
	local frame = _G[def.frame]
	if not frame or not ns.Themed(def.id) then return end
	local made = ns.Get(def.id)
	if made and made:IsOn() then return end
	-- (Its header's line where the game's title bar ends: the game lays its tabs and search right under it.)
	ns.Window(kit, frame, { game = true, lineAt = Shy.UI.NATIVE and Shy.UI.NATIVE.BAR.H or GAME_TITLE })
end

local framed = ns.Module({
	id = "framed",
	title = "Other windows",
	desc = "The game's trainer, professions, mailbox and the other windows you haven't had made new wear your theme's frame.",
	group = "window",
	words = "trainer professions mail vendor merchant gossip quest guild friends spellbook frame border title",

	Ready = function() return ns.Window ~= nil end,
	opens = function() return Frames(1) end,

	-- (A part of the game loaded later: what it makes is framed then.)
	Hook = function(m)
		for _, def in ipairs(FRAMES) do
			if def.addon then EventUtil.ContinueOnAddOnLoaded(def.addon, function() m:Refresh() end) end
		end
	end,

	Paint = function(_, kit)
		for _, def in ipairs(FRAMES) do Dress(kit, def) end
	end,
})

-- On while any of the windows is in your theme (each its own switch), the game restyled or not.
function framed:IsOn()
	for _, def in ipairs(FRAMES) do
		if ns.Themed(def.id) then return true end
	end
	return false
end
framed.FRAMES = FRAMES

-- Its own switch (/shy skin framed): every window's frame at once, each window's Standard set so.
function framed:SetOn(on)
	on = on and true or false
	local T = ns.T
	T.db.modules[self.id] = on
	for _, def in ipairs(FRAMES) do T.db.themed[def.id] = on end
	if ns.WearAll then ns.WearAll() end
	self:Refresh()
	Shy.Settings.Refresh()
end

-- A window made new switched: the windows it stands in for are framed, or let go, at once.
ns.Framed = function()
	local m = ns.Get("framed")
	if m then m:Refresh() end
end
