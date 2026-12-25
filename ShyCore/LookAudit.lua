-- Slash commands for finding faults. They pass no help text, so the list of commands leaves them out.

-- /shy looks: every framed panel on screen, texture by texture.
Shy.Command("looks", nil, function()
	local text = Shy.UI.LookAudit()
	Shy.UI.ShowCopyBox("Looks", text)
end)

-- /shy pad: the state of the game's gamepad navigation. Also saved as ShyCoreDB.padAudit until the next one, so it can
-- be read from the saved variables file after a reload.
Shy.Command("pad", nil, function()
	local text = Shy.UI.PadAudit()
	if type(ShyCoreDB) == "table" then ShyCoreDB.padAudit = date("%H:%M:%S") .. "\n" .. text end
	Shy.UI.ShowCopyBox("Gamepad", text)
end)

-- /shy letters: where each font's letters sit inside a font string, for text that looks off center.
Shy.Command("letters", nil, function()
	Shy.UI.ShowCopyBox("Letters", Shy.Theme.LettersTold())
end)
