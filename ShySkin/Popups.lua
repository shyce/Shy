-- Restyles the game's pop-ups (StaticPopup1 to 4), like the logout countdown and invites.
-- A pop-up's size is measured from all its regions, so our panel goes on its background frame (BG) instead.
-- Blizzard sets a pop-up up again every time it shows (Init), so it's painted again after that.

local ADDON, ns = ...

local function Dialogs()
	return { StaticPopup1, StaticPopup2, StaticPopup3, StaticPopup4 }
end

local function PaintDialog(kit, dialog)
	kit:Hide(dialog.BG.Top)
	kit:Hide(dialog.BG.Bottom)
	local set = kit:Plate(dialog.BG, { panel = true, window = true })
	-- The first button is the main one (Accept, Release Spirit).
	for i, button in ipairs(dialog.ButtonContainer.Buttons) do ns.Button(kit, button, nil, nil, i == 1) end
	ns.Button(kit, dialog.ExtraButton)
	set.owner = dialog.BG
	local pack = {}
	if dialog.CloseButton then
		ns.Close(kit, dialog.CloseButton, nil, nil, true)
		pack.close = dialog.CloseButton
	end
	kit:HeadRail(set, pack)
	ns.Dropdown(kit, dialog.Dropdown)
end

ns.Module({
	id = "popups",
	title = "Pop-ups",
	desc = "The game's pop-ups, like the logout countdown, match your theme.",
	group = "window",
	keepsGameArt = true,   -- Silver.lua tints them instead
	words = "confirm dialog popup",

	Ready = function() return StaticPopup1 ~= nil end,
	opens = function() return StaticPopup1, StaticPopup2, StaticPopup3, StaticPopup4 end,

	Hook = function(mod)
		for _, dialog in ipairs(Dialogs()) do
			hooksecurefunc(dialog, "Init", function(self)
				if mod.owed then ns.Open(mod) elseif mod.on then PaintDialog(mod.kit, self) end
			end)
		end
	end,

	Paint = function(_, kit)
		for _, dialog in ipairs(Dialogs()) do PaintDialog(kit, dialog) end
	end,
})
