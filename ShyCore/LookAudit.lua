-- /shy looks: what every housing on screen wears, region by region, in the copy box (UI.LookAudit).
-- (For finding faults: what every housing on screen wears. Not listed.)
Shy.Command("looks", nil, function()
	local text = Shy.UI.LookAudit()
	Shy.UI.ShowCopyBox("Looks", text)
end)

-- /shy pad: the game's gamepad navigation as it stands, in the copy box (UI.PadAudit), and kept in the saved
-- settings until the next one (read there after a reload). (For finding faults. Not listed.)
Shy.Command("pad", nil, function()
	local text = Shy.UI.PadAudit()
	if type(ShyCoreDB) == "table" then ShyCoreDB.padAudit = date("%H:%M:%S") .. "\n" .. text end
	Shy.UI.ShowCopyBox("Gamepad", text)
end)

-- /shy letters: where the game stands each face's letters in a string, in the copy box (Theme.LettersTold).
-- (For finding faults: a number that sits off its ring's middle. Not listed.)
Shy.Command("letters", nil, function()
	Shy.UI.ShowCopyBox("Letters", Shy.Theme.LettersTold())
end)
