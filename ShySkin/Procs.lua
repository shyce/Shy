-- Recolors the glow the game shows around a button when a spell procs (ActionButtonSpellAlertManager), on the action
-- bars and the cooldown manager.
-- The game creates a button's alert the first time it shows one, so we color it then.
-- The buttons are protected and procs happen in combat. Only change the alert's textures, never a frame.

local ADDON, ns = ...
local Theme = Shy.Theme

local ART = { "ProcStartFlipbook", "ProcLoopFlipbook", "ProcAltGlow" }   -- from ActionButtonSpellAlertTemplate
local worn = setmetatable({}, { __mode = "k" })   -- alert -> true once colored, until Clear

local function Dress(kit, alert)
	if issecretvalue(alert) or not alert or worn[alert] then return end
	worn[alert] = true
	for _, key in ipairs(ART) do kit:Tint(alert[key], Theme.light) end
end

-- A button for the game's one-button rotation has a second alert.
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
	keepsGameArt = true,
	words = "spell alert highlight ready button",

	Ready = function() return ActionButtonSpellAlertManager ~= nil end,

	-- The game also calls ShowAlert for a button that's already lit, so this has to stay cheap.
	Hook = function(m)
		hooksecurefunc(ActionButtonSpellAlertManager, "ShowAlert", Shy.Clocked("skin: a proc lit a button", function(_, button)
			if m.on then Wear(m.kit, button) end
		end))
	end,

	Paint = function(_, kit)
		for button in pairs(ActionButtonSpellAlertManager.activeAlerts) do Wear(kit, button) end
	end,

	-- Paint only colors the alerts showing now. The others are colored the next time they show.
	Clear = function() wipe(worn) end,
})
