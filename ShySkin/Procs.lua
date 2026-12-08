-- Procs: the light the game puts round a button when a spell procs (ActionButtonSpellAlertManager), on the action
-- bars and on the cooldown manager's icons alike, in the look's own light instead of the game's gold.
-- The game makes a button's alert the first time it needs one, so each is dressed as it is shown.
-- Only the alert's three textures are drained and tinted. Nothing is moved, sized, shown or hidden, so it is safe on
-- protected buttons and in a fight.

local ADDON, ns = ...
local Theme = Shy.Theme

local ART = { "ProcStartFlipbook", "ProcLoopFlipbook", "ProcAltGlow" }   -- ActionButtonSpellAlertTemplate's textures
local worn = setmetatable({}, { __mode = "k" })   -- alerts dressed since the last paint

local function Dress(kit, alert)
	if issecretvalue(alert) or not alert or worn[alert] then return end
	worn[alert] = true
	for _, key in ipairs(ART) do kit:Tint(alert[key], Theme.light) end
end

-- A button's alert, and the one its rotation helper keeps of its own.
local function Wear(kit, button)
	if issecretvalue(button) or type(button) ~= "table" then return end
	Dress(kit, button.SpellActivationAlert)
	local helper = button.AssistedCombatRotationFrame
	if not issecretvalue(helper) and helper then Dress(kit, helper.SpellActivationAlert) end
end

ns.Module({
	id = "procs",
	title = "Proc glow",
	desc = "When a spell procs, its button glows in a pale light of your color, not the game's gold.",
	group = "screen",
	keepsGameArt = true,   -- (under the game's own look a proc is the game's gold)
	words = "spell alert highlight ready button",

	Ready = function() return ActionButtonSpellAlertManager ~= nil end,

	-- The game asks for an alert again whenever it looks at a button: after the first, one lookup.
	Hook = function(m)
		hooksecurefunc(ActionButtonSpellAlertManager, "ShowAlert", Shy.Clocked("skin: a proc lit a button", function(_, button)
			if m.on then Wear(m.kit, button) end
		end))
	end,

	Paint = function(_, kit)
		for button in pairs(ActionButtonSpellAlertManager.activeAlerts) do Wear(kit, button) end
	end,

	-- The kit gives the gold back. An alert not lit now is dressed again the next time it is.
	Clear = function() wipe(worn) end,
})
