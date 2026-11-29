-- /shy looks: what every housing on screen wears, region by region, in the copy box (UI.LookAudit).
-- (For finding faults: what every housing on screen wears. Not listed.)
Shy.Command("looks", nil, function()
	local text = Shy.UI.LookAudit()
	Shy.UI.ShowCopyBox("Looks", text)
end)

-- /shy letters: where the game stands each face's letters in a string, in the copy box (Theme.LettersTold).
-- (For finding faults: a number that sits off its ring's middle. Not listed.)
Shy.Command("letters", nil, function()
	Shy.UI.ShowCopyBox("Letters", Shy.Theme.LettersTold())
end)
